/// Documents: white sheets resting on the desk, the money stub inside them,
/// photographs with their inset outline, stamps and section heads.
library;

import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/travel_icons.dart';
import 'actions.dart';
import 'glyph.dart';
import 'money.dart';
import 'loading.dart' show photoFrame;
import 'tokens.dart';
import 'type.dart';

/// A photograph with the 1 px inset outline (pure black at 8%). A missing or
/// broken image is a Desk panel that says so ("Property photo unavailable");
/// no photograph is ever faked or stood in for another place.
///
/// [semanticLabel] names a photo that carries meaning on its own; leave it
/// null when the surrounding card already describes it (it is then
/// decorative and excluded). The placeholder's text is always read.
class PhotoFrame extends StatelessWidget {
  const PhotoFrame({
    required this.image,
    this.radius = DjlRadius.inner,
    this.aspectRatio,
    this.height,
    this.semanticLabel,
    this.missingLabel = 'Property photo unavailable',
    super.key,
  });

  final ImageProvider? image;
  final double radius;
  final double? aspectRatio;
  final double? height;
  final String? semanticLabel;
  final String missingLabel;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    final image = this.image;
    final body = image == null
        ? _Missing(missingLabel)
        : Image(
            image: image,
            fit: BoxFit.cover,
            frameBuilder: photoFrame,
            semanticLabel: trCopy(context, semanticLabel),
            excludeFromSemantics: semanticLabel == null,
            errorBuilder: (context, _, _) => _Missing(missingLabel),
          );
    final framed = ClipRRect(
      borderRadius: shape,
      child: Stack(
        fit: StackFit.expand,
        children: [
          body,
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: shape,
                border: Border.all(color: DjlColor.photoOutline),
              ),
            ),
          ),
        ],
      ),
    );
    if (aspectRatio != null) {
      return AspectRatio(aspectRatio: aspectRatio!, child: framed);
    }
    return SizedBox(height: height, width: double.infinity, child: framed);
  }
}

class _Missing extends StatelessWidget {
  const _Missing(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return ColoredBox(
      color: DjlColor.desk,
      // In a small frame at large text the label scales down rather than
      // being cut off.
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(DjlSpace.sm),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TravelIcon(
                  TravelIcons.photoMissing,
                  size: 22,
                  color: t.secondary,
                  strokeWidth: TravelIcons.restStroke,
                ),
                const SizedBox(height: 6),
                Text(
                  trCopy(context, label),
                  style: t.caption,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lines that break between words only (PM decisions 75 and 82): a
/// document title is measured word by word so no word is ever split across
/// two lines. A hyphenated compound ("Montréal-Trudeau") may break after its
/// hyphen, as line breaking allows, so each part is measured on its own.
abstract final class WordFit {
  /// The spaces a line may break at: no-break spaces (U+00A0, U+2007,
  /// U+202F) keep their neighbours together, as line breaking does.
  static final _space = RegExp(
    '[\t\n\v\f\r \u1680\u2000-\u2006\u2008-\u200A\u2028\u2029'
    '\u205F\u3000]+',
  );

  /// A hyphen (or a hyphen-minus) that ends a part of a compound, followed
  /// by a letter: a line may break after it.
  static final _hyphen = RegExp('(?<=[\\-\u2010])(?=\\p{L})', unicode: true);

  /// The words of [text]: the runs between the spaces a line may break at,
  /// with a hyphenated compound split after each hyphen ("Montréal-",
  /// "Trudeau").
  static Iterable<String> words(String text) => text
      .split(_space)
      .expand((word) => word.split(_hyphen))
      .where((word) => word.isNotEmpty);

  /// The smallest size a title is set at to fit its widest word: the body
  /// size at 100% text (PM decision 82). A word still wider than the column
  /// at that size breaks rather than shrinking further.
  /// The body size at 100% text: 16 pt as designed, through the compact
  /// scale ([DjlType.compactSize]).
  static const floorSize = 15.24;

  /// [style] as a [Text] in [context] draws it: merged over the ambient
  /// [DefaultTextStyle], with the platform's Bold Text weight, so a
  /// measurement matches the line the title really sets.
  static TextStyle resolve(BuildContext context, TextStyle style) {
    var resolved = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.maybeBoldTextOf(context) ?? false) {
      resolved = resolved.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    return resolved;
  }

  /// The width of the widest word of [text] set in [style] at [scaler].
  static double widestWord(
    String text,
    TextStyle style, {
    TextScaler scaler = TextScaler.noScaling,
    TextDirection textDirection = TextDirection.ltr,
  }) {
    var widest = 0.0;
    for (final word in words(text)) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: textDirection,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return widest;
  }

  /// Whether every word of [text] fits on one line of [width].
  static bool fits(
    String text,
    TextStyle style,
    double width, {
    TextScaler scaler = TextScaler.noScaling,
    TextDirection textDirection = TextDirection.ltr,
  }) =>
      widestWord(text, style, scaler: scaler, textDirection: textDirection) <=
      width;

  /// The text scaler at which every word of [text] fits on one line of
  /// [width]: the reader's own [scaler] whenever its words already fit (a
  /// long title then wraps between words), otherwise one scaled down just
  /// far enough for the widest word, so a single word wider than the column
  /// is set a little smaller rather than split.
  static TextScaler scalerFor(
    String text,
    TextStyle style,
    double width, {
    TextScaler scaler = TextScaler.noScaling,
    TextDirection textDirection = TextDirection.ltr,
  }) {
    double widest(TextScaler s) =>
        widestWord(text, style, scaler: s, textDirection: textDirection);
    final measured = widest(scaler);
    if (measured <= width || width <= 0) return scaler;
    final base = style.fontSize ?? 14;
    // Never below the body size at 100% text, nor above the reader's size.
    final floor = math.min(floorSize, scaler.scale(base));
    // Advances shrink almost linearly with the size; step down from the
    // linear estimate until the widest word fits.
    var size = math.max(floor, scaler.scale(base) * width / measured);
    var fitted = TextScaler.linear(size / base);
    for (var i = 0; i < 12 && size > floor && widest(fitted) > width; i++) {
      size = math.max(floor, size * .98);
      fitted = TextScaler.linear(size / base);
    }
    return fitted;
  }
}

/// A document's title (the quote, the receipt, a trip stub, a stay card):
/// one [Text] in [style] that wraps between words only (or after the hyphen
/// of a compound). When a single word is wider than the line, the title is
/// set just small enough for that word to fit, never below the body size at
/// 100% text (PM decisions 75 and 82); otherwise it follows the reader's
/// text size exactly.
///
/// It measures the width it is given, so it cannot sit inside an intrinsic
/// measurement (IntrinsicHeight, IntrinsicWidth).
class DocumentTitle extends StatelessWidget {
  const DocumentTitle(this.text, {required this.style, super.key});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      final fitted = constraints.hasBoundedWidth
          ? WordFit.scalerFor(
              text,
              WordFit.resolve(context, style),
              constraints.maxWidth,
              scaler: scaler,
              textDirection: Directionality.of(context),
            )
          : scaler;
      return Text(
        trCopy(context, text),
        style: style,
        textScaler: identical(fitted, scaler) ? null : fitted,
      );
    },
  );
}

/// A white document resting on the desk: quotes, receipts, result cards.
/// Its edge is a shadow ring, not an outline; under Increase Contrast it
/// gains a Control Border.
class DjlDocument extends StatelessWidget {
  const DjlDocument({
    required this.child,
    this.padding = const EdgeInsets.all(DjlSpace.lg),
    this.radius = DjlRadius.document,
    this.raised = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// The search ticket only (Raised Means Actionable).
  final bool raised;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: DjlColor.paper,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: raised ? DjlShadow.raised : DjlShadow.rest,
      border: djlHighContrast(context)
          ? Border.all(color: DjlColor.control)
          : null,
    ),
    child: child,
  );
}

/// The stub inside a document: one step off white, concentric with it (a
/// 20 radius at an 8 inset of a 28 document). It holds the money.
class DjlStub extends StatelessWidget {
  const DjlStub({
    required this.child,
    this.padding = const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
    this.radius = DjlRadius.inner,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: DjlColor.stub,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: child,
  );
}

/// [text] with every space inside parentheses made a no-break space
/// (U+00A0), so a closing "(Toronto time)" moves to the next line whole
/// rather than breaking inside it (PM decision 95); with each " · "
/// separator's dot held to the word before it, so a drawn line never starts
/// with the dot (PM decision 112): "Free until Fri, Feb 5, 2027 · 10:00
/// (Toronto time)" breaks after the dot, never before it; and with a dash
/// between two figures joined (a word joiner, U+2060), so an hours range
/// such as "07:00–23:00" is never split at its dash (PM decision 93).
/// Screen readers are given [text] itself ([plainText] of the result).
String keepParenthesesWhole(String text) => text
    .replaceAllMapped(
      RegExp(r'\(([^()]*)\)'),
      (match) => '(${match[1]!.replaceAll(' ', _noBreakSpace)})',
    )
    .replaceAll(' \u00B7 ', '$_noBreakSpace\u00B7 ')
    .replaceAllMapped(
      RegExp(r'(?<=\d)\u2013(?=\d)'),
      (_) => '\u2013$_wordJoiner',
    );

/// A stamp's value as drawn (PM decision 112): "Wed, Dec 9, 2026 · 08:59
/// (Toronto time)" keeps its date and time together on one line wherever
/// that line fits [width], and breaks only before its closing place,
/// which stays whole ([keepParenthesesWhole]). Where the date and time
/// alone are wider than the line (very large text), they are bound as
/// [keepUnitsTogether] binds them, so the line may break after the
/// separator's dot; where even that would split a word, with only their
/// units bound (a year may take the next line); and where even that would,
/// between their words, the dot never starting a line. The result differs
/// from [value] only by no-break spaces and word joiners ([plainText] of
/// it is [value]). [StampRow] sets the value just small enough for its
/// units to fit ([stampUnits]), so it never comes to that last.
String keepStampTogether(
  String value, {
  required TextStyle style,
  required double width,
  TextScaler scaler = TextScaler.noScaling,
}) {
  final match = RegExp(r'^(.*\S) (\([^()]*\))$').firstMatch(value);
  final head = match?[1] ?? value;
  final place = match?[2];
  bool fits(String text) =>
      WordFit.widestWord(text, style, scaler: scaler) <= width;
  final units = keepUnitsTogether(head);
  final loose = keepUnitsTogether(head, phrases: false);
  final whole = units.replaceAll(' ', _noBreakSpace);
  final drawnHead = fits(whole)
      ? whole
      : fits(units)
      ? units
      : fits(loose)
      ? loose
      : head.replaceAll(' \u00B7 ', '$_noBreakSpace\u00B7 ');
  if (place == null) return drawnHead;
  final kept = keepParenthesesWhole(place);
  return '$drawnHead ${fits(kept) ? kept : place}';
}

/// A stamp's value bound only as far as it may never break: its date and
/// time units ([keepUnitsTogether] loosely) and its closing place whole.
/// The widest of its runs is the narrowest line [keepStampTogether] keeps
/// every unit of it on (PM decisions 95 and 124).
String stampUnits(String value) {
  final match = RegExp(r'^(.*\S) (\([^()]*\))$').firstMatch(value);
  final head = match?[1] ?? value;
  final place = match?[2];
  final units = keepUnitsTogether(head, phrases: false);
  return place == null ? units : '$units ${keepParenthesesWhole(place)}';
}

/// The no-break space and the word joiner [keepUnitsTogether] draws with.
const _noBreakSpace = '\u00A0';
const _wordJoiner = '\u2060';

/// [text] as drawn: its no-break spaces read as spaces and its word joiners
/// dropped, which is the exact sentence screen readers are given.
String plainText(String text) =>
    text.replaceAll(_noBreakSpace, ' ').replaceAll(_wordJoiner, '');

/// A caption or stub line ("Round trip \u00B7 1 passenger", "2 nights \u00B7 Jan 8 \u2013
/// 10", "Fri, Jan 8, 10:00 \u2192 Mon, Jan 11, 10:00") with its units kept
/// together (PM decision 93): a line breaks at the " \u00B7 " separators, never
/// inside "1 passenger", "2 nights", "1 guest", "Jan 8 \u2013 10", "Sat, Feb 6",
/// "USD 39.00 a day" or "YYZ \u2192 BZE", and a separator's dot never starts a
/// line.
///
/// Where one part is longer than a line can hold at large text, it may also
/// break, in this order of preference, after the dash of a range between two
/// weekday dates ("Sat, Feb 6 \u2013" / "Mon, Feb 8"), after the arrow between a
/// pick-up and a drop-off, before a time that follows a date ("Fri, Jan 8,"
/// / "10:00"), and between the words of free text longer than 16 characters
/// (a room or counter name), so no line is ever cut inside a word.
///
/// A short hyphenated word ("Drop-off", "Pick-up", "Check-in") never breaks
/// at its hyphen either, so "Drop-off 10:00" moves to the next line whole
/// rather than leaving "Drop-" behind; a hyphenated word longer than 10
/// characters (a place name) keeps its hyphens as break points.
///
/// The spaces it binds become no-break spaces (U+00A0), and a compact
/// range's dash and a short word's hyphen are followed by a word joiner
/// (U+2060); both draw as the original text. Screen readers and tests are
/// given the original text ([plainText] of the result).
///
/// With [phrases] false, the words of short free text ("Lake View King",
/// "Belize City") are left free, a word before a figure other than a time
/// ("until 24 hours") and a year after a date may take the next line, and a
/// short word may break at its own hyphen (PM decision 119): only the units
/// above stay bound, so a name longer than its line at very large text
/// wraps between its words rather than inside one (PM decision 124).
/// [KeptText] binds them where its lines would otherwise split them.
String keepUnitsTogether(String text, {bool phrases = true}) => text
    .split(' \u00B7 ')
    .map(
      (part) => phrases
          ? _joinShortHyphens(_bindUnits(part))
          : _bindUnits(part, phrases: false),
    )
    .join('$_noBreakSpace\u00B7 ');

/// A word of letters joined by hyphens ("Drop-off"); [_joinShortHyphens]
/// joins the hyphens of those of at most 10 characters.
final _shortHyphenated = RegExp(
  r'(?<![\p{L}\-])\p{L}+(?:-\p{L}+)+(?![\p{L}\-])',
  unicode: true,
);

String _joinShortHyphens(String text) => text.replaceAllMapped(
  _shortHyphenated,
  (match) => match[0]!.length > 10
      ? match[0]!
      : match[0]!.replaceAll('-', '-$_wordJoiner'),
);

final _weekday = RegExp(r'^(Mon|Tue|Wed|Thu|Fri|Sat|Sun),$');
final _month = RegExp(r'^(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)$');
final _code = RegExp(r'^[A-Z]{3}$');
final _clock = RegExp(r'^\d{1,2}:\d{2}');
final _year = RegExp(r'^\d{4}\b');
final _digit = RegExp(r'\d');

String _bindUnits(String segment, {bool phrases = true}) {
  final words = segment.split(' ');
  if (words.length < 2) return segment;
  final digits = _digit.hasMatch(segment);
  // Short free text ("Round trip", "Any cabin", "Lake View King") stays on
  // one line; longer free text wraps between its words.
  final shortText = segment.length <= 16;
  final out = StringBuffer(words.first);
  for (var i = 1; i < words.length; i++) {
    final prev = words[i - 1];
    final next = words[i];
    final String space;
    if (next == '\u2013' || next == '\u2192' || next == '\u00B7') {
      // A dash, an arrow or a dot never starts a line.
      space = _noBreakSpace;
    } else if (prev == '\u2013') {
      // A range between weekday dates may break after its dash; a compact
      // range ("Jan 8 \u2013 10", "Jan 31 \u2013 Feb 1") never does.
      space = _weekday.hasMatch(next) ? ' ' : '$_wordJoiner$_noBreakSpace';
    } else if (prev == '\u2192') {
      // Between two airport codes the route stays whole; between a pick-up
      // and a drop-off it may break after the arrow.
      space = _code.hasMatch(next) && !segment.contains(',')
          ? _noBreakSpace
          : ' ';
    } else if (prev.endsWith(',') && _clock.hasMatch(next)) {
      // A time after a date may take the next line ("Fri, Jan 8," / "10:00").
      space = ' ';
    } else if (!phrases && prev.endsWith(',') && _year.hasMatch(next)) {
      // Bound loosely, a year may take the next line ("Fri, Feb 5," /
      // "2027"), as a time after a date may.
      space = ' ';
    } else if (_weekday.hasMatch(prev) ||
        (_month.hasMatch(prev) && next.startsWith(_digit)) ||
        (_code.hasMatch(prev) && next.startsWith(_digit)) ||
        prev.startsWith(_digit) ||
        // A word and the figure after it; bound loosely, only a label and
        // its time ("Drop-off 10:00"): "until 24 hours" may break.
        (phrases ? next.startsWith(_digit) : _clock.hasMatch(next)) ||
        prev.length == 1) {
      // A date, an amount, a number and its unit, a label and its time.
      space = _noBreakSpace;
    } else {
      // Words: bound in a short phrase or a short line of units ("USD
      // 39.00 a day"), free in longer text.
      space = phrases && (shortText || (digits && segment.length <= 24))
          ? _noBreakSpace
          : ' ';
    }
    out
      ..write(space)
      ..write(next);
  }
  return out.toString();
}

/// How a [KeptText] binds its words.
enum KeptBinding {
  /// A caption, stub line, recent row or capsule line: its units together
  /// ([keepUnitsTogether]).
  units,

  /// A sentence that may end in a parenthetical place ("… 15:00 (Toronto
  /// time)"): its units together as [units] binds them, the place whole,
  /// each " · " dot held to the word before it, an hours range kept at its
  /// dash ([keepParenthesesWhole]); a line may still break before the
  /// place.
  sentence,

  /// The money binding (PM decision 134 (3)): a sentence that puts an
  /// amount inside its text ("New quote. The previous total was USD
  /// 360.00.") binds each amount's currency code to its figure
  /// ([keepAmountsTogether]) and nothing else, so "USD 360.00" moves to the
  /// next line whole rather than leaving "USD" at a line's end; every other
  /// word space stays free.
  money,
}

/// An amount in running text: a three-letter currency code, a space, then
/// a figure, optionally signed ("USD 360.00", "-USD 5.00", "JPY 175,400");
/// never a code before a time ("BZE 10:00").
final _amountInText = RegExp(
  r'(?<![\p{L}\d])(-?[A-Z]{3}) (?=\d[\d,]*(?:\.\d+)?(?![\d:]))',
  unicode: true,
);

/// [text] with each amount's code bound to its figure by a no-break space
/// ([KeptBinding.money]); [plainText] of the result is [text].
String keepAmountsTogether(String text) => text.replaceAllMapped(
  _amountInText,
  (match) => '${match[1]}$_noBreakSpace',
);

/// A caption, stub line, recent row or capsule line as decisions 93, 112
/// and 124 draw it at every text size, on the width it is given:
///
/// * its units stay together ("1 guest", "2 nights", "Jan 8 – 10", "Sat,
///   Jan 9", "10:00"), and each " · " separator binds to the word before
///   it, so no drawn line starts with the dot ([keepUnitsTogether]);
/// * short free text ("Lake View King") stays on one line where that line
///   holds it, and wraps between its words where it does not (ordinary word
///   spaces stay breakable), so a name never breaks inside a word;
/// * where a unit, a word or a parenthetical place ("(Toronto time)") is
///   still wider than the line (very large text on a narrow column), the
///   text is set just small enough for it to fit, never below the body
///   size at 100% ([WordFit.scalerFor]), rather than split.
///
/// It is one [Text] of the bound string, read as [semanticsLabel] when one
/// is given. Unlike a [LayoutBuilder] it answers intrinsic measurements (a
/// [FitRow]'s lead, an [IntrinsicHeight]) as the bound text at the reader's
/// size would.
class KeptText extends StatelessWidget {
  const KeptText(
    this.text, {
    required this.style,
    this.binding = KeptBinding.units,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.semanticsLabel,
    this.textWidthBasis,
    this.plainWhenSafe = false,
    this.textScaler,
    super.key,
  });

  /// The words as written (no-break spaces and word joiners are added here).
  final String text;
  final TextStyle style;
  final KeptBinding binding;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;

  /// Draws [text] exactly as written wherever that already keeps the rules
  /// on the width it is given ([keepsRules]: on one line, or wrapping only
  /// between units and words), and bound only where a line would otherwise
  /// split a unit, start with the dot or break inside a word: for labels,
  /// rows and sentences that read as written at their usual sizes (a pill's
  /// "Done · 2 nights", a recent search's dates, a terms sentence).
  final bool plainWhenSafe;

  /// The text's own scaler, when it is not the reader's (a route line's
  /// anchors set a little smaller); null follows the reader's size.
  final TextScaler? textScaler;

  /// [text] bound as tightly as [binding] binds it (short phrases kept on
  /// one line), and as loosely (only its units: the words of free text left
  /// free).
  static ({String tight, String loose}) bindings(
    String text,
    KeptBinding binding,
  ) => switch (binding) {
    KeptBinding.units => (
      tight: keepUnitsTogether(text),
      loose: keepUnitsTogether(text, phrases: false),
    ),
    KeptBinding.sentence => (
      tight: _keepSentence(text, phrases: true),
      loose: _keepSentence(text, phrases: false),
    ),
    KeptBinding.money => (
      tight: keepAmountsTogether(text),
      loose: keepAmountsTogether(text),
    ),
  };

  /// A sentence bound as [KeptBinding.sentence] binds it.
  static String _keepSentence(String text, {required bool phrases}) =>
      keepParenthesesWhole(
        keepUnitsTogether(
          text,
          phrases: phrases,
        ).replaceAll('$_noBreakSpace(', ' ('),
      );

  /// The string and the text scaler [text] is drawn with in [style] across
  /// [width] at the reader's [scaler]:
  ///
  /// 1. as it has always been drawn (the [bindings]' tight string, a short
  ///    phrase kept on one line, or with [plainWhenSafe] the words as
  ///    written, a sentence's closing place kept whole), wherever its lines
  ///    keep the rules there;
  /// 2. else with its units bound, and only those its lines would
  ///    otherwise split (a word space of free text stays free, a word may
  ///    break at its own hyphen, PM decision 119);
  /// 3. else, where a unit or a word is wider than the line even so, set
  ///    just small enough for it to fit ([WordFit.scalerFor]) and bound as
  ///    in 2.
  static ({String text, TextScaler scaler}) fit(
    String text,
    TextStyle style,
    double width, {
    KeptBinding binding = KeptBinding.units,
    TextScaler scaler = TextScaler.noScaling,
    TextDirection textDirection = TextDirection.ltr,
    bool plainWhenSafe = false,
  }) {
    final (:tight, :loose) = bindings(text, binding);
    final base = !plainWhenSafe
        ? tight
        : binding == KeptBinding.sentence
        ? keepParenthesesWhole(text)
        : text;
    if (!width.isFinite || width <= 0) return (text: base, scaler: scaler);
    final plain = plainText(text);
    final units = _Slots.of(plain, loose);
    final baseSlots = _Slots.of(plain, base);
    if (units == null || baseSlots == null) {
      return (text: base, scaler: scaler);
    }
    bool keeps(_Slots slots, TextScaler at) =>
        _firstBreak(plain, slots, units, style, width, at, textDirection) ==
        null;
    if (keeps(baseSlots, scaler)) return (text: base, scaler: scaler);
    // Only the units a line would split, from the base's own bindings that
    // are units.
    _Slots? bindAsNeeded(TextScaler at) {
      var slots = baseSlots.intersect(units);
      for (var round = 0; round < plain.length + 1; round++) {
        final broken = _firstBreak(
          plain,
          slots,
          units,
          style,
          width,
          at,
          textDirection,
        );
        if (broken == null) return slots;
        final bound = slots.bindAt(broken, units);
        if (bound == null) return null;
        slots = bound;
      }
      return null;
    }

    final needed = bindAsNeeded(scaler);
    if (needed != null) return (text: needed.render(plain), scaler: scaler);
    final fitted = WordFit.scalerFor(
      loose,
      style,
      width,
      scaler: scaler,
      textDirection: textDirection,
    );
    final small = bindAsNeeded(fitted);
    return (text: (small ?? units).render(plain), scaler: fitted);
  }

  /// The first place where [plain] bound with [slots], laid out across
  /// [width], breaks a line against the rules [units] stand for: the plain
  /// index a line starts at when it starts with the " · " dot, after a
  /// unit's space or joined hyphen, at a bound space (forced) or inside a
  /// word; null when every line keeps them.
  static int? _firstBreak(
    String plain,
    _Slots slots,
    _Slots units,
    TextStyle style,
    double width,
    TextScaler scaler,
    TextDirection textDirection,
  ) {
    final (:drawn, :source) = slots.renderMapped(plain);
    final painter = TextPainter(
      text: TextSpan(text: drawn, style: style),
      textDirection: textDirection,
      textScaler: scaler,
    )..layout(maxWidth: width);
    try {
      for (final line in painter.computeLineMetrics().skip(1)) {
        final start = painter
            .getPositionForOffset(Offset(-1e4, line.baseline - line.ascent / 2))
            .offset;
        if (start <= 0 || start >= drawn.length) continue;
        final at = source[start];
        if (drawn.startsWith('\u00B7', start)) return at;
        final before = drawn[start - 1];
        final free =
            before == ' ' ||
            before == '\n' ||
            before == '\t' ||
            before == '\u200B' ||
            before == '-' ||
            before == '\u2010';
        if (!free) return at;
        if (units.holds(at)) return at;
      }
      return null;
    } finally {
      painter.dispose();
    }
  }

  /// Whether [span], laid out across [width] as written, already keeps the
  /// rules [bound] (its plain text bound as [bindings] binds it) stands
  /// for: every line starts after a space or a word's own hyphen that
  /// [bound] leaves free, never with the " · " dot, and never inside a
  /// word.
  static bool keepsRules(
    InlineSpan span,
    String bound,
    double width, {
    TextScaler scaler = TextScaler.noScaling,
    TextDirection textDirection = TextDirection.ltr,
  }) {
    final written = span.toPlainText();
    final plain = plainText(written);
    final units = _Slots.of(plain, bound);
    final slots = _Slots.of(plain, written);
    if (units == null || slots == null) return false;
    if (slots.render(plain) != written) return false;
    final painter = TextPainter(
      text: span,
      textDirection: textDirection,
      textScaler: scaler,
    )..layout(maxWidth: width);
    try {
      final (:drawn, :source) = slots.renderMapped(plain);
      for (final line in painter.computeLineMetrics().skip(1)) {
        final start = painter
            .getPositionForOffset(Offset(-1e4, line.baseline - line.ascent / 2))
            .offset;
        if (start <= 0 || start >= drawn.length) continue;
        if (drawn.startsWith('\u00B7', start)) return false;
        final before = drawn[start - 1];
        if (before != ' ' &&
            before != '\n' &&
            before != '\t' &&
            before != '\u200B' &&
            before != '-' &&
            before != '\u2010') {
          return false;
        }
        if (units.holds(source[start])) return false;
      }
      return true;
    } finally {
      painter.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ambient = MediaQuery.textScalerOf(context);
    final reader = textScaler ?? ambient;
    final resolved = WordFit.resolve(context, style);
    final direction = Directionality.of(context);
    final inherited = DefaultTextStyle.of(context);
    final text = trCopy(context, this.text);
    return _KeptBuilder(
      measure: _KeptMeasure(
        text: text,
        style: resolved,
        binding: binding,
        scaler: reader,
        textDirection: direction,
        textAlign: textAlign ?? inherited.textAlign ?? TextAlign.start,
        maxLines: maxLines ?? inherited.maxLines,
        ellipsis: (overflow ?? inherited.overflow) == TextOverflow.ellipsis,
        textWidthBasis: textWidthBasis ?? inherited.textWidthBasis,
        plainWhenSafe: plainWhenSafe,
      ),
      builder: (context, constraints) {
        final fitted = fit(
          text,
          resolved,
          constraints.maxWidth,
          binding: binding,
          scaler: reader,
          textDirection: direction,
          plainWhenSafe: plainWhenSafe,
        );
        return Text(
          fitted.text,
          style: style,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: overflow,
          // Read as the exact words, never the drawn spacing (PM decision
          // 112): text drawn as written where it can be reads its words.
          semanticsLabel: trCopy(
            context,
            semanticsLabel ??
                (plainWhenSafe && fitted.text != text ? plainText(text) : null),
          ),
          textWidthBasis: textWidthBasis,
          textScaler: identical(fitted.scaler, ambient) ? null : fitted.scaler,
        );
      },
    );
  }
}

/// Where a bound string differs from its plain words: the spaces it makes
/// no-break spaces and the characters it follows with a word joiner, by
/// their index in the plain words.
@immutable
class _Slots {
  const _Slots(this.spaces, this.joins);

  final Set<int> spaces;
  final Set<int> joins;

  /// The slots [bound] takes over [plain] (null where it is not [plain]
  /// with spaces bound and joiners added).
  static _Slots? of(String plain, String bound) {
    final spaces = <int>{};
    final joins = <int>{};
    var j = 0;
    for (var i = 0; i < plain.length; i++) {
      while (j < bound.length && bound[j] == _wordJoiner) {
        if (i > 0) joins.add(i - 1);
        j++;
      }
      if (j >= bound.length) return null;
      if (bound[j] == _noBreakSpace && plain[i] == ' ') {
        spaces.add(i);
      } else if (bound[j] != plain[i]) {
        return null;
      }
      j++;
    }
    while (j < bound.length && bound[j] == _wordJoiner) {
      joins.add(plain.length - 1);
      j++;
    }
    if (j != bound.length) return null;
    return _Slots(spaces, joins);
  }

  /// Whether a line may not start at plain index [at]: after a bound space
  /// or a joined character.
  bool holds(int at) => spaces.contains(at - 1) || joins.contains(at - 1);

  _Slots intersect(_Slots other) => _Slots(
    spaces.intersection(other.spaces),
    joins.intersection(other.joins),
  );

  /// These slots with the one of [units] that holds a line from starting at
  /// [at] (or the space before a dot that starts it) bound too; null when
  /// [units] binds nothing there, or it is bound already.
  _Slots? bindAt(int at, _Slots units) {
    final before = at - 1;
    if (units.spaces.contains(before) && !spaces.contains(before)) {
      return _Slots({...spaces, before}, joins);
    }
    if (units.joins.contains(before) && !joins.contains(before)) {
      return _Slots(spaces, {...joins, before});
    }
    return null;
  }

  /// [plain] drawn with these slots.
  String render(String plain) => renderMapped(plain).drawn;

  /// [plain] drawn with these slots, with the plain index of each drawn
  /// character (a joiner takes the index of the character after it).
  ({String drawn, List<int> source}) renderMapped(String plain) {
    final out = StringBuffer();
    final source = <int>[];
    for (var i = 0; i < plain.length; i++) {
      out.write(spaces.contains(i) ? _noBreakSpace : plain[i]);
      source.add(i);
      if (joins.contains(i)) {
        out.write(_wordJoiner);
        source.add(i + 1);
      }
    }
    source.add(plain.length);
    return (drawn: out.toString(), source: source);
  }
}

/// What a [KeptText] measures with when asked for its intrinsic sizes.
@immutable
class _KeptMeasure {
  const _KeptMeasure({
    required this.text,
    required this.style,
    required this.binding,
    required this.scaler,
    required this.textDirection,
    required this.textAlign,
    required this.maxLines,
    required this.ellipsis,
    required this.textWidthBasis,
    required this.plainWhenSafe,
  });

  final String text;
  final TextStyle style;
  final KeptBinding binding;
  final TextScaler scaler;
  final TextDirection textDirection;
  final TextAlign textAlign;
  final int? maxLines;
  final bool ellipsis;
  final TextWidthBasis textWidthBasis;
  final bool plainWhenSafe;

  /// The text laid out across [width] as the [KeptText] draws it there (or,
  /// for an unbounded width, bound as tightly as it can be).
  TextPainter layout(double width) {
    final fitted = KeptText.fit(
      text,
      style,
      width,
      binding: binding,
      scaler: scaler,
      textDirection: textDirection,
      plainWhenSafe: plainWhenSafe,
    );
    return TextPainter(
      text: TextSpan(text: fitted.text, style: style),
      textDirection: textDirection,
      textAlign: textAlign,
      textScaler: fitted.scaler,
      maxLines: maxLines,
      ellipsis: ellipsis ? '\u2026' : null,
      textWidthBasis: textWidthBasis,
    )..layout(maxWidth: width.isFinite ? math.max(0, width) : double.infinity);
  }

  T measure<T>(double width, T Function(TextPainter painter) read) {
    final painter = layout(width);
    final value = read(painter);
    painter.dispose();
    return value;
  }

  @override
  bool operator ==(Object other) =>
      other is _KeptMeasure &&
      other.text == text &&
      other.style == style &&
      other.binding == binding &&
      other.scaler == scaler &&
      other.textDirection == textDirection &&
      other.textAlign == textAlign &&
      other.maxLines == maxLines &&
      other.ellipsis == ellipsis &&
      other.textWidthBasis == textWidthBasis &&
      other.plainWhenSafe == plainWhenSafe;

  @override
  int get hashCode => Object.hash(
    text,
    style,
    binding,
    scaler,
    textDirection,
    textAlign,
    maxLines,
    ellipsis,
    textWidthBasis,
    plainWhenSafe,
  );
}

/// A [LayoutBuilder] that answers intrinsic and dry measurements from its
/// [measure] instead of refusing them.
class _KeptBuilder extends ConstrainedLayoutBuilder<BoxConstraints> {
  const _KeptBuilder({required this.measure, required super.builder});

  final _KeptMeasure measure;

  @override
  RenderAbstractLayoutBuilderMixin<BoxConstraints, RenderBox>
  createRenderObject(BuildContext context) => _RenderKeptBuilder(measure);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderKeptBuilder renderObject,
  ) => renderObject.measure = measure;
}

class _RenderKeptBuilder extends RenderBox
    with
        RenderObjectWithChildMixin<RenderBox>,
        RenderObjectWithLayoutCallbackMixin,
        RenderAbstractLayoutBuilderMixin<BoxConstraints, RenderBox> {
  _RenderKeptBuilder(this._measure);

  _KeptMeasure _measure;
  set measure(_KeptMeasure value) {
    if (value == _measure) return;
    _measure = value;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      _measure.measure(double.infinity, (painter) => painter.minIntrinsicWidth);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _measure.measure(double.infinity, (painter) => painter.maxIntrinsicWidth);

  @override
  double computeMinIntrinsicHeight(double width) =>
      _measure.measure(width, (painter) => painter.height);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _measure.measure(width, (painter) => painter.height);

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      constraints.constrain(
        _measure.measure(
          constraints.maxWidth,
          (painter) => Size(painter.width, painter.height),
        ),
      );

  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) => _measure.measure(
    constraints.maxWidth,
    (painter) => painter.computeDistanceToActualBaseline(baseline),
  );

  @override
  void performLayout() {
    final constraints = this.constraints;
    runLayoutCallback();
    final child = this.child;
    if (child != null) {
      child.layout(constraints, parentUsesSize: true);
      size = constraints.constrain(child.size);
    } else {
      size = constraints.smallest;
    }
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      child?.getDistanceToActualBaseline(baseline) ??
      super.computeDistanceToActualBaseline(baseline);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      child?.hitTest(result, position: position) ?? false;

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child != null) context.paintChild(child, offset);
  }
}

/// A quiet stamp on a document ("Quote expires", "Updated 09:41"): a label
/// over a tabular value, static (no countdown, no colour change). The value
/// never breaks inside a parenthetical place ("(Toronto time)" stays on one
/// line, [keepParenthesesWhole]).
class StampRow extends StatelessWidget {
  const StampRow({
    required this.label,
    required this.value,
    this.icon = TravelIcons.time,
    super.key,
  });

  final String label;
  final String value;
  final TravelIconData icon;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return MergeSemantics(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: DjlColor.stub,
          borderRadius: BorderRadius.circular(DjlRadius.control),
        ),
        child: Row(
          children: [
            TravelIcon(
              icon,
              size: 18,
              color: DjlColor.ink,
              strokeWidth: 1.7,
              scaleWithText: true,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(trCopy(context, label), style: t.ticketLabel),
                  const SizedBox(height: 2),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final style = t.geist(15, 620, height: 1.3);
                      if (!constraints.hasBoundedWidth) {
                        return Text(
                          trCopy(context, keepParenthesesWhole(value)),
                          semanticsLabel: trCopy(context, value),
                          style: style,
                        );
                      }
                      final resolved = WordFit.resolve(context, style);
                      final reader = MediaQuery.textScalerOf(context);
                      // Where the date, the time or the closing place is
                      // wider than the line even unbound to its words (very
                      // large text), the value is set just small enough
                      // for each to stay whole (PM decisions 95 and 124).
                      final scaler = WordFit.scalerFor(
                        stampUnits(value),
                        resolved,
                        constraints.maxWidth,
                        scaler: reader,
                      );
                      return Text(
                        trCopy(
                          context,
                          keepStampTogether(
                            value,
                            style: resolved,
                            width: constraints.maxWidth,
                            scaler: scaler,
                          ),
                        ),
                        semanticsLabel: trCopy(context, value),
                        style: style,
                        textScaler: identical(scaler, reader) ? null : scaler,
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A task section's heading (19 / 700, always smaller than the money it
/// introduces) with an optional trailing text action. It is a semantics
/// header, so screen readers can move by it.
///
/// It keeps the 1.5x title cap, fitted to its widest word (PM decision
/// 124). Given the [labels] style of the scaled labels the section
/// introduces, it never renders smaller than them (PM decisions 132 (19)
/// and 134 (1)): past the size where the capped heading would fall under
/// those labels, which follow the reader's size, it grows with them, and
/// no further ([capFor]).
class SectionHead extends StatelessWidget {
  const SectionHead(
    this.title, {
    this.action,
    this.onAction,
    this.labels,
    super.key,
  });

  final String title;
  final String? action;
  final VoidCallback? onAction;

  /// The style of the labels the section introduces; null keeps the plain
  /// title cap.
  final TextStyle? labels;

  /// The most [heading] grows with [reader] so it is never drawn smaller
  /// than [label]: the title cap, or past it the labels' own size.
  static double capFor(TextScaler reader, TextStyle heading, TextStyle label) {
    final size = heading.fontSize ?? 14;
    final capped = reader
        .clamp(maxScaleFactor: DjlType.titleScaleCap)
        .scale(size);
    final floor = reader.scale(label.fontSize ?? 14);
    return capped >= floor ? DjlType.titleScaleCap : floor / size;
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final labels = this.labels;
    final heading = Semantics(
      header: true,
      child: labels == null
          ? FitText.title(trCopy(context, title), style: t.section)
          : FitText(
              trCopy(context, title),
              style: t.section,
              cap: capFor(MediaQuery.textScalerOf(context), t.section, labels),
            ),
    );
    if (action == null) return heading;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: DjlSpace.sm,
      children: [
        heading,
        TextAction(trCopy(context, action!), onPressed: onAction),
      ],
    );
  }
}

/// A status card inside a document: the money area of a pending, refused or
/// already-booked quote. The face of the document stays above it.
class StatusCard extends StatelessWidget {
  const StatusCard({
    required this.message,
    this.tone = DjlTone.neutral,
    this.detail,
    this.children = const [],
    this.live = true,
    super.key,
  });

  /// The exact sentence (server or parity-tested copy).
  final String message;
  final DjlTone tone;
  final String? detail;
  final List<Widget> children;

  /// A polite live region: its content changes with the state.
  final bool live;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final (bg, fg, icon) = switch (tone) {
      DjlTone.warning => (
        DjlColor.warningSurface,
        DjlColor.warning,
        TravelIcons.warning,
      ),
      DjlTone.error => (
        DjlColor.errorSurface,
        DjlColor.error,
        TravelIcons.error,
      ),
      DjlTone.success => (
        DjlColor.successSurface,
        DjlColor.success,
        TravelIcons.included,
      ),
      DjlTone.neutral ||
      DjlTone.ink => (DjlColor.desk, DjlColor.ink, TravelIcons.info),
    };
    final style = t.geist(15.5, 600, height: 1.4, color: fg);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(DjlSpace.md),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(DjlRadius.control),
        border: djlHighContrast(context) ? Border.all(color: fg) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            liveRegion: live,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LineGlyph(
                  icon,
                  size: 18,
                  line: style,
                  color: fg,
                  strokeWidth: 1.8,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // An amount in the sentence stays whole (PM
                      // decision 134 (3)); read as the exact words.
                      KeptText(
                        trCopy(context, message),
                        semanticsLabel: trCopy(context, message),
                        style: style,
                        binding: KeptBinding.money,
                        plainWhenSafe: true,
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          trCopy(context, detail!),
                          style: t.geist(14.5, 450, height: 1.4, color: fg),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}
