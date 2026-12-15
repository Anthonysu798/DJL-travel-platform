// Static release-configuration check for the Flutter app (V11-MOB.3, PM
// decision 41). It reads the Android and iOS project files only: no Gradle,
// Xcode, device or network.
//
//   dart tool/verify_release_config.dart              # check apps/mobile
//   dart tool/verify_release_config.dart <mobile-dir> # check another copy
//   dart tool/verify_release_config.dart --self-test  # prove each rule bites
//
// It fails when:
//   * the Android release build type can fall back to the debug signing
//     config (any reference to signingConfigs "debug", a release build type
//     initialised from debug, or a missing task-graph guard that stops a
//     release build without signing inputs);
//   * usesCleartextTraffic, a network security config or
//     cleartextTrafficPermitted appears outside the debug source set (or in
//     a Gradle file, where a manifest placeholder could apply it to release);
//   * NSAppTransportSecurity, NSAllowsLocalNetworking or another ATS
//     exception can apply outside the Debug configuration: in any plist or
//     non-Debug xcconfig, as a build setting, or in a pbxproj script phase
//     whose ATS edit is not inside `if [ "${CONFIGURATION}" = "Debug" ]`.
//
// The self-test copies the files it reads into a temporary directory,
// checks that the pristine copy passes, then applies one mutation at a time
// and checks that each copy fails for the expected reason.
import 'dart:io';

/// ATS keys that relax App Transport Security.
const _atsTokens = [
  'NSAppTransportSecurity',
  'NSAllowsLocalNetworking',
  'NSAllowsArbitraryLoads',
  'NSExceptionDomains',
  'NSExceptionAllowsInsecureHTTPLoads',
];

/// Android settings that allow plain HTTP.
const _cleartextTokens = [
  'usesCleartextTraffic',
  'networkSecurityConfig',
  'cleartextTrafficPermitted',
];

/// The debug signing config, however it is looked up: any accessor called
/// with "debug" (getByName, findByName, named, maybeCreate, getAt...), the
/// `.debug` property or an index (independent review: findByName("debug")
/// as an elvis fallback passed the first version of this check).
final _debugSigning = RegExp(
  r'''signingConfigs\s*(\.\s*\w+\s*\(\s*(name\s*=\s*)?["']debug["']|\.\s*debug\b|\[\s*["']debug["']\s*\])''',
);

/// The debug build type's own signing config (the debug key) read from
/// another build type, e.g. buildTypes.getByName("debug").signingConfig.
final _debugBuildTypeSigning = RegExp(
  r'''(\w+\s*\(\s*["']debug["']\s*\)|\[\s*["']debug["']\s*\]|\bdebug)\s*(\.\s*get\s*\(\s*\))?\s*\.\s*signingConfig\b''',
);
final _initWithDebug = RegExp(
  r'''initWith\s*\(?\s*(buildTypes\s*\.\s*)?(\w+\s*\(\s*["']debug["']\s*\)|\[\s*["']debug["']\s*\]|debug\b)''',
);
final _shellScript = RegExp(r'^\s*shellScript = "(.*)";\s*$');
final _debugGuard = RegExp(
  r'^\s*if \[ "\$\{?CONFIGURATION\}?" = "Debug" \]; then\s*$',
);

class Finding {
  const Finding(this.file, this.reason);
  final String file;
  final String reason;

  @override
  String toString() => 'FAIL $file: $reason';
}

/// Every problem found under [root] (an apps/mobile directory).
List<Finding> check(Directory root) {
  final findings = <Finding>[];
  String rel(FileSystemEntity entity) =>
      entity.path.substring(root.path.length + 1);

  // Android signing.
  final gradleFiles = [
    for (final name in [
      'android/app/build.gradle.kts',
      'android/app/build.gradle',
    ])
      File('${root.path}/$name'),
  ].where((file) => file.existsSync()).toList();
  if (gradleFiles.isEmpty) {
    findings.add(
      const Finding('android/app', 'no build.gradle(.kts) to check'),
    );
  }
  for (final file in gradleFiles) {
    final text = _withoutComments(file.readAsStringSync());
    if (_debugSigning.hasMatch(text) || _debugBuildTypeSigning.hasMatch(text)) {
      findings.add(Finding(rel(file), 'refers to the debug signing config'));
    }
    if (_initWithDebug.hasMatch(text)) {
      findings.add(
        Finding(rel(file), 'a build type is initialised from debug'),
      );
    }
    final guarded =
        text.contains('gradle.taskGraph.whenReady') &&
        text.contains('GradleException') &&
        RegExp(r'!\s*releaseSigningReady').hasMatch(text);
    if (!guarded) {
      findings.add(
        Finding(
          rel(file),
          'no task-graph guard stops a release build without signing inputs',
        ),
      );
    }
    for (final token in _cleartextTokens) {
      if (text.contains(token)) {
        findings.add(
          Finding(rel(file), 'sets $token (it could reach release builds)'),
        );
      }
    }
  }
  for (final name in ['android/build.gradle.kts', 'android/build.gradle']) {
    final file = File('${root.path}/$name');
    if (!file.existsSync()) continue;
    final text = _withoutComments(file.readAsStringSync());
    if (_debugSigning.hasMatch(text) ||
        _debugBuildTypeSigning.hasMatch(text) ||
        _initWithDebug.hasMatch(text)) {
      findings.add(Finding(name, 'refers to the debug signing config'));
    }
    for (final token in _cleartextTokens) {
      if (text.contains(token)) {
        findings.add(Finding(name, 'sets $token'));
      }
    }
  }

  // Android cleartext outside the debug source set.
  final sources = Directory('${root.path}/android/app/src');
  if (sources.existsSync()) {
    for (final entity in sources.listSync(recursive: true)) {
      if (entity is! File) continue;
      final path = rel(entity);
      final sourceSet = path.split('/')[3];
      if (sourceSet == 'debug' || sourceSet.endsWith('Debug')) continue;
      final name = path.split('/').last;
      if (name.startsWith('network_security_config')) {
        findings.add(Finding(path, 'network security config outside debug'));
      }
      if (!name.endsWith('.xml')) continue;
      final text = _withoutXmlComments(entity.readAsStringSync());
      for (final token in _cleartextTokens) {
        if (text.contains(token)) {
          findings.add(Finding(path, '$token outside the debug source set'));
        }
      }
    }
  }

  // iOS: plists and xcconfigs.
  final ios = Directory('${root.path}/ios');
  if (ios.existsSync()) {
    for (final entity in ios.listSync(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final path = rel(entity);
      if (const [
        '/Pods/',
        '/.symlinks/',
        '/ephemeral/',
        '/build/',
        '/DerivedData/',
      ].any(path.contains)) {
        continue;
      }
      final name = path.split('/').last;
      final plist = name.endsWith('.plist');
      final xcconfig = name.endsWith('.xcconfig') && name != 'Debug.xcconfig';
      if (!plist && !xcconfig) continue;
      final text = entity.readAsStringSync();
      for (final token in _atsTokens) {
        if (text.contains(token)) {
          findings.add(Finding(path, '$token can apply outside Debug'));
        }
      }
    }
  }

  // iOS: the project file. An ATS key may appear only in a script phase
  // that edits the built Info.plist inside the Debug guard.
  final project = File('${root.path}/ios/Runner.xcodeproj/project.pbxproj');
  if (!project.existsSync()) {
    findings.add(
      const Finding('ios/Runner.xcodeproj/project.pbxproj', 'missing'),
    );
  } else {
    final path = rel(project);
    final lines = project.readAsLinesSync();
    for (final (index, line) in lines.indexed) {
      if (!_atsTokens.any(line.contains)) continue;
      final where = '$path:${index + 1}';
      final script = _shellScript.firstMatch(line);
      if (script == null) {
        findings.add(
          Finding(where, 'ATS key outside a script phase (a build setting)'),
        );
        continue;
      }
      final problem = _debugOnlyProblem(_decode(script.group(1)!));
      if (problem != null) findings.add(Finding(where, problem));
    }
  }
  return findings;
}

const _afterBranch = 'ATS edit after the Debug branch ends';

/// Why the ATS edits in a pbxproj [script] are not Debug only, or null.
///
/// Inside the Debug branch the script is read command by command (split at
/// unquoted `;`, `&` and `|`), so a one-line `if ...; fi` and a `fi; ...`
/// that ends the branch part-way through a line are followed as the shell
/// runs them (independent review: both hid an ATS edit made for every
/// configuration from the first version of this check).
String? _debugOnlyProblem(String script) {
  var guarded = false;
  var depth = 0;
  var sawGuard = false;
  for (final raw in script.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('#')) continue;
    if (!guarded) {
      if (_debugGuard.hasMatch(raw)) {
        guarded = true;
        sawGuard = true;
        depth = 0;
        continue;
      }
      if (_atsTokens.any(line.contains)) {
        return sawGuard
            ? _afterBranch
            : 'ATS edit not inside if [ "\${CONFIGURATION}" = "Debug" ]';
      }
      continue;
    }
    for (final command in _commands(line)) {
      if (!guarded) {
        // The branch ended earlier on this line.
        if (_atsTokens.any(command.contains)) return _afterBranch;
        continue;
      }
      final word = command.replaceFirst(RegExp(r'^((then|do)\b\s*)+'), '');
      if (RegExp(r'^(if|case)\b').hasMatch(word)) {
        depth++;
      } else if (RegExp(r'^(fi|esac)\b').hasMatch(word)) {
        if (depth == 0) {
          guarded = false;
        } else {
          depth--;
        }
      } else if (depth == 0 && RegExp(r'^(else|elif)\b').hasMatch(word)) {
        guarded = false;
        // `else <command>` on one line runs that command outside Debug.
        if (_atsTokens.any(word.contains)) return _afterBranch;
      }
    }
  }
  return null;
}

/// The commands on one shell [line]: split at `;`, `&` and `|` outside
/// quotes, trimmed, empty ones dropped.
List<String> _commands(String line) {
  final commands = <String>[];
  final current = StringBuffer();
  String? quote;
  for (var i = 0; i < line.length; i++) {
    final char = line[i];
    if (quote != null) {
      current.write(char);
      if (char == r'\' && quote == '"' && i + 1 < line.length) {
        current.write(line[++i]);
      } else if (char == quote) {
        quote = null;
      }
    } else if (char == '"' || char == "'") {
      quote = char;
      current.write(char);
    } else if (char == r'\' && i + 1 < line.length) {
      current
        ..write(char)
        ..write(line[++i]);
    } else if (';&|'.contains(char)) {
      commands.add(current.toString().trim());
      current.clear();
    } else {
      current.write(char);
    }
  }
  commands.add(current.toString().trim());
  return [
    for (final command in commands)
      if (command.isNotEmpty) command,
  ];
}

String _decode(String escaped) {
  final out = StringBuffer();
  for (var i = 0; i < escaped.length; i++) {
    final char = escaped[i];
    if (char == r'\' && i + 1 < escaped.length) {
      final next = escaped[++i];
      out.write(switch (next) {
        'n' => '\n',
        't' => '\t',
        _ => next,
      });
    } else {
      out.write(char);
    }
  }
  return out.toString();
}

String _withoutComments(String text) => text
    .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
    .split('\n')
    .map((line) => line.replaceFirst(RegExp(r'(^|\s)//.*$'), ''))
    .join('\n');

String _withoutXmlComments(String text) =>
    text.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');

/// The files [check] reads, copied from [from] into [to].
void _copyChecked(Directory from, Directory to) {
  void copyFile(String path) {
    final source = File('${from.path}/$path');
    if (!source.existsSync()) return;
    final target = File('${to.path}/$path')..parent.createSync(recursive: true);
    source.copySync(target.path);
  }

  for (final path in [
    'android/app/build.gradle.kts',
    'android/app/build.gradle',
    'android/build.gradle.kts',
    'android/build.gradle',
    'ios/Runner.xcodeproj/project.pbxproj',
  ]) {
    copyFile(path);
  }
  for (final dir in ['android/app/src', 'ios/Runner', 'ios/Flutter']) {
    final source = Directory('${from.path}/$dir');
    if (!source.existsSync()) continue;
    for (final entity in source.listSync(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final path = entity.path.substring(from.path.length + 1);
      if (path.contains('/ephemeral/')) continue;
      copyFile(path);
    }
  }
}

/// One mutation of a pristine copy, and the text its finding must contain.
typedef _Mutation = ({
  String name,
  String expect,
  void Function(Directory) apply,
});

void _edit(Directory root, String path, String from, String to) {
  final file = File('${root.path}/$path');
  final text = file.readAsStringSync();
  if (!text.contains(from)) {
    throw StateError('self-test: "$from" not found in $path');
  }
  file.writeAsStringSync(text.replaceFirst(from, to));
}

void _write(Directory root, String path, String text) {
  File('${root.path}/$path')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
}

const _gradle = 'android/app/build.gradle.kts';
const _pbx = 'ios/Runner.xcodeproj/project.pbxproj';
const _guard = r'if [ \"${CONFIGURATION}\" = \"Debug\" ]; then';

final List<_Mutation> _mutations = [
  (
    name: 'release signs with the debug config',
    expect: 'refers to the debug signing config',
    apply: (root) => _edit(
      root,
      _gradle,
      'signingConfig = if (releaseSigningReady)',
      'signingConfig = signingConfigs.getByName("debug")\n            val unused = if (releaseSigningReady)',
    ),
  ),
  (
    name: 'release falls back to the debug config',
    expect: 'refers to the debug signing config',
    apply: (root) => _edit(
      root,
      _gradle,
      'signingConfigs.getByName("release") else null',
      'signingConfigs.getByName("release") else signingConfigs.getByName("debug")',
    ),
  ),
  // Independent review: the next two passed the first version of the check.
  (
    name: 'release falls back to findByName("debug")',
    expect: 'refers to the debug signing config',
    apply: (root) => _edit(
      root,
      _gradle,
      'signingConfigs.getByName("release") else null',
      'signingConfigs.findByName("release") ?: signingConfigs.findByName("debug") else null',
    ),
  ),
  (
    name: "release takes the debug build type's signing config",
    expect: 'refers to the debug signing config',
    apply: (root) => _edit(
      root,
      _gradle,
      'signingConfigs.getByName("release") else null',
      'signingConfigs.getByName("release") else buildTypes.getByName("debug").signingConfig',
    ),
  ),
  (
    name: 'release initialised from debug',
    expect: 'initialised from debug',
    apply: (root) => _edit(
      root,
      _gradle,
      '        release {\n',
      '        release {\n            initWith(getByName("debug"))\n',
    ),
  ),
  (
    name: 'the task-graph guard removed',
    expect: 'no task-graph guard',
    apply: (root) => _edit(
      root,
      _gradle,
      'if (buildsRelease && !releaseSigningReady) {',
      'if (false) {',
    ),
  ),
  (
    name: 'cleartext placeholder in Gradle',
    expect: 'sets usesCleartextTraffic',
    apply: (root) => _edit(
      root,
      _gradle,
      '    defaultConfig {\n',
      '    defaultConfig {\n        manifestPlaceholders["usesCleartextTraffic"] = "true"\n',
    ),
  ),
  (
    name: 'usesCleartextTraffic in the main manifest',
    expect: 'usesCleartextTraffic outside the debug source set',
    apply: (root) => _edit(
      root,
      'android/app/src/main/AndroidManifest.xml',
      '<application',
      '<application android:usesCleartextTraffic="true"',
    ),
  ),
  (
    name: 'networkSecurityConfig in the profile manifest',
    expect: 'networkSecurityConfig outside the debug source set',
    apply: (root) => _edit(
      root,
      'android/app/src/profile/AndroidManifest.xml',
      '</manifest>',
      '<application android:networkSecurityConfig="@xml/network_security_config"/>\n</manifest>',
    ),
  ),
  (
    name: 'a network security config file in main',
    expect: 'network security config outside debug',
    apply: (root) => _write(
      root,
      'android/app/src/main/res/xml/network_security_config.xml',
      '<network-security-config><base-config cleartextTrafficPermitted="true"/></network-security-config>\n',
    ),
  ),
  (
    name: 'NSAppTransportSecurity in Runner/Info.plist',
    expect: 'NSAppTransportSecurity can apply outside Debug',
    apply: (root) => _edit(
      root,
      'ios/Runner/Info.plist',
      '<dict>',
      '<dict>\n\t<key>NSAppTransportSecurity</key>\n\t<dict>\n\t\t<key>NSAllowsLocalNetworking</key>\n\t\t<true/>\n\t</dict>',
    ),
  ),
  (
    name: 'NSAllowsArbitraryLoads in Release.xcconfig',
    expect: 'NSAllowsArbitraryLoads can apply outside Debug',
    apply: (root) => _write(
      root,
      'ios/Flutter/Release.xcconfig',
      '#include "Generated.xcconfig"\nINFOPLIST_KEY_NSAllowsArbitraryLoads = YES\n',
    ),
  ),
  (
    name: 'the script guard widened to every non-Release build',
    expect: 'not inside if',
    apply: (root) => _edit(
      root,
      _pbx,
      _guard,
      r'if [ \"${CONFIGURATION}\" != \"Release\" ]; then',
    ),
  ),
  (
    name: 'the script guard removed',
    expect: 'not inside if',
    apply: (root) => _edit(root, _pbx, _guard, r'if true; then'),
  ),
  (
    name: 'an else branch adds ATS outside Debug',
    expect: 'after the Debug branch ends',
    apply: (root) => _edit(
      root,
      _pbx,
      r'bool true\" \"$PLIST\"\nfi\n',
      r'bool true\" \"$PLIST\"\nelse\n  /usr/libexec/PlistBuddy -c \"Add :NSAppTransportSecurity dict\" \"$PLIST\"\nfi\n',
    ),
  ),
  // Independent review: the next two passed the first version of the check.
  (
    name: 'a one-line if inside the Debug branch hides a later ATS edit',
    expect: 'after the Debug branch ends',
    apply: (root) {
      _edit(
        root,
        _pbx,
        r'PLIST=\"${TARGET_BUILD_DIR}/${INFOPLIST_PATH}\"\n',
        r'PLIST=\"${TARGET_BUILD_DIR}/${INFOPLIST_PATH}\"\n  if [ -f \"$PLIST\" ]; then echo ok; fi\n',
      );
      _edit(
        root,
        _pbx,
        r'bool true\" \"$PLIST\"\nfi\n',
        r'bool true\" \"$PLIST\"\nfi\n/usr/libexec/PlistBuddy -c \"Add :NSAppTransportSecurity:NSAllowsArbitraryLoads bool true\" \"${TARGET_BUILD_DIR}/${INFOPLIST_PATH}\"\n',
      );
    },
  ),
  (
    name: 'an ATS edit on the line that closes the Debug branch',
    expect: 'after the Debug branch ends',
    apply: (root) => _edit(
      root,
      _pbx,
      r'bool true\" \"$PLIST\"\nfi\n',
      r'bool true\" \"$PLIST\"\nfi; /usr/libexec/PlistBuddy -c \"Add :NSAppTransportSecurity:NSAllowsArbitraryLoads bool true\" \"$PLIST\"\n',
    ),
  ),
  (
    name: 'an ATS build setting in the project',
    expect: 'outside a script phase',
    apply: (root) => _edit(
      root,
      _pbx,
      'INFOPLIST_FILE = Runner/Info.plist;',
      'INFOPLIST_FILE = Runner/Info.plist;\n\t\t\t\tINFOPLIST_KEY_NSAllowsLocalNetworking = YES;',
    ),
  ),
];

/// Edits that keep the ATS exception Debug only and so must still pass:
/// the command-by-command reading above must not end the Debug branch at a
/// nested `if`, a one-line `if ...; fi` or a quoted `; fi`.
final List<({String name, void Function(Directory) apply})> _benign = [
  (
    name: 'a nested if and a one-line if inside the Debug branch',
    apply: (root) => _edit(
      root,
      _pbx,
      r'PLIST=\"${TARGET_BUILD_DIR}/${INFOPLIST_PATH}\"\n',
      r'PLIST=\"${TARGET_BUILD_DIR}/${INFOPLIST_PATH}\"\n  if [ ! -f \"$PLIST\" ]; then\n    echo missing\n  fi\n  if [ -f \"$PLIST\" ]; then echo ok; fi\n',
    ),
  ),
  (
    name: 'a quoted "; fi" inside the Debug branch',
    apply: (root) => _edit(
      root,
      _pbx,
      r'PLIST=\"${TARGET_BUILD_DIR}/${INFOPLIST_PATH}\"\n',
      r'PLIST=\"${TARGET_BUILD_DIR}/${INFOPLIST_PATH}\"\n  echo \"local networking; fi\"\n',
    ),
  ),
];

int _selfTest(Directory source) {
  final scratch = Directory.systemTemp.createTempSync('djl-release-config-');
  var failures = 0;
  try {
    Directory fresh(String name) {
      final dir = Directory('${scratch.path}/$name')..createSync();
      _copyChecked(source, dir);
      return dir;
    }

    final pristine = check(fresh('pristine'));
    if (pristine.isNotEmpty) {
      failures++;
      stdout.writeln('self-test FAIL: the pristine copy fails:');
      pristine.forEach(stdout.writeln);
    } else {
      stdout.writeln('self-test ok: pristine copy passes');
    }
    for (final (index, variant) in _benign.indexed) {
      final dir = fresh('benign-$index');
      try {
        variant.apply(dir);
      } on StateError catch (problem) {
        failures++;
        stdout.writeln('self-test FAIL: ${variant.name}: ${problem.message}');
        continue;
      }
      final found = check(dir);
      if (found.isEmpty) {
        stdout.writeln('self-test ok: ${variant.name} -> passes');
      } else {
        failures++;
        stdout.writeln(
          'self-test FAIL: ${variant.name} should pass, got '
          '${found.join('; ')}',
        );
      }
    }
    for (final (index, mutation) in _mutations.indexed) {
      final dir = fresh('mutation-$index');
      try {
        mutation.apply(dir);
      } on StateError catch (problem) {
        failures++;
        stdout.writeln('self-test FAIL: ${mutation.name}: ${problem.message}');
        continue;
      }
      final found = check(dir);
      final hit = found.any((f) => f.reason.contains(mutation.expect));
      if (hit) {
        stdout.writeln('self-test ok: ${mutation.name} -> fails');
      } else {
        failures++;
        stdout.writeln(
          'self-test FAIL: ${mutation.name} was not caught '
          '(expected "${mutation.expect}", got ${found.join('; ')})',
        );
      }
    }
  } finally {
    scratch.deleteSync(recursive: true);
  }
  stdout.writeln(
    failures == 0
        ? 'Release configuration self-test passed '
              '(${_mutations.length} mutations caught, '
              '${_benign.length} benign edits pass).'
        : 'Release configuration self-test failed ($failures).',
  );
  return failures == 0 ? 0 : 1;
}

void main(List<String> args) {
  final selfTest = args.contains('--self-test');
  final positional = args.where((arg) => !arg.startsWith('--')).toList();
  final script = File.fromUri(Platform.script);
  final root = Directory(
    positional.isNotEmpty ? positional.first : script.parent.parent.path,
  ).absolute;
  if (selfTest) {
    exitCode = _selfTest(root);
    return;
  }
  final findings = check(root);
  if (findings.isEmpty) {
    stdout.writeln(
      'Release configuration check passed: no debug signing fallback, '
      'cleartext only in the debug source set, ATS exception only in Debug.',
    );
    return;
  }
  findings.forEach(stderr.writeln);
  stderr.writeln(
    'Release configuration check failed (${findings.length} findings).',
  );
  exitCode = 1;
}
