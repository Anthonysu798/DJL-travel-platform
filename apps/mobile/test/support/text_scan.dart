// Reads drawn text back line by line (R4 text lane, PM decisions 109 and
// 112): the lines a paragraph sets, the words it splits across two lines,
// and a scan of every paragraph on screen for a line that starts with the
// " · " separator's dot.
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The lines [paragraph] sets, as drawn (no-break spaces and word joiners
/// kept; a route glyph is U+FFFC). A character starts a new line when its
/// box begins at or below the bottom of the line before it, so an inline
/// glyph, which sits inside its line, never starts one.
List<String> drawnLines(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText();
  final lines = <StringBuffer>[];
  double? bottom;
  for (var i = 0; i < text.length; i++) {
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    if (boxes.isEmpty || boxes.first.right - boxes.first.left <= 0) {
      if (lines.isNotEmpty) lines.last.write(text[i]);
      continue;
    }
    final box = boxes.first;
    if (bottom == null || box.top >= bottom - .5) {
      lines.add(StringBuffer());
      bottom = box.bottom;
    } else if (box.bottom > bottom) {
      bottom = box.bottom;
    }
    lines.last.write(text[i]);
  }
  return [for (final line in lines) line.toString()];
}

/// The words of [paragraph] that it splits across two lines: runs between
/// breaking spaces (a no-break space binds its neighbours into one run).
List<String> splitWords(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText();
  final split = <String>[];
  for (final match in RegExp('[^ \t\n\u200B]+').allMatches(text)) {
    double? top;
    for (var i = match.start; i < match.end; i++) {
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      );
      if (boxes.isEmpty || boxes.first.right - boxes.first.left <= 0) continue;
      // An inline glyph sits lower in its line than the letters.
      if (text[i] == '\uFFFC') continue;
      top ??= boxes.first.top;
      if ((boxes.first.top - top).abs() > 1) {
        split.add(match.group(0)!);
        break;
      }
    }
  }
  return split;
}

/// Every laid-out paragraph on screen.
Iterable<RenderParagraph> paragraphsOnScreen() => find
    .byType(RichText)
    .evaluate()
    .map((element) => element.renderObject! as RenderParagraph);

/// The drawn lines on screen that start with the separator's dot (PM
/// decision 112), each with its paragraph's text. A paragraph that is only
/// the dot is a joiner glued in a row to the end of the part before it
/// (`RangeSummaryLine`), never the start of a line, and is skipped.
List<String> linesStartingWithDot() => [
  for (final paragraph in paragraphsOnScreen())
    if (paragraph.text.toPlainText().replaceAll(RegExp('[\\s\u00A0]'), '') !=
        '\u00B7')
      for (final line in drawnLines(paragraph))
        if (line
            .replaceAll(RegExp('^[\\s\u00A0\u2060\u200B]+'), '')
            .startsWith('·'))
          '"$line" in "${paragraph.text.toPlainText()}"',
];

/// The words split across lines anywhere on screen.
List<String> splitWordsOnScreen() => [
  for (final paragraph in paragraphsOnScreen())
    for (final word in splitWords(paragraph))
      '"$word" in "${paragraph.text.toPlainText()}"',
];

// ---------------------------------------------------------------------------
// R6 text step (PM decision 124): the absolute rules beyond 200%, read back
// from every drawn paragraph.
// ---------------------------------------------------------------------------

/// Characters a line may legitimately break at (or after): spaces, the
/// zero-width space a route unit breaks after, and a newline. A no-break
/// space is not one: a break there splits what it binds.
bool _breakable(String char) =>
    char == ' ' || char == '​' || char == '\n' || char == '\t';

/// Characters that end a word for the decision 124 gap's measure.
bool _wordEnd(String char) => _breakable(char) || char == '\u00A0';

/// The line each character of [paragraph] is drawn on (-1 for a character
/// with no box), lines counted from 0 as [drawnLines] counts them.
List<int> drawnLineOf(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText();
  final out = List<int>.filled(text.length, -1);
  var line = -1;
  double? top;
  for (var i = 0; i < text.length; i++) {
    // Each box as tall as its whole line, so a small run (the "USD" before
    // a figure) and a large one on one line share a top.
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
      boxHeightStyle: ui.BoxHeightStyle.max,
    );
    if (boxes.isEmpty || boxes.first.right - boxes.first.left <= 0) {
      out[i] = line;
      continue;
    }
    final box = boxes.first;
    if (top == null || box.top > top + .5) {
      line++;
      top = box.top;
    }
    out[i] = line;
  }
  return out;
}

/// The width a paragraph's lines are broken to.
double _lineWidth(RenderParagraph paragraph) {
  final max = paragraph.constraints.maxWidth;
  return max.isFinite ? max : paragraph.size.width;
}

/// Units that never split across lines (PM decision 93): a count and its
/// noun (a Retry-After countdown's "30 seconds" and "2 minutes" too, PM
/// decision 128 (1)), a currency and its amount, a month and its day (and a
/// weekday before it), a compact range's dash and its last day.
final _units = <RegExp>[
  RegExp(
    r'\d+[ \u00A0](?:guests?|nights?|passengers?|travell?ers?|adults?|'
    r'stays?|days?|cars?|fares?|rooms?|stops?|bags?|hours?|h|min|'
    r'seconds?|minutes?)\b',
  ),
  RegExp(r'\b(?:USD|CAD|EUR|GBP|BZD)[ \u00A0]\d'),
  RegExp(
    r'\b(?:(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun),[ \u00A0])?'
    r'(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[ \u00A0]\d{1,2}\b',
  ),
  RegExp(
    r'(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[ \u00A0]\d{1,2}'
    r'[ \u00A0\u2060]*–[ \u00A0\u2060]*\d{1,2}\b(?!,)',
  ),
  // A closing place kept whole (PM decision 95): "(Toronto time)".
  RegExp(r'\((?:[A-Z][\p{L}.]*[ \u00A0])+time\)', unicode: true),
];

/// An airport or counter code: three capitals standing alone.
final _code = RegExp(r'(?<![A-Za-z])[A-Z]{3}(?![A-Za-z])');

/// What decision 124 forbids in [paragraph], each as a short sentence:
///
/// * a drawn line that starts with the " · " separator's dot;
/// * a break inside a word without a hyphen, unless that single word is
///   wider than its line at the size it is drawn (its capped size), the
///   310% gap decision 124 records; and a break at a no-break space, which
///   splits what the text binds;
/// * a unit split from its number, or a closing place split ([_units]);
/// * a cut paragraph (ellipsized, or one line wider than its box) that
///   holds an airport or counter code.
///
/// [gaps] collects the breaks the gap allows, for the report.
List<String> paragraphDefects(RenderParagraph paragraph, {List<String>? gaps}) {
  final text = paragraph.text.toPlainText();
  final shown = '"${text.replaceAll('\u00A0', ' ').replaceAll('\u2060', '')}"';
  final out = <String>[];
  if (text.trim().isEmpty) return out;
  final lineOf = drawnLineOf(paragraph);
  final lines = lineOf.fold<int>(-1, (a, b) => b > a ? b : a) + 1;
  // The dot alone is a joiner glued to the part before it in a row.
  final dotOnly = text.replaceAll(RegExp('[\\s\u00A0\u2060]'), '') == '·';
  for (var i = 1; i < text.length; i++) {
    final line = lineOf[i];
    if (line <= 0) continue;
    // The first drawn character of a line.
    var previous = i - 1;
    while (previous >= 0 && lineOf[previous] == line) {
      previous--;
    }
    if (previous != i - 1) continue;
    final head = text.substring(i).replaceFirst(RegExp('^[\u2060​]+'), '');
    if (!dotOnly && head.startsWith('·')) {
      out.add('line starts with " · ": $shown');
    }
    // Skip the zero-width characters before the line's first glyph.
    var before = i - 1;
    while (before > 0 && (text[before] == '\u2060')) {
      before--;
    }
    final a = text[before];
    final b = text[i];
    if (_breakable(a) || _breakable(b)) continue;
    if (a == '￼' || b == '￼') continue;
    if (a == '-' || a == '‐') continue;
    if (a == '\u00A0' || b == '\u00A0') {
      out.add('break at a no-break space: $shown');
      continue;
    }
    // A break inside a word: allowed only for a word wider than its line.
    var start = before;
    while (start > 0 && !_wordEnd(text[start - 1])) {
      start--;
    }
    var end = i;
    while (end < text.length && !_wordEnd(text[end])) {
      end++;
    }
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: end),
    );
    final width = boxes.fold<double>(
      0,
      (sum, box) => sum + box.right - box.left,
    );
    final word = text.substring(start, end);
    if (width > _lineWidth(paragraph) - .5) {
      gaps?.add('"$word" (wider than its line) in $shown');
    } else {
      out.add('"$word" broken inside in $shown');
    }
  }
  // An amount alone ("USD 486.00") moves its figure under its code where
  // the line cannot hold both, by design (Amount); a caption's amount keeps
  // them together.
  final amountAlone = RegExp(r'^[A-Z]{3} [\d.,]+$').hasMatch(text);
  if (lines > 1) {
    for (final unit
        in amountAlone ? _units.where((unit) => unit != _units[1]) : _units) {
      for (final match in unit.allMatches(text)) {
        final first = lineOf[match.start];
        final last = lineOf[match.end - 1];
        if (first >= 0 && last >= 0 && first != last) {
          out.add(
            'unit "${match[0]!.replaceAll('\u00A0', ' ')}" split in '
            '$shown',
          );
        }
      }
    }
  }
  if (_code.hasMatch(text)) {
    final cut =
        paragraph.didExceedMaxLines ||
        (lines <= 1 &&
            paragraph.getMaxIntrinsicWidth(double.infinity) >
                paragraph.size.width + .5);
    if (cut) out.add('code cut: $shown');
  }
  return out;
}

/// [paragraphDefects] of every paragraph laid out on screen, each once.
List<String> textDefectsOnScreen({List<String>? gaps}) => {
  for (final paragraph in paragraphsOnScreen())
    if (paragraph.attached && paragraph.hasSize)
      ...paragraphDefects(paragraph, gaps: gaps),
}.toList();
