/// Actions: every button is a pill (DESIGN.md), Ink on white is the primary
/// (Black Action Rule) and Lemon is the primary on Ink.
library;

import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/travel_icons.dart';
import 'documents.dart' show KeptText;
import 'glyph.dart';
import 'pressable.dart';
import 'tokens.dart';
import 'type.dart';

/// Use the Home ticket's rectangular accent only for search submissions.
class HomeSearchTheme extends InheritedWidget {
  const HomeSearchTheme({required super.child, super.key});
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeSearchTheme>() != null;
  @override
  bool updateShouldNotify(HomeSearchTheme oldWidget) => false;
}

/// The three pill tones. [lemon] only ever sits on Ink (the price stub, the
/// refund tracker).
enum PillTone { ink, outline, lemon }

/// A pill-shaped action built on the stock Material buttons, so existing
/// finders (`find.widgetWithText(FilledButton, …)`) keep matching: [PillTone.ink]
/// and [PillTone.lemon] are a [FilledButton], [PillTone.outline] an
/// [OutlinedButton].
///
/// States: rest, pressed (0.96), busy (a progress ring takes the place of
/// the pill's glyph, the label and the colours stay, taps are refused; the
/// ring is still under reduced motion, [BusyRing]),
/// disabled (a null [onPressed]). Labels wrap rather than truncate at large
/// text.
///
/// Busy never changes the pill's width, in any tone or layout: the ring
/// takes the leading glyph's slot (or the trailing glyph's when there is no
/// leading one), and a pill without a glyph keeps the ring's slot in its
/// margins, half each side at rest, all of it before the label while busy.
/// The ring always sits right beside its label, also when the label wraps
/// at large text. Glyphs and the ring grow with the text size, capped at
/// 1.5x (PM decision 66).
///
/// A pill whose label changes in place ("Search cars" to "Searching cars")
/// passes the other labels as [reserveLabels]: its label keeps the height
/// of the tallest of them at the width it has, so a longer label that
/// wraps at large text never makes the pill one line taller mid-action.
///
/// A pill without a glyph given [progressBelow] keeps its label where it
/// rests, centred, also while busy: busy draws that progress indicator
/// centred under the label, inside the pill's bottom margin, and no ring
/// beside it (the price stub's pill, PM decision 125 (8)). The ring's slot
/// stays split between its margins, unless [dropRingSlot] (the checkout
/// dock on iOS and Android alike, its Pay sized to its labels alone, PM
/// decision 129 (13)).
class DjlPill extends StatefulWidget {
  const DjlPill(
    this.label, {
    this.onPressed,
    this.tone = PillTone.ink,
    this.icon,
    this.trailingIcon,
    this.large = false,
    this.expand = false,
    this.busy = false,
    this.focusNode,
    this.buttonKey,
    this.reserveLabels = const [],
    this.semanticsLabel,
    this.progressBelow,
    this.dropRingSlot = false,
    super.key,
  });

  final String label;

  /// Builds the busy indicator, in the label's colour, drawn centred under
  /// a centred label in place of the ring beside it; only for a pill
  /// without a glyph.
  final Widget Function(Color color)? progressBelow;

  /// With [progressBelow], the margins keep no ring slot: the pill is its
  /// label and 10 pt each side.
  final bool dropRingSlot;

  /// What a screen reader says for the pill in place of [label], when the
  /// label alone does not say what the action applies: a picker's "Done"
  /// carries the selection it applies (PM decision 113). The visible label
  /// stays [label].
  final String? semanticsLabel;

  /// The labels this pill may take in place; the label keeps the height of
  /// the tallest of them (and of [label]).
  final Iterable<String> reserveLabels;
  final VoidCallback? onPressed;
  final PillTone tone;
  final TravelIconData? icon;
  final TravelIconData? trailingIcon;

  /// 52 pt instead of 48: the primary on a ticket, a stub or a sheet.
  final bool large;

  /// Fills the available width.
  final bool expand;
  final bool busy;
  final FocusNode? focusNode;

  /// A key for the inner Material button, so a test can find the button
  /// itself by key (`tester.widget<FilledButton>(find.byKey(…))`).
  final Key? buttonKey;

  @override
  State<DjlPill> createState() => _DjlPillState();
}

class _DjlPillState extends State<DjlPill> {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  // The outline pill's pressed wash: Ink at 6%, so it reads on Paper and
  // on the desk.
  static final _wash = DjlColor.ink.withValues(alpha: .06);

  (Color, Color, Color, Color) _colors() => switch (widget.tone) {
    // Disabled Ink steps down to a Hairline capsule: visible on Paper and on
    // the desk, Secondary text on Hairline (5.27:1, measured in
    // test/brand_theme_test.dart).
    PillTone.ink => (
      DjlColor.ink,
      DjlColor.paper,
      DjlColor.hairline,
      DjlColor.secondary,
    ),
    PillTone.lemon => (
      DjlColor.lemon,
      DjlColor.onLemon,
      DjlColor.inkRaised,
      DjlColor.onInkQuiet,
    ),
    PillTone.outline => (
      DjlColor.paper,
      DjlColor.ink,
      DjlColor.paper,
      DjlColor.secondary,
    ),
  };

  Color _pressed(Color background) => switch (widget.tone) {
    PillTone.ink => DjlColor.inkHover,
    PillTone.outline => Color.alphaBlend(_wash, background),
    PillTone.lemon => Color.alphaBlend(
      DjlColor.ink.withValues(alpha: .08),
      background,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final busy = widget.busy;
    final enabled = widget.onPressed != null && !busy;
    final homeSearch =
        widget.icon == TravelIcons.search && HomeSearchTheme.of(context);
    final (bg, fg, offBg, offFg) = homeSearch
        ? (
            TravelPalette.travelYellow,
            DjlColor.ink,
            DjlColor.hairline,
            DjlColor.secondary,
          )
        : _colors();
    // Busy keeps the live colours: the action is running, not unavailable.
    final restBg = busy ? bg : offBg;
    final restFg = busy ? fg : offFg;
    final height = homeSearch
        ? 44.0
        : widget.large
        ? 52.0
        : 48.0;
    final lead = widget.icon;
    final trail = widget.trailingIcon;
    // A pill without a glyph trades the ring's slot between its margins,
    // unless its progress shows under the label.
    final glyphless = lead == null && trail == null;
    // A pill whose progress shows under its label keeps the label still:
    // the ring's slot stays split between the margins (or is dropped).
    final below = glyphless ? widget.progressBelow : null;
    // The progress keeps clear space under the label at every text size
    // (PM decision 132 (16)): its 3 pt gap grows with the label, and the
    // margins keep room for the gap, the line and the gap again under it.
    final buttonSize = t.button.fontSize ?? 15.5;
    final belowGap =
        3 * MediaQuery.textScalerOf(context).scale(buttonSize) / buttonSize;
    final margin = below == null
        ? 10.0
        : math.max(10.0, belowGap * 2 + TravelIcons.glyphSize(context, 3));
    final bare = glyphless && below == null;
    final halfSlot = glyphless && !(below != null && widget.dropRingSlot);
    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(
        Size(widget.expand ? double.infinity : height, height),
      ),
      // Optical balance: the glyph side sits 2 pt tighter. A bare pill's
      // margins hold half the ring slot each, so its label sits 22 pt in.
      padding: WidgetStatePropertyAll(
        EdgeInsetsDirectional.only(
          start: lead != null
              ? 18
              : glyphless
              ? 10
              : 22,
          end: trail != null
              ? 18
              : glyphless
              ? 10
              : 22,
          top: margin,
          bottom: margin,
        ),
      ),
      shape: WidgetStatePropertyAll(
        homeSearch
            ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))
            : const StadiumBorder(),
      ),
      textStyle: WidgetStatePropertyAll(t.button),
      elevation: const WidgetStatePropertyAll(0),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return restBg;
        if (states.contains(WidgetState.pressed) ||
            states.contains(WidgetState.hovered)) {
          return homeSearch ? Color.alphaBlend(_wash, bg) : _pressed(bg);
        }
        return bg;
      }),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) ? restFg : fg,
      ),
      side: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused)) {
          return BorderSide(
            color: widget.tone == PillTone.ink
                ? DjlColor.lemon
                : DjlColor.focus,
            width: 2,
          );
        }
        if (widget.tone != PillTone.outline) return null;
        return BorderSide(
          color: djlHighContrast(context)
              ? DjlColor.control
              : DjlColor.hairline,
        );
      }),
    );
    final color = enabled || busy ? fg : offFg;
    final label = _ReservedHeight(
      labels: widget.reserveLabels,
      style: t.button,
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      // "Done · 2 nights", "Pay USD 486.00": its units together and a
      // dot never starting a line at any text size (PM decisions 93, 112
      // and 124).
      child: KeptText(
        trCopy(context, widget.label),
        style: const TextStyle(),
        semanticsLabel: trCopy(context, widget.semanticsLabel),
        textAlign: TextAlign.center,
        // The text box hugs its longest line, so a wrapped label keeps
        // the ring beside it rather than at the pill's edge.
        textWidthBasis: TextWidthBasis.longestLine,
        plainWhenSafe: true,
      ),
    );
    final glyph = TravelIcons.glyphSize(context, 18);
    final ringSize = TravelIcons.glyphSize(context, 16);
    const gap = 8.0;
    final ringSlot = ringSize + gap;
    final ring = SizedBox.square(
      dimension: ringSize,
      child: BusyRing(color: color, strokeWidth: 1.8 * ringSize / 16),
    );
    // The ring in a glyph's slot: the same width, so nothing moves.
    Widget slot(TravelIconData? icon) => SizedBox.square(
      dimension: glyph,
      child: Center(
        child: icon == null
            ? ring
            : TravelIcon(icon, size: glyph, color: color, strokeWidth: 1.8),
      ),
    );
    final child = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (lead != null) ...[
          slot(busy ? null : lead),
          const SizedBox(width: gap),
        ] else if (bare && busy)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: gap),
            child: ring,
          )
        else if (halfSlot)
          SizedBox(width: ringSlot / 2),
        Flexible(
          child: _progressUnder(
            label,
            busy ? below : null,
            color,
            gap: belowGap,
          ),
        ),
        if (trail != null) ...[
          const SizedBox(width: gap),
          slot(busy && lead == null ? null : trail),
        ] else if (halfSlot)
          SizedBox(width: bare && busy ? 0 : ringSlot / 2),
      ],
    );
    final onPressed = enabled ? widget.onPressed : null;
    final Widget button = switch (widget.tone) {
      PillTone.ink || PillTone.lemon => FilledButton(
        key: widget.buttonKey,
        onPressed: onPressed,
        style: style,
        statesController: _states,
        focusNode: widget.focusNode,
        child: child,
      ),
      PillTone.outline => OutlinedButton(
        key: widget.buttonKey,
        onPressed: onPressed,
        style: style,
        statesController: _states,
        focusNode: widget.focusNode,
        child: child,
      ),
    };
    final shadowed = !homeSearch && widget.tone == PillTone.ink && enabled
        ? DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(DjlRadius.pill),
              boxShadow: DjlShadow.pill,
            ),
            child: button,
          )
        : button;
    return PressScale(controller: _states, child: shadowed);
  }
}

/// [label] with the indicator [below] builds (in [color]) centred under it,
/// [gap] down (3 pt at 100% text), outside its box: the label keeps its
/// place.
Widget _progressUnder(
  Widget label,
  Widget Function(Color color)? below,
  Color color, {
  double gap = 3,
}) => below == null
    ? label
    : Stack(
        clipBehavior: Clip.none,
        children: [
          label,
          Positioned(
            left: 0,
            right: 0,
            top: null,
            bottom: 0,
            child: FractionalTranslation(
              translation: const Offset(0, 1),
              child: Padding(
                padding: EdgeInsets.only(top: gap),
                child: Center(child: below(color)),
              ),
            ),
          ),
        ],
      );

/// Gives a pill's label at least the height the tallest of [labels] takes
/// in [style] at the width the label has, centring the label in it. It
/// measures text, not widgets, so only the label shown is in the tree.
class _ReservedHeight extends SingleChildRenderObjectWidget {
  const _ReservedHeight({
    required this.labels,
    required this.style,
    required this.textScaler,
    required this.textDirection,
    required super.child,
  });

  final Iterable<String> labels;
  final TextStyle style;
  final TextScaler textScaler;
  final TextDirection textDirection;

  @override
  _RenderReservedHeight createRenderObject(BuildContext context) =>
      _RenderReservedHeight(
        labels: labels.toList(),
        style: style,
        textScaler: textScaler,
        textDirection: textDirection,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderReservedHeight renderObject,
  ) => renderObject
    ..labels = labels.toList()
    ..style = style
    ..textScaler = textScaler
    ..textDirection = textDirection;
}

class _RenderReservedHeight extends RenderShiftedBox {
  _RenderReservedHeight({
    required List<String> labels,
    required TextStyle style,
    required TextScaler textScaler,
    required TextDirection textDirection,
  }) : _labels = labels,
       _style = style,
       _textScaler = textScaler,
       _textDirection = textDirection,
       super(null);

  List<String> _labels;
  set labels(List<String> value) {
    if (_listEquals(value, _labels)) return;
    _labels = value;
    markNeedsLayout();
  }

  TextStyle _style;
  set style(TextStyle value) {
    if (value == _style) return;
    _style = value;
    markNeedsLayout();
  }

  TextScaler _textScaler;
  set textScaler(TextScaler value) {
    if (value == _textScaler) return;
    _textScaler = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// The height the tallest reserved label takes at [width].
  double _reserved(double width) {
    var tallest = 0.0;
    for (final label in _labels) {
      // As the pill's [KeptText] draws it.
      final kept = KeptText.fit(
        label,
        _style,
        width,
        scaler: _textScaler,
        textDirection: _textDirection,
        plainWhenSafe: true,
      );
      final painter = TextPainter(
        text: TextSpan(text: kept.text, style: _style),
        textAlign: TextAlign.center,
        textDirection: _textDirection,
        textScaler: kept.scaler,
      )..layout(maxWidth: width.isFinite ? width : double.infinity);
      tallest = math.max(tallest, painter.height);
      painter.dispose();
    }
    return tallest;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      math.max(child?.getMinIntrinsicHeight(width) ?? 0, _reserved(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      math.max(child?.getMaxIntrinsicHeight(width) ?? 0, _reserved(width));

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final size = child?.getDryLayout(constraints) ?? Size.zero;
    return constraints.constrain(
      Size(size.width, math.max(size.height, _reserved(constraints.maxWidth))),
    );
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints.loosen(), parentUsesSize: true);
    final height = math.max(child.size.height, _reserved(constraints.maxWidth));
    size = constraints.constrain(Size(child.size.width, height));
    (child.parentData! as BoxParentData).offset = Offset(
      0,
      (size.height - child.size.height) / 2,
    );
  }
}

/// The progress ring inside a busy pill or row. It turns while the screen
/// is shown, and stops when its route is covered or offstage (its ticker
/// follows [TickerMode]); under reduced motion it is a still three-quarter
/// ring that never animates, so the page settles.
class BusyRing extends StatelessWidget {
  const BusyRing({required this.color, this.strokeWidth = 1.8, super.key});

  final Color color;
  final double strokeWidth;

  /// The share of the circle the still ring draws under reduced motion.
  static const stillValue = .75;

  @override
  Widget build(BuildContext context) => CircularProgressIndicator(
    value: DjlMotion.reduced(context) ? stillValue : null,
    strokeWidth: strokeWidth,
    color: color,
  );
}

/// A text action: 600 weight with a hairline underline and a 44 pt target,
/// built on [TextButton].
class TextAction extends StatefulWidget {
  const TextAction(
    this.label, {
    this.onPressed,
    this.icon,
    this.color = DjlColor.ink,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final TravelIconData? icon;
  final Color color;

  @override
  State<TextAction> createState() => _TextActionState();
}

class _TextActionState extends State<TextAction> {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final enabled = widget.onPressed != null;
    final color = enabled ? widget.color : t.secondary;
    final style = t.geist(15, 600, height: 1.25);
    return PressScale(
      controller: _states,
      child: TextButton(
        onPressed: widget.onPressed,
        statesController: _states,
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(
            Size(DjlSpace.targetIos, DjlSpace.targetIos),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          foregroundColor: WidgetStatePropertyAll(color),
          textStyle: WidgetStatePropertyAll(
            style.copyWith(
              decoration: TextDecoration.underline,
              decorationColor: color.withValues(alpha: .32),
              decorationThickness: 1.4,
            ),
          ),
        ),
        // The glyph grows with the text (capped at 1.5x) and centres on the
        // label's first line when the label wraps.
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.icon != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: LineGlyph(
                  widget.icon!,
                  size: 16,
                  line: style,
                  color: color,
                  strokeWidth: 1.8,
                ),
              ),
            Flexible(child: Text(trCopy(context, widget.label))),
          ],
        ),
      ),
    );
  }
}

/// The iOS 26 glass circle over photographs and floating chrome: back and
/// refresh. 44 pt, at least 90% opaque so it reads without its blur; opaque
/// Paper with a Control Border ring under Increase Contrast. On Android a
/// top app bar [IconButton] takes its place (mobile.md 3.1). It is fixed
/// chrome: its glyph keeps its size at every text size.
class FrostedCircle extends StatelessWidget {
  const FrostedCircle({
    required this.icon,
    required this.label,
    this.onPressed,
    this.size = DjlSpace.targetIos,
    super.key,
  });

  final TravelIconData icon;

  /// What the button does ("Back", "Refresh trips"); it has no visible text.
  final String label;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final contrast = djlHighContrast(context);
    final enabled = onPressed != null;
    return Pressable(
      onTap: onPressed,
      semanticLabel: trCopy(context, label),
      minSize: size,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: DjlShadow.float,
          border: contrast ? Border.all(color: DjlColor.control) : null,
        ),
        child: ClipOval(
          child: BackdropFilter(
            enabled: !contrast,
            filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: ColoredBox(
              color: contrast ? DjlColor.paper : DjlColor.frost,
              child: Center(
                child: TravelIcon(
                  icon,
                  size: 20,
                  color: enabled ? DjlColor.ink : DjlColor.secondary,
                  strokeWidth: 2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
