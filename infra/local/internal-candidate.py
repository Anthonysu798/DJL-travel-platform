#!/usr/bin/env python3
"""Build isolated, debug-only Travel and sample Shop targets. Does not install or deploy."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import time

from source_tree import ignore
from candidate_artifacts import TARGETS, inspect_package, verify_badging

ROOT = Path(__file__).resolve().parents[2]

# The card plugin registers native code even when Dart never creates a
# field. Remove just its exclusive pins in the scratch checkout. Offline
# pub get --enforce-lockfile verifies every remaining dependency and hash.
CARD_ONLY = ('flutter_stripe', 'stripe_android', 'stripe_ios', 'stripe_platform_interface',
             'freezed_annotation', 'json_annotation')


def mock_dependencies(workspace, app):
    mobile = workspace / 'apps/mobile'
    manifest = mobile / 'pubspec.yaml'
    text = manifest.read_text()
    card = '  flutter_stripe: 13.0.0\n'
    if text.count(card) != 1:
        raise ValueError('Review the mock build graph for the new payment dependency.')
    manifest.write_text(text.replace(card, ''))
    for folder in {mobile, app}:
        lock = folder / 'pubspec.lock'
        text = lock.read_text()
        for name in CARD_ONLY:
            text, count = re.subn(rf'^  {name}:\n(?:    [^\n]*\n)+', '', text, flags=re.MULTILINE)
            if count != 1:
                raise ValueError('Review the mock build lockfile before packaging.')
        lock.write_text(text)
    shutil.copyfile(ROOT / 'infra/local/mobile-mock/Podfile.lock', app / 'ios/Podfile.lock')


def stage(workspace, target, *, device_test_id=None):
    # Keep the two Flutter entry points independent. Reuse the checked-in
    # runner templates in a private copy. The host imports the public Dart
    # library as a path dependency and never builds Travel's standalone main.
    folder, label, app_id = TARGETS[target]
    if device_test_id is not None:
        if target != 'standalone' or not re.fullmatch(r'com\.djltravel\.qa\.checks[a-f0-9]{10}', device_test_id):
            raise ValueError('Use a fresh product ID for an isolated device test.')
        app_id, label = device_test_id, 'Travel Tests'
    for path in ['apps/mobile', 'packages/contracts/generated/dart', 'packages/i18n']:
        shutil.copytree(ROOT / path, workspace / path, ignore=ignore)
    app = workspace / folder
    if target == 'shop':
        shutil.copytree(ROOT / folder, app, ignore=ignore)
        for platform in ('android', 'ios'):
            shutil.copytree(workspace / 'apps/mobile' / platform, app / platform)
        # The sample host owns its own application delegate. No Travel status
        # bar swizzle in the host, and no global error hook from main.dart.
        shutil.copyfile(app / 'runner/ShopAppDelegate.swift', app / 'ios/Runner/AppDelegate.swift')
    mock_dependencies(workspace, app)

    def replace(path, before, after):
        file = app / path
        text = file.read_text()
        if before not in text:
            raise ValueError(f'Changed runner template: {path}')
        file.write_text(text.replace(before, after))

    # Gradle otherwise includes x86 and armv7 plugin libraries without their
    # corresponding Flutter engines. Such an APK installs but cannot start.
    gradle = 'android/app/build.gradle.kts'
    # TravelChromeTheme uses Material directly. Keep its window styling
    # without relying on the transitive dependency of a payment plugin.
    replace(gradle, 'flutter {\n    source = "../.."', '''dependencies {
    implementation("com.google.android.material:material:1.13.0")
    constraints {
        implementation("androidx.appcompat:appcompat:1.7.1")
        implementation("androidx.constraintlayout:constraintlayout:2.2.1")
        implementation("androidx.recyclerview:recyclerview:1.4.0")
        implementation("androidx.emoji2:emoji2:1.4.0")
        implementation("androidx.emoji2:emoji2-views-helper:1.4.0")
        implementation("androidx.transition:transition:1.6.0")
    }
}

flutter {
    source = "../.."''')
    replace(gradle, 'applicationId = "com.djltravel.djl_travel"', f'applicationId = "{app_id}"')
    # Before the first APK exists, Flutter uses the Gradle namespace as
    # the package ID for stopping and cleaning up the integration runner.
    replace(gradle, 'namespace = "com.djltravel.djl_travel"', f'namespace = "{app_id}"')
    # Flutter installs its default filters on each build type. A filter in
    # defaultConfig alone is additive and leaves those plugin ABIs present.
    replace(gradle, '    buildTypes {', '''    buildTypes {
        getByName("debug") {
            ndk {
                abiFilters.clear()
                abiFilters.add("arm64-v8a")
            }
        }''')
    debug_network = app / 'android/app/src/debug/res/xml/internal_network.xml'
    debug_network.parent.mkdir(parents=True, exist_ok=True)
    debug_network.write_text("""<network-security-config>
    <base-config cleartextTrafficPermitted="false"/>
    <domain-config cleartextTrafficPermitted="true">
        <domain>10.0.2.2</domain>
        <domain>127.0.0.1</domain>
        <domain>localhost</domain>
    </domain-config>
</network-security-config>
""")
    replace('android/app/src/debug/AndroidManifest.xml', 'android:usesCleartextTraffic="true"',
            'android:networkSecurityConfig="@xml/internal_network"')
    # The existing Kotlin class keeps its fully qualified name.
    manifest = 'android/app/src/main/AndroidManifest.xml'
    replace(manifest, 'android:label="DJL Travel"', f'android:label="{label}"')
    replace(manifest, 'android:name=".MainActivity"',
            'android:name="com.djltravel.djl_travel.MainActivity"')
    replace('ios/Runner.xcodeproj/project.pbxproj', 'com.djltravel.djlTravel', app_id)
    info = app / 'ios/Runner/Info.plist'
    plist = plistlib.loads(info.read_bytes())
    plist['CFBundleDisplayName'] = label
    if target == 'shop':
        # QA-only, with no payment or authentication callback ownership.
        # The Shop scene owns iOS delivery, including slow cold launches.
        plist['FlutterDeepLinkingEnabled'] = False
        plist['CFBundleURLTypes'] = [{
            'CFBundleURLName': app_id,
            'CFBundleURLSchemes': ['djltravelqa'],
        }]
        replace(manifest, '</activity>', '''<meta-data android:name="flutter_deeplinking_enabled" android:value="true"/>
            <intent-filter>
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="djltravelqa" android:host="shop" android:pathPrefix="/travel"/>
            </intent-filter>
        </activity>''')
    info.write_bytes(plistlib.dumps(plist))
    return app


def build_environment():
    # No signing, API, merchant, account or supplier credentials in the build.
    env = {key: os.environ[key] for key in (
        'PATH', 'HOME', 'LANG', 'LC_ALL', 'TMPDIR', 'USER', 'LOGNAME', 'SHELL',
        'FLUTTER_ROOT', 'DEVELOPER_DIR', 'ANDROID_HOME', 'ANDROID_SDK_ROOT',
        'JAVA_HOME', 'GRADLE_USER_HOME', 'PUB_CACHE') if key in os.environ}
    jbr = Path('/Applications/Android Studio.app/Contents/jbr/Contents/Home')
    if jbr.is_dir():
        env.setdefault('JAVA_HOME', str(jbr))
    env.update(CI='true', COCOAPODS_DISABLE_STATS='true', FLUTTER_SUPPRESS_ANALYTICS='true')
    return env


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--target', choices=[*TARGETS, 'both'], default='both')
    parser.add_argument('--platform', choices=['android', 'ios', 'both'], default='both')
    parser.add_argument('--simulator', help='iOS Simulator UDID, required for iOS')
    parser.add_argument('--api-port', type=int, default=4391)
    parser.add_argument('--number', type=int, required=True)
    parser.add_argument('--output', type=Path, required=True, help='New, empty directory')
    args = parser.parse_args()
    if not 1024 <= args.api_port <= 65535 or not 1 <= args.number <= 2100000000:
        parser.error('Use a valid local port and positive build number.')
    if args.platform != 'android' and not re.fullmatch('[0-9A-Fa-f-]{36}', args.simulator or ''):
        parser.error('Provide the target iOS Simulator UDID.')
    flutter = shutil.which('flutter')
    if not flutter:
        parser.error('Flutter is required.')
    env = build_environment()
    os.umask(0o077)
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    source = json.loads(subprocess.check_output([sys.executable, 'infra/local/build-id.py', '--json'], cwd=ROOT))
    metadata = {'source': source, 'number': args.number, 'apiPort': args.api_port, 'builtAt': int(time.time()),
                'profile': 'mock', 'mode': 'debug', 'artifacts': {}}
    common = ['DJL_PLATFORM_ENABLED=true', 'DJL_INTERNAL_MOCK=true']
    flutter_cmd = [flutter, '--suppress-analytics', '--no-version-check']

    def record(file, target):
        inspect_package(file, 'android' if file.suffix == '.apk' else 'ios', target, args.number, args.api_port)
        digest = hashlib.sha256(file.read_bytes()).hexdigest()
        metadata['artifacts'][file.name] = {
            'sha256': digest, 'bytes': file.stat().st_size, 'id': TARGETS[target][2],
        }
        (output / 'manifest.json').write_text(json.dumps(metadata, indent=2) + '\n')
        print(file.name, digest, flush=True)

    for target in TARGETS if args.target == 'both' else [args.target]:
        with tempfile.TemporaryDirectory(prefix='djl-internal-') as scratch:
            workspace = Path(scratch)
            app = stage(workspace, target)
            def run(command, folder=app):
                subprocess.run(command, cwd=folder, env=env, check=True)

            run(flutter_cmd + ['pub', 'get', '--offline', '--enforce-lockfile'])
            entry = 'lib/main_internal.dart' if target == 'standalone' else 'lib/main.dart'
            plugins = json.loads((app / '.flutter-plugins-dependencies').read_text())['plugins']
            if any('stripe' in plugin['name'] for plugins_for_os in plugins.values() for plugin in plugins_for_os):
                raise ValueError('The internal product must not register a native card plugin.')
            if args.platform != 'ios':
                sdk = env.get('ANDROID_HOME') or env.get('ANDROID_SDK_ROOT') or str(Path.home() / 'Library/Android/sdk')
                settings = app / 'android/local.properties'
                settings.write_text(f'sdk.dir={sdk}\nflutter.sdk={Path(flutter).resolve().parents[1]}\n'
                                    f'flutter.versionCode={args.number}\nflutter.versionName=0.1.0\n')
                flags = [*common, f'DJL_API_URL=http://10.0.2.2:{args.api_port}']
                defines = ','.join(base64.b64encode(value.encode()).decode() for value in flags)
                run(['./gradlew', '--offline', '--max-workers=2', '-Ptarget-platform=android-arm64',
                     '-Ptarget=' + entry, '-Pdart-defines=' + defines, ':app:assembleDebug'], app / 'android')
                apk = output / f'{target}-android-arm64.apk'
                shutil.copyfile(app / 'build/app/outputs/apk/debug/app-debug.apk', apk)
                tools = sorted((Path(sdk) / 'build-tools').glob('*/apksigner'))
                run([tools[-1], 'verify', apk])
                badging = subprocess.check_output([tools[-1].with_name('aapt'), 'dump', 'badging', apk], env=env, text=True)
                verify_badging(badging, target, args.number)
                record(apk, target)
            if args.platform != 'android':
                flags = [*common, f'DJL_API_URL=http://127.0.0.1:{args.api_port}']
                run(flutter_cmd + ['build', 'ios', '--simulator', '--debug', '--config-only', '--no-pub',
                    '--target=' + entry, f'--build-number={args.number}', *['--dart-define=' + value for value in flags]])
                run(['pod', 'install', '--deployment'], app / 'ios')
                # Leave each CocoaPods target in its own configuration
                # directory so the framework search paths stay valid.
                derived = workspace / 'derived'
                products = derived / 'Build/Products/Debug-iphonesimulator'
                run(['xcodebuild', '-quiet', '-jobs', '2', '-workspace', 'ios/Runner.xcworkspace', '-scheme', 'Runner',
                     '-configuration', 'Debug', '-destination', 'platform=iOS Simulator,id=' + args.simulator,
                     '-sdk', 'iphonesimulator', 'ONLY_ACTIVE_ARCH=YES', 'ARCHS=arm64',
                     'CODE_SIGNING_ALLOWED=YES', '-derivedDataPath', str(derived), 'build'])
                bundle = products / 'Runner.app'
                info = plistlib.loads((bundle / 'Info.plist').read_bytes())
                if info['CFBundleIdentifier'] != TARGETS[target][2] or info['CFBundleVersion'] != str(args.number):
                    raise ValueError('Unexpected simulator bundle or version')
                run(['codesign', '--verify', '--deep', '--strict', bundle])
                for binary in ('Runner', 'Frameworks/Flutter.framework/Flutter'):
                    if subprocess.check_output(['lipo', '-archs', bundle / binary], env=env, text=True).strip() != 'arm64':
                        raise ValueError('Unexpected simulator architecture')
                archive = output / f'{target}-ios-simulator-arm64.zip'
                run(['ditto', '-c', '-k', '--norsrc', '--noextattr', '--noacl', '--keepParent', bundle, archive])
                record(archive, target)


if __name__ == '__main__':
    main()
