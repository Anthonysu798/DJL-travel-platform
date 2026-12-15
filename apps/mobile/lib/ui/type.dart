/// Geist, the only face, set as "Ticket and Ledger" reads it on a phone
/// (mobile.md 4.2).
///
/// Both bundled files are variable (wght 100 to 900). Flutter does not drive
/// the axis from [FontWeight], so every style pins `wght` through
/// [FontVariation] and carries the nearest [FontWeight] for font matching.
/// Because the axis is pinned, Flutter's own Bold Text substitution has no
/// effect: [DjlType.of] reads the setting and adds 150 to every weight
/// (capped at 900). Increase Contrast steps Secondary text up to Ink.
///
/// Every style is tabular, so prices, times, dates, counts and references
/// never shift as they change.
library;

import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../core/travel_icons.dart';
import '../core/travel_assets.dart';
import 'documents.dart' show WordFit, keepUnitsTogether, plainText;
import 'tokens.dart';

/// The type scale for one combination of reader settings. Use
/// [DjlType.of] in widgets; [DjlType.regular] only where no context exists
/// (the Material theme).
final class DjlType {
  DjlType._({
    required this.boldText,
    required this.highContrast,
    this.assetPackage,
  });
  final String? assetPackage;

  /// The family registered in pubspec.yaml.
  static const family = 'Geist';

  /// The latin-ext subset ("Hôtel", "Montréal", "Québec"); a character in
  /// neither subset falls back to the platform face.
  static const fallback = ['GeistExt'];

  /// Bold Text adds this to every weight.
  static const boldStep = 150.0;

  /// Display, large and sheet titles (display, largeTitle, boardTitle,
  /// title1, title2) follow the reader's text size up to this factor, as
  /// chrome does, so a long word never breaks (PM decisions 77 and 109);
  /// body text, amounts, labels and actions still grow to 200%. [FitText]
  /// applies it with [FitText.title].
  static const titleScaleCap = 1.5;

  /// The reader's text scaler, capped for a title role at [titleScaleCap].
  static TextScaler titleScaler(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: titleScaleCap);

  static final _cache = <int, DjlType>{};

  /// The scale for the reader's Bold Text and Increase Contrast settings.
  static DjlType of(BuildContext context) => resolve(
    assetPackage: DefaultAssetBundle.of(context) is TravelAssets
        ? TravelAssets.package
        : null,
    boldText: MediaQuery.maybeBoldTextOf(context) ?? false,
    highContrast: MediaQuery.maybeHighContrastOf(context) ?? false,
  );

  /// The scale for explicit settings (the theme, tests).
  static DjlType resolve({
    bool boldText = false,
    bool highContrast = false,
    String? assetPackage,
  }) => _cache.putIfAbsent(
    (boldText ? 1 : 0) |
        (highContrast ? 2 : 0) |
        (assetPackage == null ? 0 : 4),
    () => DjlType._(
      boldText: boldText,
      highContrast: highContrast,
      assetPackage: assetPackage,
    ),
  );

  /// The default scale: no Bold Text, standard contrast.
  static DjlType get regular => resolve();

  final bool boldText;
  final bool highContrast;

  /// The weight actually drawn for a designed [weight].
  double weightFor(double weight) =>
      boldText ? math.min(weight + boldStep, 900) : weight;

  /// The nearest [FontWeight] to a wght axis value, for font matching.
  static FontWeight nearestWeight(double wght) =>
      FontWeight.values[((wght / 100).round() - 1).clamp(0, 8)];

  /// Secondary text, stepped up to Ink under Increase Contrast.
  Color get secondary => highContrast ? DjlColor.ink : DjlColor.secondary;

  /// Sizes at or below this draw as designed; reading text stays legible.
  static const compactFloor = 14.0;

  /// How much of the designed step above [compactFloor] a size keeps. The
  /// owner asked for a concise, default-sized app (13 December 2026): a
  /// 44 pt display draws near 32, a 24 pt figure near 20, and body text near
  /// 15, so the hierarchy holds while nothing shouts.
  static const compactRatio = .62;

  /// Weights above this keep [compactWeightRatio] of their step, so 800
  /// draws near 720 and headings read firm, not heavy.
  static const compactWeightFloor = 600.0;
  static const compactWeightRatio = .6;

  /// The size actually drawn for a designed [size].
  static double compactSize(double size) => size <= compactFloor
      ? size
      : compactFloor + (size - compactFloor) * compactRatio;

  /// The weight actually designed for a spec [weight], before Bold Text.
  static double compactWeight(double weight) => weight <= compactWeightFloor
      ? weight
      : compactWeightFloor + (weight - compactWeightFloor) * compactWeightRatio;

  /// A Geist style. [trackingEm] is letter spacing in em, as the spec gives
  /// it. Sizes and weights pass through the compact scale
  /// ([compactSize], [compactWeight]).
  TextStyle geist(
    double size,
    double weight, {
    double height = 1.3,
    double trackingEm = 0,
    Color? color,
    bool tabular = true,
  }) {
    size = compactSize(size);
    // Tight display tracking eases as the size comes down.
    if (trackingEm < -.02) trackingEm = math.max(trackingEm, -.03);
    final wght = weightFor(compactWeight(weight));
    return TextStyle(
      inherit: true,
      fontFamily: family,
      package: assetPackage,
      fontFamilyFallback: fallback,
      fontSize: size,
      fontWeight: nearestWeight(wght),
      fontVariations: [FontVariation('wght', wght)],
      height: height,
      letterSpacing: trackingEm * size,
      color: color ?? DjlColor.ink,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
      leadingDistribution: TextLeadingDistribution.even,
    );
  }

  // Display and titles.

  /// "Explore Canada" only.
  late final display = geist(44, 800, height: .98, trackingEm: -.04);

  /// Tab roots: My Trips, Account.
  late final largeTitle = geist(34, 780, height: 1.04, trackingEm: -.035);

  /// Explore boards.
  late final boardTitle = geist(26, 790, height: 1.08, trackingEm: -.035);

  /// Results title, detail and receipt names.
  late final title1 = geist(28, 760, height: 1.06, trackingEm: -.03);

  /// Sheet titles, the quote title.
  late final title2 = geist(22, 720, height: 1.15, trackingEm: -.025);

  /// Result cards, place rows.
  late final cardTitle = geist(21, 730, height: 1.12, trackingEm: -.025);

  /// Task sections: always smaller than the money they introduce.
  late final section = geist(19, 700, height: 1.2, trackingEm: -.015);

  /// iOS navigation titles, row titles.
  late final headline = geist(17, 650, height: 1.3, trackingEm: -.01);

  /// The Android top app bar title.
  late final appBarTitle = geist(20, 640, height: 1.2, trackingEm: -.015);

  // Reading and labels.

  /// Leads and terms.
  late final body = geist(16, 400, height: 1.45);

  /// Ledger rows, timeline text.
  late final callout = geist(15, 450, height: 1.4);

  /// Field labels, chips.
  late final label = geist(14, 600, height: 1.35);

  /// Meta and helpers.
  late final caption = geist(13, 450, height: 1.35, color: secondary);

  /// The label above a ticket value.
  late final ticketLabel = geist(12.5, 600, height: 1.2, color: secondary);

  /// Tab bar labels (11 pt floor); [tabSelected] for the current section.
  late final tab = geist(11.5, 560, height: 1.15, color: secondary);
  late final tabSelected = geist(11.5, 700, height: 1.15);

  /// Pill and button labels.
  late final button = geist(15.5, 640, height: 1.15);

  /// Booking references: tabular, tracked open (+0.02em) because the latin
  /// subset has no slashed zero.
  late final reference = geist(15, 600, height: 1.3, trackingEm: .02);

  // Figures: every price, time, date, count and reference.

  /// The checkout final total.
  late final figXL = geist(40, 800, height: 1, trackingEm: -.035);

  /// Times on dated routes, detail and receipt totals.
  late final figL = geist(30, 770, height: 1.05, trackingEm: -.03);

  /// Card totals, the stub amount.
  late final figM = geist(24, 750, height: 1.1, trackingEm: -.025);

  /// Board prices, trip stub totals.
  late final figS = geist(17, 700, height: 1.25, trackingEm: -.01);

  /// Airport and counter codes.
  late final code = geist(40, 760, height: 1, trackingEm: -.04);

  /// "USD" before every figure.
  late final currency = geist(
    13,
    650,
    height: 1,
    trackingEm: .02,
    color: secondary,
  );
}

/// Text that never breaks inside a word (PM decisions 82 and 109): one
/// [Text] in [style] that wraps between words (or after the hyphen of a
/// long compound), and that is set just small enough for its widest word
/// to fit when a single word is wider than the line, never below the body
/// size at 100% text ([WordFit]). Titles, choice-row labels, stepper labels
/// and board city names use it.
///
/// [cap] first caps the reader's text size for this text ([FitText.title]
/// caps a title role at [DjlType.titleScaleCap]); otherwise it follows the
/// reader's size exactly whenever its words fit. A word kept whole with a
/// word joiner after its hyphen ("Check-\u2060in", [keepUnitsTogether]) is
/// measured as one word.
///
/// It measures the width it is given, so it cannot sit inside an intrinsic
/// measurement (IntrinsicHeight, IntrinsicWidth).
class FitText extends StatelessWidget {
  const FitText(
    this.text, {
    required this.style,
    this.cap,
    this.textAlign,
    this.semanticsLabel,
    this.maxLines,
    this.overflow,
    super.key,
  });

  /// A title: capped at [DjlType.titleScaleCap], then fitted to its widest
  /// word.
  const FitText.title(
    this.text, {
    required this.style,
    this.textAlign,
    this.semanticsLabel,
    this.maxLines,
    this.overflow,
    super.key,
  }) : cap = DjlType.titleScaleCap;

  final String text;
  final TextStyle style;

  /// The most this text grows with the reader's size; null follows it.
  final double? cap;
  final TextAlign? textAlign;
  final String? semanticsLabel;

  /// The most lines it takes before [overflow] (a stub's title lead).
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final text = trCopy(context, this.text);
      final reader = MediaQuery.textScalerOf(context);
      final scaler = cap == null ? reader : reader.clamp(maxScaleFactor: cap!);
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
        textAlign: textAlign,
        semanticsLabel: trCopy(context, semanticsLabel),
        maxLines: maxLines,
        overflow: overflow,
        textScaler: identical(fitted, reader) ? null : fitted,
      );
    },
  );
}

/// "YYZ → BZE" as it is listened to: "YYZ to BZE" (PM decision 107).
String spokenRoute(String text) =>
    plainText(text).replaceAll(' → ', ' to ').replaceAll('→', ' to ');

/// A line holding a route arrow ("YYZ → BZE", "Fri, Jan 8, 10:00 → Mon,
/// Jan 11, 10:00") drawn as one [Text.rich] in [style], with each arrow
/// drawn as the stroke-rounded arrow glyph ([TravelIcons.routeArrow]) sized
/// to the cap height and centred on the codes, never as a U+2192 character
/// that a fallback face would draw (PM decision 107). The glyph scales with
/// the text, as the codes do.
///
/// [text] may carry [keepUnitsTogether]'s bindings. Each arrow is set with
/// the word before it, and with the word after it where a no-break space
/// binds them ("YYZ\u00A0→\u00A0BZE"), as one unit that never breaks: the
/// two codes stay on one line with their arrow, and a pick-up time keeps
/// its arrow at the end of its line, the drop-off moving to the next one.
/// A line never starts with the arrow. It reads as [semanticsLabel], or as
/// the line with each arrow read as the word "to" ([spokenRoute]).
///
/// Where a unit is wider than the line (very large text on a narrow
/// capsule), the whole line is set just small enough for it to fit
/// ([scalerFor]): a code is never clipped, a date never split (PM decision
/// 124). It measures the width it is given, so it cannot sit inside an
/// intrinsic measurement.
class RouteText extends StatelessWidget {
  const RouteText(
    this.text, {
    required this.style,
    this.semanticsLabel,
    super.key,
  });

  final String text;
  final TextStyle style;
  final String? semanticsLabel;

  /// The glyph's arrowhead spans half its box, so the box is twice the cap
  /// height of Geist (710 units of 1000).
  static const capHeightEm = .71;

  /// The units of [text]: plain runs, and each arrow with the word it is
  /// set with on either side; a unit an arrow may break after is followed
  /// by a zero-width break.
  static List<({String text, bool route, bool breakAfter})> units(String text) {
    final out = <({String text, bool route, bool breakAfter})>[];
    var last = 0;
    for (final match in RegExp(
      '[ \\u00A0]?\\u2192([ \\u00A0]?)',
    ).allMatches(text)) {
      if (match.start < last) continue;
      var start = match.start;
      while (start > last &&
          text[start - 1] != ' ' &&
          text[start - 1] != '\n') {
        start--;
      }
      final breakAfter = match[1] == ' ';
      var end = match.end;
      if (!breakAfter) {
        while (end < text.length && text[end] != ' ' && text[end] != '\n') {
          end++;
        }
      }
      if (start > last) {
        out.add((
          text: text.substring(last, start),
          route: false,
          breakAfter: false,
        ));
      }
      out.add((
        text: text.substring(start, end),
        route: true,
        breakAfter: breakAfter,
      ));
      last = end;
    }
    if (last < text.length) {
      out.add((text: text.substring(last), route: false, breakAfter: false));
    }
    return out;
  }

  /// One route unit ("YYZ\u00A0→\u00A0BZE", "10:00\u00A0→") as unscaled
  /// spans: its words, and the glyph sitting on the baseline in place of
  /// the arrow and the spaces around it.
  static InlineSpan unitSpan(String unit, TextStyle style) {
    final parts = unit.split(RegExp('[ \\u00A0]?\\u2192[ \\u00A0]?'));
    return TextSpan(
      style: style,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0)
            WidgetSpan(
              alignment: PlaceholderAlignment.aboveBaseline,
              baseline: TextBaseline.alphabetic,
              child: RouteArrow(style: style),
            ),
          if (parts[i].isNotEmpty) TextSpan(text: parts[i]),
        ],
      ],
    );
  }

  /// [text] as the spans of one paragraph: plain runs as text, each route
  /// unit as one placeholder holding its own single line.
  static List<InlineSpan> routeSpans(String text, TextStyle style) => [
    for (final unit in units(text)) ...[
      if (unit.route)
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: _RouteUnit(unit.text, style: style),
        )
      else
        TextSpan(text: unit.text),
      if (unit.breakAfter) const TextSpan(text: '\u200B'),
    ],
  ];

  /// How many lines [text] takes as a [RouteText] in [style] at [scaler]
  /// across [width], each route unit measured as it is drawn.
  static int lineCount(
    String text,
    TextStyle style,
    double width, {
    TextScaler scaler = TextScaler.noScaling,
  }) {
    final fontSize = style.fontSize ?? 14;
    final factor = fontSize == 0 ? 0.0 : scaler.scale(fontSize) / fontSize;
    final dimensions = <PlaceholderDimensions>[];
    for (final unit in units(text)) {
      if (!unit.route) continue;
      final inner = TextPainter(
        text: unitSpan(unit.text, style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      );
      final arrows = '→'.allMatches(unit.text).length;
      inner.setPlaceholderDimensions([
        for (var i = 0; i < arrows; i++)
          PlaceholderDimensions(
            size: RouteArrow.sizeFor(style),
            alignment: PlaceholderAlignment.aboveBaseline,
            baseline: TextBaseline.alphabetic,
          ),
      ]);
      inner.layout();
      dimensions.add(
        PlaceholderDimensions(
          size: inner.size * factor,
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          baselineOffset:
              inner.computeDistanceToActualBaseline(TextBaseline.alphabetic) *
              factor,
        ),
      );
      inner.dispose();
    }
    final painter = TextPainter(
      text: TextSpan(style: style, children: routeSpans(text, style)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..setPlaceholderDimensions(dimensions);
    painter.layout(maxWidth: math.max(0, width));
    final lines = painter.computeLineMetrics().length;
    painter.dispose();
    return lines;
  }

  /// The width of one route unit drawn on one line in [style], unscaled.
  static double _unitWidth(String unit, TextStyle style) {
    final painter = TextPainter(
      text: unitSpan(unit, style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    );
    final arrows = '→'.allMatches(unit).length;
    painter
      ..setPlaceholderDimensions([
        for (var i = 0; i < arrows; i++)
          PlaceholderDimensions(
            size: RouteArrow.sizeFor(style),
            alignment: PlaceholderAlignment.aboveBaseline,
            baseline: TextBaseline.alphabetic,
          ),
      ])
      ..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// The widest run of [text] a line can never break as a [RouteText] in
  /// [style] at [scaler]: a route unit ("YYZ → BZE", "10:00 →") as drawn,
  /// or a word of a plain run.
  static double widestRun(
    String text,
    TextStyle style, {
    TextScaler scaler = TextScaler.noScaling,
  }) {
    final fontSize = style.fontSize ?? 14;
    final factor = fontSize == 0 ? 0.0 : scaler.scale(fontSize) / fontSize;
    var widest = 0.0;
    for (final unit in units(text)) {
      widest = math.max(
        widest,
        unit.route
            ? _unitWidth(unit.text, style) * factor
            : WordFit.widestWord(unit.text, style, scaler: scaler),
      );
    }
    return widest;
  }

  /// The text scaler a [RouteText] of [text] is drawn at across [width]:
  /// the reader's own [scaler] while every unit fits the line, otherwise one
  /// scaled down just far enough for the widest (never below the body size
  /// at 100% text, as [WordFit.scalerFor]), so a code is never clipped and
  /// a date never split (PM decision 124).
  static TextScaler scalerFor(
    String text,
    TextStyle style,
    double width, {
    TextScaler scaler = TextScaler.noScaling,
  }) {
    final measured = widestRun(text, style, scaler: scaler);
    if (measured <= width || width <= 0) return scaler;
    final base = style.fontSize ?? 14;
    final floor = math.min(WordFit.floorSize, scaler.scale(base));
    var size = math.max(floor, scaler.scale(base) * width / measured);
    var fitted = TextScaler.linear(size / base);
    for (
      var i = 0;
      i < 12 && size > floor && widestRun(text, style, scaler: fitted) > width;
      i++
    ) {
      size = math.max(floor, size * .98);
      fitted = TextScaler.linear(size / base);
    }
    return fitted;
  }

  @override
  Widget build(BuildContext context) {
    final resolved = WordFit.resolve(context, style);
    return LayoutBuilder(
      builder: (context, constraints) {
        final reader = MediaQuery.textScalerOf(context);
        final fitted = constraints.hasBoundedWidth
            ? scalerFor(text, resolved, constraints.maxWidth, scaler: reader)
            : reader;
        return Text.rich(
          TextSpan(children: routeSpans(text, resolved)),
          style: style,
          semanticsLabel: trCopy(context, semanticsLabel ?? spokenRoute(text)),
          textScaler: identical(fitted, reader) ? null : fitted,
        );
      },
    );
  }
}

/// A route unit inside a [RouteText]: one line that never wraps, laid out
/// at the unscaled size (the line around it scales it with the text).
class _RouteUnit extends StatelessWidget {
  const _RouteUnit(this.unit, {required this.style});

  final String unit;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Text.rich(
    RouteText.unitSpan(unit, style),
    softWrap: false,
    maxLines: 1,
    textScaler: TextScaler.noScaling,
  );
}

/// The route arrow inside a [RouteText]: a box as tall as the cap height of
/// [style], sitting on the baseline, with the stroke-rounded arrow centred
/// in it and a space's breadth either side. Its stroke follows the weight
/// of [style], so it reads as heavy as the codes beside it. It reads "to".
/// Laid out at the unscaled size: the line scales it with the text.
class RouteArrow extends StatelessWidget {
  const RouteArrow({required this.style, super.key});

  final TextStyle style;

  /// The box the arrow takes at [style]'s unscaled size: the drawn arrow
  /// (14 of the glyph's 24 units) with a narrow space either side, as tall
  /// as the cap height.
  static Size sizeFor(TextStyle style) {
    final fontSize = style.fontSize ?? 14;
    final cap = fontSize * RouteText.capHeightEm;
    return Size(cap * 2 * 14 / 24 + fontSize * .28 * 2, cap);
  }

  @override
  Widget build(BuildContext context) {
    final fontSize = style.fontSize ?? 14;
    final cap = fontSize * RouteText.capHeightEm;
    final size = cap * 2;
    var weight = 400.0;
    for (final variation in style.fontVariations ?? const <FontVariation>[]) {
      if (variation.axis == 'wght') weight = variation.value;
    }
    // About the stem of the letters beside it, in the glyph's 24 units.
    final stroke = (1.4 + (weight - 400) / 460).clamp(1.2, 2.4);
    return Semantics(
      label: trCopy(context, 'to'),
      excludeSemantics: true,
      child: SizedBox.fromSize(
        size: sizeFor(style),
        child: OverflowBox(
          minWidth: size,
          maxWidth: size,
          minHeight: size,
          maxHeight: size,
          child: TravelIcon(
            TravelIcons.routeArrow,
            size: size,
            color: style.color,
            strokeWidth: stroke,
          ),
        ),
      ),
    );
  }
}
