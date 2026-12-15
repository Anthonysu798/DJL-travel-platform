// The money scan (PM decision 134 (3)): no plain Text, Text.rich, TextSpan or
// SelectableText draws a sentence that interpolates money(). A light
// data-flow over the Dart sources: a string literal that puts a money()
// value among other words taints the local it is assigned to, the field or
// parameter it is passed to, and from there every local, field and
// parameter it is passed on to; a plain text widget drawing a tainted name
// is a finding. KeptText (which binds amounts) and the binding functions
// stop the flow; semantics labels are never drawn and never count.
import 'dart:io';

/// Where a plain text widget in the Dart files under [root] draws a money
/// sentence: one `file:line: Call(text)  [how it got there]` entry per
/// place.
List<String> moneyInPlainText(Directory root) {
  final units = [
    for (final file in root.listSync(recursive: true))
      if (file is File && file.path.endsWith('.dart'))
        _Unit(file.path, _withoutComments(file.readAsStringSync())),
  ];
  final classes = <String, (_Unit, _Range)>{
    for (final unit in units)
      for (final MapEntry(key: name, value: range) in unit.classes.entries)
        name: (unit, range),
  };
  // A tainted name: a class field "<Class>.<field>", or a local or
  // parameter in a scope of a file. The value says where it came from.
  final fields = <String, String>{};
  final scoped = <_Scoped, String>{};

  String? taint(_Unit unit, String expr, int at) {
    if (_bound.hasMatch(expr)) return null;
    if (unit.isSentence(expr)) return 'sentence ${expr.trim()}';
    final owner = unit.classAt(at);
    for (final match in _identifier.allMatches(expr)) {
      final target = match[1];
      final name = match[2]!;
      if (target == null) {
        for (final MapEntry(key: s, value: why) in scoped.entries) {
          if (s.path == unit.path && s.name == name && s.range.contains(at)) {
            return why;
          }
        }
        if (owner != null) {
          final why = fields['${owner.name}.$name'];
          if (why != null) return why;
        }
      } else if (target == 'widget' && owner?.state != null) {
        final why = fields['${owner!.state}.$name'];
        if (why != null) return why;
      } else if (target == 'this' && owner != null) {
        final why = fields['${owner.name}.$name'];
        if (why != null) return why;
      } else {
        // A typed local or parameter: "CarChecklistItem item".
        for (final type in unit.typesOf(target)) {
          final why = fields['$type.$name'];
          if (why != null) return why;
        }
      }
    }
    return null;
  }

  for (var round = 0; round < 16; round++) {
    final before = fields.length + scoped.length;
    for (final unit in units) {
      for (final (name, expr, at, scope) in unit.locals) {
        final why = taint(unit, expr, at);
        if (why != null) {
          scoped.putIfAbsent(_Scoped(unit.path, scope, name), () => why);
        }
      }
      for (final call in unit.calls) {
        if (_binds.contains(call.callee) ||
            _textWidgets.contains(call.callee)) {
          continue;
        }
        for (final (index, name, expr, at) in call.args) {
          final why = taint(unit, expr, at);
          if (why == null) continue;
          final target = classes[call.callee];
          final via = '${call.callee}(${name ?? '#$index'}) <- $why';
          if (target != null) {
            final (owner, range) = target;
            final field = name ?? owner.positional(call.callee, range, index);
            if (field != null) {
              fields.putIfAbsent('${call.callee}.$field', () => via);
            }
          } else {
            final param = unit.parameter(call.callee, name, index);
            if (param != null) {
              scoped.putIfAbsent(
                _Scoped(unit.path, param.$2, param.$1),
                () => via,
              );
            }
          }
        }
      }
    }
    if (fields.length + scoped.length == before) break;
  }

  final found = <String>[];
  for (final unit in units) {
    // A span a TextPainter measures is never drawn.
    final measured = [
      for (final call in unit.calls)
        if (call.callee == 'TextPainter')
          _Range(call.open, _close(unit.source, call.open)),
    ];
    for (final call in unit.calls) {
      if (!_textWidgets.contains(call.callee)) continue;
      if (measured.any((range) => range.contains(call.open))) continue;
      final drawn = call.callee == 'TextSpan'
          ? call.args.where((a) => a.$2 == 'text')
          : call.args.where((a) => a.$1 == 0);
      for (final (_, _, expr, at) in drawn) {
        final why = taint(unit, expr, at);
        if (why == null) continue;
        final line = '\n'.allMatches(unit.source.substring(0, at)).length + 1;
        found.add(
          '${unit.path}:$line: ${call.callee}(${expr.trim().split('\n').first})'
          '  [$why]',
        );
      }
    }
  }
  return found;
}

const _textWidgets = {'Text', 'Text.rich', 'TextSpan', 'SelectableText'};

/// Widgets that draw their text bound: what reaches them is kept whole.
const _binds = {'KeptText'};

/// Text drawn through a binding.
final _bound = RegExp(
  r'\b(?:keepUnitsTogether|keepAmountsTogether|keepStampTogether|bind)\(',
);

/// An identifier, with the target it is read from ("widget.label").
final _identifier = RegExp(r'(?:\b(\w+)[?!]?\.)?\b([a-zA-Z_]\w*)\b');

final _classHead = RegExp(r'\bclass\s+(\w+)([^{;]*)\{');

/// A local: "final x =", "var x =", "String x =", "final String x =".
final _local = RegExp(
  r'\b(?:final|var|late final|String\??)\s+(?:String\??\s+)?(\w+)\s*=(?![=>])',
);

class _Range {
  const _Range(this.start, this.end);
  final int start;
  final int end;
  bool contains(int at) => start <= at && at <= end;
  int get length => end - start;
}

class _Scoped {
  const _Scoped(this.path, this.range, this.name);
  final String path;
  final _Range range;
  final String name;

  @override
  bool operator ==(Object other) =>
      other is _Scoped &&
      other.path == path &&
      other.name == name &&
      other.range.start == range.start &&
      other.range.end == range.end;

  @override
  int get hashCode => Object.hash(path, name, range.start, range.end);
}

class _ClassInfo {
  const _ClassInfo(this.name, this.range, this.state);
  final String name;
  final _Range range;

  /// For a State class, the widget it belongs to.
  final String? state;
}

typedef _Arg = (int index, String? name, String expr, int at);

class _Call {
  const _Call(this.callee, this.open, this.args);
  final String callee;
  final int open;
  final List<_Arg> args;
}

/// One source file, analysed once.
class _Unit {
  _Unit(this.path, this.source) {
    _scanBlocks();
    for (final match in _classHead.allMatches(source)) {
      final open = match.end - 1;
      final range = _Range(open, _close(source, open));
      final state = RegExp(r'extends\s+State<(\w+)>').firstMatch(match[2]!);
      _classes.add(_ClassInfo(match[1]!, range, state?.group(1)));
      classes[match[1]!] = range;
    }
    _moneyLocals = RegExp(
      r'\b(?:final|var|String)\s+(\w+)\s*=\s*money\(',
    ).allMatches(source).map((m) => m[1]!).toSet();
    for (final match in _local.allMatches(source)) {
      final end = _statementEnd(source, match.end);
      locals.add((
        match[1]!,
        source.substring(match.end, end),
        match.end,
        _blockAt(match.start),
      ));
    }
    calls = _calls(source).toList();
  }

  final String path;
  final String source;
  final classes = <String, _Range>{};
  final _classes = <_ClassInfo>[];
  final _blocks = <_Range>[];
  late final Set<String> _moneyLocals;
  final locals = <(String, String, int, _Range)>[];
  late final List<_Call> calls;
  final _types = <String, List<String>>{};

  void _scanBlocks() {
    final stack = <int>[];
    String? quote;
    for (var i = 0; i < source.length; i++) {
      final c = source[i];
      if (quote != null) {
        if (c == r'\') {
          i++;
        } else if (c == quote || c == '\n') {
          quote = null;
        }
        continue;
      }
      if (c == "'" || c == '"') {
        quote = c;
      } else if (c == '{') {
        stack.add(i);
      } else if (c == '}' && stack.isNotEmpty) {
        _blocks.add(_Range(stack.removeLast(), i));
      }
    }
  }

  /// The innermost block around [at] (the whole file outside any).
  _Range _blockAt(int at) {
    _Range? best;
    for (final block in _blocks) {
      if (block.contains(at) && (best == null || block.length < best.length)) {
        best = block;
      }
    }
    return best ?? _Range(0, source.length);
  }

  _ClassInfo? classAt(int at) {
    _ClassInfo? best;
    for (final c in _classes) {
      if (c.range.contains(at) &&
          (best == null || c.range.length < best.range.length)) {
        best = c;
      }
    }
    return best;
  }

  /// The declared types of [name] in this file ("CarChecklistItem item").
  List<String> typesOf(String name) => _types.putIfAbsent(
    name,
    () => RegExp(
      '\\b([A-Z]\\w*)\\??\\s+${RegExp.escape(name)}\\b',
    ).allMatches(source).map((m) => m[1]!).toList(),
  );

  /// Whether [expr] holds a string literal that puts a money() value among
  /// other words: "${money(...)}" directly, or a local assigned money().
  bool isSentence(String expr) {
    for (final literal in RegExp(r"'(?:[^'\\]|\\.)*'").allMatches(expr)) {
      final text = literal[0]!;
      final money =
          text.contains(r'${money(') ||
          _moneyLocals.any((name) => RegExp('\\\$\\{?$name\\b').hasMatch(text));
      if (!money) continue;
      final words = text
          .replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), '')
          .replaceAll(RegExp(r"[\s'.,:;·]"), '');
      if (words.isNotEmpty) return true;
    }
    return false;
  }

  /// The field the [index]th positional argument of class [name]'s unnamed
  /// constructor sets ("const _Repriced(this.message)").
  String? positional(String name, _Range range, int index) {
    final body = source.substring(range.start, range.end);
    final ctor = RegExp(
      '(?<![\\w.])(?:const\\s+)?${RegExp.escape(name)}\\s*\\(',
    ).firstMatch(body);
    if (ctor == null) return null;
    final start = range.start + ctor.end - 1;
    final params = source.substring(start + 1, _close(source, start));
    final names = _splitTop(
      params.split('{').first.split('[').first,
    ).map((p) => RegExp(r'this\.(\w+)').firstMatch(p)?.group(1)).toList();
    return index < names.length ? names[index] : null;
  }

  /// The parameter of the function or method [callee] declared here that a
  /// named argument [name] or the [index]th positional one sets, with the
  /// scope it is read in (its parameter list and body).
  (String, _Range)? parameter(String callee, String? name, int index) {
    // The declaration: the name and its parameters, then a body.
    int? open;
    late int close;
    late String rest;
    for (final match in RegExp(
      '(?<![\\w.\$])${RegExp.escape(callee)}\\s*\\(',
    ).allMatches(source)) {
      final at = match.end - 1;
      final end = _close(source, at);
      final after = source.substring(end + 1).trimLeft();
      final body = after.replaceFirst(RegExp(r'^async\*?\s*'), '');
      if (body.startsWith('{') || body.startsWith('=>')) {
        open = at;
        close = end;
        rest = body;
        break;
      }
    }
    if (open == null) return null;
    final params = source.substring(open + 1, close);
    final bodyStart = source.length - rest.length;
    final int bodyEnd;
    if (rest.startsWith('{')) {
      bodyEnd = _close(source, bodyStart);
    } else {
      bodyEnd = _statementEnd(source, bodyStart + 2);
    }
    final scope = _Range(open, bodyEnd);
    if (name != null) {
      return RegExp(
            '\\b${RegExp.escape(name)}\\s*(?:[,=}]|\$)',
          ).hasMatch(params)
          ? (name, scope)
          : null;
    }
    final positional = _splitTop(params.split('{').first.split('[').first);
    if (index >= positional.length) return null;
    final param = RegExp(
      r'(\w+)\s*$',
    ).firstMatch(positional[index].trim())?.group(1);
    return param == null ? null : (param, scope);
  }
}

/// Every call "Name(" or "Name.rich(" in [source] with its arguments.
Iterable<_Call> _calls(String source) sync* {
  for (final match in RegExp(
    r'(?<![\w.$])([A-Za-z_]\w*(?:\.rich)?)\s*\(',
  ).allMatches(source)) {
    final callee = match[1]!;
    if (const {
      'if',
      'for',
      'while',
      'switch',
      'catch',
      'return',
      'assert',
    }.contains(callee)) {
      continue;
    }
    final open = match.end - 1;
    final close = _close(source, open);
    final inner = source.substring(open + 1, close);
    final args = <_Arg>[];
    var offset = open + 1;
    var positional = 0;
    for (final part in _splitTop(inner)) {
      final named = RegExp(r'^\s*(\w+)\s*:(?!:)').firstMatch(part);
      if (named != null) {
        args.add((-1, named[1], part.substring(named.end), offset + named.end));
      } else if (part.trim().isNotEmpty) {
        args.add((positional++, null, part, offset));
      }
      offset += part.length + 1;
    }
    yield _Call(callee, open, args);
  }
}

/// [text] split at its top-level commas.
List<String> _splitTop(String text) {
  final parts = <String>[];
  var depth = 0;
  var start = 0;
  String? quote;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quote != null) {
      if (c == r'\') {
        i++;
      } else if (c == quote) {
        quote = null;
      }
      continue;
    }
    if (c == "'" || c == '"') {
      quote = c;
    } else if ('([{'.contains(c)) {
      depth++;
    } else if (')]}'.contains(c)) {
      depth--;
    } else if (c == ',' && depth == 0) {
      parts.add(text.substring(start, i));
      start = i + 1;
    }
  }
  parts.add(text.substring(start));
  return parts;
}

/// The index of the bracket closing the one at [open] (strings skipped).
int _close(String source, int open) {
  var depth = 0;
  String? quote;
  for (var i = open; i < source.length; i++) {
    final c = source[i];
    if (quote != null) {
      if (c == r'\') {
        i++;
      } else if (c == quote) {
        quote = null;
      }
      continue;
    }
    if (c == "'" || c == '"') {
      quote = c;
    } else if ('([{'.contains(c)) {
      depth++;
    } else if (')]}'.contains(c)) {
      depth--;
      if (depth == 0) return i;
    }
  }
  return source.length;
}

/// The end of the statement that starts at [from] (its top-level ";", or
/// the bracket closing what it is in).
int _statementEnd(String source, int from) {
  var depth = 0;
  String? quote;
  for (var i = from; i < source.length; i++) {
    final c = source[i];
    if (quote != null) {
      if (c == r'\') {
        i++;
      } else if (c == quote) {
        quote = null;
      }
      continue;
    }
    if (c == "'" || c == '"') {
      quote = c;
    } else if ('([{'.contains(c)) {
      depth++;
    } else if (')]}'.contains(c)) {
      if (depth == 0) return i;
      depth--;
    } else if ((c == ';' || c == ',') && depth == 0) {
      return i;
    }
  }
  return source.length;
}

/// [source] with its comments blanked (same length, so offsets and lines
/// stay), leaving strings as written.
String _withoutComments(String source) {
  final out = StringBuffer();
  String? quote;
  var i = 0;
  while (i < source.length) {
    final c = source[i];
    if (quote != null) {
      out.write(c);
      if (c == r'\' && i + 1 < source.length) {
        out.write(source[i + 1]);
        i += 2;
        continue;
      }
      if (c == quote || c == '\n') quote = null;
      i++;
      continue;
    }
    if (c == "'" || c == '"') {
      quote = c;
      out.write(c);
      i++;
      continue;
    }
    if (source.startsWith('//', i)) {
      while (i < source.length && source[i] != '\n') {
        out.write(' ');
        i++;
      }
      continue;
    }
    if (source.startsWith('/*', i)) {
      final end = source.indexOf('*/', i + 2);
      final stop = end < 0 ? source.length : end + 2;
      for (; i < stop; i++) {
        out.write(source[i] == '\n' ? '\n' : ' ');
      }
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}
