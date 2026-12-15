/// Money and status: the amount, status pills, cancellation tiers and the
/// ledger (rows, the double rule and the binding total).
library;

import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/travel_icons.dart';
import 'documents.dart' show KeptBinding, KeptText, WordFit, plainText;
import 'glyph.dart';
import 'tokens.dart';
import 'type.dart';

/// A money amount: a small currency code, then the figure, both tabular.
///
/// It is **one** [Text.rich] whose plain text is exactly the formatted
/// string ("USD 486.00": the code span, a normal space, the figure span), and
/// one semantics node with that same label, so `find.text('USD 486.00')`
/// and screen readers read what the API formats. It is never truncated: at
/// a width that cannot hold it, the figure moves under the code.
///
/// The code and the figure are each an unbreakable piece (PM decisions 124
/// and 132 (2)): they stack when they do not fit side by side, and where
/// the figure alone is wider than its line (very large text) the amount is
/// set just small enough for it to fit, so a figure never wraps inside
/// itself ("USD 31" / "6.00").
class Amount extends StatelessWidget {
  const Amount(
    this.text, {
    this.figure,
    this.onInk = false,
    this.textAlign,
    super.key,
  });

  /// The formatted amount, for example "USD 486.00".
  final String text;

  /// The figure's style; defaults to [DjlType.figM].
  final TextStyle? figure;

  /// On the Ink price stub: white figure, 74% white code.
  final bool onInk;
  final TextAlign? textAlign;

  /// Splits "USD 486.00" into its currency code and figure; a string without
  /// a three-letter code is all figure. A negative amount ("-USD 5.00", as
  /// the web formats it, PM decision 126 (7)) keeps its minus with the
  /// figure: ("USD", "-5.00").
  static (String?, String) split(String text) {
    final match = RegExp(r'^(-?)([A-Z]{3}) (.+)$').firstMatch(text);
    if (match == null) return (null, text);
    return (match.group(2), '${match.group(1)}${match.group(3)!}');
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final (code, value) = split(trCopy(context, text));
    final fig = (figure ?? t.figM).copyWith(
      color: onInk ? DjlColor.onInk : (figure?.color ?? DjlColor.ink),
    );
    final size = math.min(13.0, (fig.fontSize ?? 13) * .86);
    final cur = t.currency.copyWith(
      fontSize: size,
      letterSpacing: .02 * size,
      color: onInk ? DjlColor.onInkQuiet : t.secondary,
    );
    // A negative amount draws its minus at the figure's size, leading the
    // code as the formatter writes it ("-USD 5.00"), so the plain text and
    // the spoken label stay the exact formatted words.
    final minus = code != null && value.startsWith('-');
    final figureText = minus ? value.substring(1) : value;
    return Semantics(
      label: trCopy(context, text),
      excludeSemantics: true,
      child: FitAmount(
        piece: _widestPiece(context, [
          if (code != null)
            TextSpan(
              children: [
                if (minus) TextSpan(text: '-', style: fig),
                TextSpan(text: code, style: cur),
              ],
            ),
          TextSpan(text: figureText, style: fig),
        ]),
        child: Text.rich(
          TextSpan(
            children: [
              if (minus) TextSpan(text: '-', style: fig),
              if (code != null)
                TextSpan(text: trCopy(context, '$code '), style: cur),
              TextSpan(text: figureText, style: fig),
            ],
          ),
          textAlign: textAlign,
        ),
      ),
    );
  }

  /// The width of the widest of [pieces] (the code, the figure) as a
  /// [Text] in [context] draws it: the ambient style, Bold Text and the
  /// reader's text size.
  static double _widestPiece(BuildContext context, List<TextSpan> pieces) {
    final base = WordFit.resolve(context, const TextStyle());
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    var widest = 0.0;
    for (final piece in pieces) {
      final painter = TextPainter(
        text: TextSpan(style: base, children: [piece]),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    return widest;
  }
}

/// Lays out an amount's paragraph ([Amount]) so its unbreakable [piece]s
/// (the currency code and the figure, the widest [piece] wide) are never
/// broken: given a line at least [piece] wide, the paragraph lays out as
/// it is, its code and figure side by side or stacked; given a narrower
/// line, the paragraph is laid out [piece] wide (code over figure) and set
/// just small enough to fit the line, never wrapping inside the figure.
class FitAmount extends SingleChildRenderObjectWidget {
  const FitAmount({required this.piece, required super.child, super.key});

  /// The width of the widest piece that may never break.
  final double piece;

  @override
  RenderFitAmount createRenderObject(BuildContext context) =>
      RenderFitAmount(piece: piece);

  @override
  void updateRenderObject(BuildContext context, RenderFitAmount renderObject) =>
      renderObject.piece = piece;
}

/// The render object of [FitAmount].
class RenderFitAmount extends RenderProxyBox {
  RenderFitAmount({required double piece}) : _piece = piece;

  double get piece => _piece;
  double _piece;
  set piece(double value) {
    if (value == _piece) return;
    _piece = value;
    markNeedsLayout();
  }

  /// The share of its laid-out size the paragraph is drawn at: 1 unless a
  /// piece is wider than the line.
  double get scale => _scale;
  double _scale = 1;

  /// The width the paragraph is laid out at when a piece is wider than
  /// [maxWidth], or null when it fits as it is. A pixel of slack keeps the
  /// piece's own line from breaking on rounding.
  double? _innerWidth(double maxWidth) =>
      maxWidth.isFinite && piece > maxWidth ? piece.ceilToDouble() + 1 : null;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    final inner = _innerWidth(constraints.maxWidth);
    if (inner == null) return child.getDryLayout(constraints);
    final size = child.getDryLayout(BoxConstraints(maxWidth: inner));
    return constraints.constrain(size * (constraints.maxWidth / size.width));
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    final inner = _innerWidth(constraints.maxWidth);
    if (inner == null) {
      _scale = 1;
      child.layout(constraints, parentUsesSize: true);
      size = child.size;
      return;
    }
    child.layout(BoxConstraints(maxWidth: inner), parentUsesSize: true);
    _scale = constraints.maxWidth / child.size.width;
    size = constraints.constrain(child.size * _scale);
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    final inner = _innerWidth(width);
    if (inner == null) return super.computeMinIntrinsicHeight(width);
    return (child?.getMinIntrinsicHeight(inner) ?? 0) * width / inner;
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    final inner = _innerWidth(width);
    if (inner == null) return super.computeMaxIntrinsicHeight(width);
    return (child?.getMaxIntrinsicHeight(inner) ?? 0) * width / inner;
  }

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_scale == 1) {
      layer = null;
      context.paintChild(child, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (context, offset) => context.paintChild(child, offset),
      oldLayer: layer is TransformLayer ? layer! as TransformLayer : null,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    if (_scale == 1) return child.hitTest(result, position: position);
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) => child.hitTest(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (_scale != 1) transform.multiply(_transform);
  }
}

/// The tones a status or notice can carry. Status is always a word, never
/// colour alone.
enum DjlTone { success, warning, error, neutral, ink }

(Color, Color) _toneColors(DjlTone tone) => switch (tone) {
  DjlTone.success => (DjlColor.successSurface, DjlColor.success),
  DjlTone.warning => (DjlColor.warningSurface, DjlColor.warning),
  DjlTone.error => (DjlColor.errorSurface, DjlColor.error),
  DjlTone.neutral => (DjlColor.desk, DjlColor.ink),
  DjlTone.ink => (DjlColor.ink, DjlColor.onInk),
};

/// A status in words: mint confirmed, amber pending, rose declined, Desk for
/// everything else, Ink for an issued document. A dot (or [icon]) leads the
/// word; the pill wraps at large text instead of truncating. Under Increase
/// Contrast it gains a 1 px border in its text colour.
class StatusPill extends StatelessWidget {
  const StatusPill(
    this.label, {
    this.tone = DjlTone.neutral,
    this.icon,
    this.iconReveal = 1,
    super.key,
  });

  final String label;
  final DjlTone tone;
  final TravelIconData? icon;

  /// How much of [icon] is drawn, from its left edge: 1 draws it whole. The
  /// receipt runs it from 0 to draw its confirmed check once (mobile.md
  /// 4.6); a check's stroke runs left to right, so the reveal follows it.
  /// The pill's layout never changes with it.
  final double iconReveal;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final (bg, fg) = _toneColors(tone);
    final style = t.geist(13, 620, height: 1.2, color: fg);
    // The dot or glyph grows with the text (capped at 1.5x) and stays on
    // the first line when the word wraps.
    final dot = TravelIcons.glyphSize(context, 6);
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsetsDirectional.fromSTEB(10, 5, 12, 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(DjlRadius.pill),
        border: djlHighContrast(context) ? Border.all(color: fg) : null,
      ),
      // A one-line word sits centred in the 28 pt capsule; a wrapped one
      // keeps its dot on the first line.
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: 1,
        heightFactor: 1,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null)
              ClipRect(
                clipper: iconReveal >= 1 ? null : _RevealClipper(iconReveal),
                clipBehavior: iconReveal >= 1 ? Clip.none : Clip.hardEdge,
                child: LineGlyph(
                  icon!,
                  size: 14,
                  line: style,
                  color: fg,
                  strokeWidth: 2,
                ),
              )
            else
              SizedBox(
                height: LineGlyph.lineHeight(context, style),
                child: Center(
                  child: Container(
                    width: dot,
                    height: dot,
                    decoration: BoxDecoration(
                      color: fg,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 6),
            Flexible(child: Text(trCopy(context, label), style: style)),
          ],
        ),
      ),
    );
  }
}

/// The left [fraction] of a box: a glyph drawn up to there.
class _RevealClipper extends CustomClipper<Rect> {
  const _RevealClipper(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction.clamp(0.0, 1.0), size.height);

  @override
  bool shouldReclip(_RevealClipper oldClipper) =>
      oldClipper.fraction != fraction;
}

/// The cancellation tiers as the web tones them (`.cancel-tier`): free in
/// Success, fee, late and ended in Warning, none neutral.
enum TierTone { free, fee, late, ended, none }

(Color, Color, TravelIconData) _tierStyle(TierTone tier) => switch (tier) {
  TierTone.free => (
    DjlColor.successSurface,
    DjlColor.success,
    TravelIcons.included,
  ),
  TierTone.fee || TierTone.late || TierTone.ended => (
    DjlColor.warningSurface,
    DjlColor.warning,
    TravelIcons.fee,
  ),
  TierTone.none => (DjlColor.desk, DjlColor.ink, TravelIcons.excluded),
};

/// The server's cancellation sentence in its exact words, with a glyph that
/// names the tier without relying on colour (check for free, coins for a
/// fee, a cancel circle for none). No side bars.
///
/// A closing place such as "(Toronto time)" is kept whole on a line (PM
/// decision 95): it is drawn with no-break spaces inside its parentheses,
/// and screen readers are given the plain sentence, never a no-break space.
class TierLine extends StatelessWidget {
  const TierLine(this.text, {required this.tier, this.size = 14, super.key});

  final String text;
  final TierTone tier;

  /// The text size; 15 on detail, 14 on cards.
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final (_, color, icon) = _tierStyle(tier);
    final style = t.geist(size, 540, height: 1.35, color: color);
    // The glyph grows with the text (capped at 1.5x) and centres on the
    // first line at any text size.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LineGlyph(icon, size: 16, line: style, color: color, strokeWidth: 1.8),
        const SizedBox(width: 8),
        Expanded(
          child: KeptText(
            trCopy(context, text),
            semanticsLabel: trCopy(context, plainText(text)),
            style: style,
            binding: KeptBinding.sentence,
            plainWhenSafe: true,
          ),
        ),
      ],
    );
  }
}

/// A tier sentence on its tinted block: the whole block carries the tone
/// (quote, receipt, price details).
///
/// An optional [label] ("Cancellation") sits above the sentence, and an
/// optional [note] ("Free cancellation has ended." under a late tier) under
/// it, both aligned with the sentence after the glyph and in the tier's
/// tone (the label in Secondary for tier none). The block is read as one
/// node: label, sentence, note.
class TierBlock extends StatelessWidget {
  const TierBlock(
    this.text, {
    required this.tier,
    this.label,
    this.note,
    super.key,
  });

  final String text;
  final TierTone tier;

  /// The block's label above the sentence.
  final String? label;

  /// A second line under the sentence.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final (bg, fg, _) = _tierStyle(tier);
    final label = this.label;
    final note = this.note;
    // The label and the note line up with the sentence after the glyph,
    // which grows with the text (capped at 1.5x).
    final indent = EdgeInsetsDirectional.only(
      start: TravelIcons.glyphSize(context, 16) + 8,
    );
    final line = TierLine(text, tier: tier, size: 15);
    final Widget body = label == null && note == null
        ? line
        : MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (label != null) ...[
                  Padding(
                    padding: indent,
                    child: Text(
                      trCopy(context, label),
                      style: t.ticketLabel.copyWith(
                        color: tier == TierTone.none ? t.secondary : fg,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                line,
                if (note != null) ...[
                  const SizedBox(height: 2),
                  Padding(
                    padding: indent,
                    child: Text(
                      trCopy(context, note),
                      style: t.geist(14, 500, height: 1.35, color: fg),
                    ),
                  ),
                ],
              ],
            ),
          );
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 16, 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(DjlRadius.control),
        border: djlHighContrast(context) ? Border.all(color: fg) : null,
      ),
      child: body,
    );
  }
}

/// A 1 px divider (the seam between a document's face and its stub). Steps
/// up to Control Border under Increase Contrast.
class Hairline extends StatelessWidget {
  const Hairline({this.indent = 0, this.endIndent = 0, this.color, super.key});

  final double indent;
  final double endIndent;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(start: indent, end: endIndent),
    child: SizedBox(
      height: 1,
      width: double.infinity,
      child: ColoredBox(color: color ?? djlHairline(context)),
    ),
  );
}

/// Two Ink hairlines over every binding total, as a bookkeeper rules a
/// column. Both lines span the full width of the column they rule.
class DoubleRule extends StatelessWidget {
  const DoubleRule({this.color = DjlColor.ink, super.key});

  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 4.5,
      width: double.infinity,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        // Stretch: a line without a width of its own would lay out at zero
        // width and the rule would not be drawn at all.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 1, child: ColoredBox(color: color)),
          SizedBox(height: 1, child: ColoredBox(color: color)),
        ],
      ),
    ),
  );
}

/// One ledger line, read as one node ("Base price, USD 400.00").
///
/// Only amounts sit right-aligned against their label, as a ledger; an
/// amount that does not fit beside its label drops under it, left-aligned.
/// A text value ([LedgerRow.text]: "Sample Traveler", "Paid") always sits
/// under its label, so no screen becomes a right-aligned key and value table.
class LedgerRow extends StatelessWidget {
  const LedgerRow(
    this.label,
    this.amount, {
    this.note,
    this.strong = false,
    this.tone,
    super.key,
  }) : value = null;

  const LedgerRow.text(this.label, String this.value, {this.note, super.key})
    : amount = null,
      strong = false,
      tone = null;

  final String label;

  /// A formatted amount ("USD 400.00"), right-aligned.
  final String? amount;

  /// A text value, set under the label.
  final String? value;
  final String? note;
  final bool strong;

  /// A money signal for the amount (the amber "due at property").
  final DjlTone? tone;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final toned = tone == null ? null : _toneColors(tone!).$2;
    final labelStyle = strong
        ? t.geist(15, 650, height: 1.35)
        : t.geist(15, 450, height: 1.35, color: toned ?? t.secondary);
    final value = this.value;
    final Widget line;
    if (value != null) {
      line = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trCopy(context, label),
            style: t.geist(13, 560, height: 1.3, color: t.secondary),
          ),
          const SizedBox(height: 2),
          // A closing "(Toronto time)" is kept whole on a line, read as the
          // exact words (PM decision 95).
          KeptText(
            trCopy(context, value),
            semanticsLabel: trCopy(context, plainText(value)),
            style: t.geist(15.5, 560, height: 1.35),
            binding: KeptBinding.sentence,
            plainWhenSafe: true,
          ),
        ],
      );
    } else {
      final figure = t.geist(
        15,
        strong ? 700 : 580,
        height: 1.35,
        color: toned ?? DjlColor.ink,
      );
      final amount = Amount(this.amount!, figure: figure);
      line = djlStacks(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(trCopy(context, label), style: labelStyle),
                amount,
              ],
            )
          : Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 12,
              children: [
                Text(trCopy(context, label), style: labelStyle),
                amount,
              ],
            );
    }
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            line,
            if (note != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(trCopy(context, note!), style: t.caption),
              ),
          ],
        ),
      ),
    );
  }
}

/// The binding total under the double rule: the label (and its caption) on
/// the left, the amount large on the right; at large text the amount drops
/// under the label.
class LedgerTotal extends StatelessWidget {
  const LedgerTotal(
    this.label,
    this.amount, {
    this.caption,
    this.figure,
    super.key,
  });

  final String label;
  final String amount;
  final String? caption;

  /// Defaults to [DjlType.figL].
  final TextStyle? figure;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(trCopy(context, label), style: t.geist(16, 680, height: 1.3)),
        // "2 nights · 1 guest": its units never split (PM decision 93).
        if (caption case final caption?)
          KeptText(
            trCopy(context, caption),
            semanticsLabel: trCopy(context, caption),
            style: t.caption,
          ),
      ],
    );
    final total = Amount(amount, figure: figure ?? t.figL);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          const DoubleRule(),
          const SizedBox(height: 14),
          if (djlStacks(context))
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [head, const SizedBox(height: 6), total],
            )
          else
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 12,
              runSpacing: 6,
              children: [head, total],
            ),
        ],
      ),
    );
  }
}
