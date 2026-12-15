/// Filter chips.
library;

import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../core/travel_icons.dart';
import 'tokens.dart';
import 'type.dart';

/// A filter chip built on [FilterChip] (so `find.widgetWithText(FilterChip,
/// …)` keeps matching): off on Paper with a hairline ring, on in Lemon with a
/// check that scales in from 0.25 and fades. 40 pt tall inside the
/// platform's target. The check's slot is reserved at rest (half each side
/// of the label), so turning a chip on never changes its width. In a
/// [ChipRow] its label keeps one line at every text size (PM decisions 108
/// and 124): a label too long for the row's visible width is set just
/// small enough to fit it, never wrapped, cut or pushed past the edge.
///
/// While [held] (a re-search runs) the chip stays enabled and focusable but
/// ignores toggles, so it never moves and never loses focus (decision 46).
class DjlChip extends StatelessWidget {
  const DjlChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.held = false,
    this.focusNode,
    super.key,
  });

  final String label;
  final bool selected;

  /// Null disables the chip.
  final ValueChanged<bool>? onSelected;
  final bool held;
  final FocusNode? focusNode;

  /// The check's size at 100% text and its gap to the label: the slot every
  /// chip reserves.
  static const checkSize = 16.0;
  static const checkGap = 6.0;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final duration = DjlMotion.of(context, DjlMotion.state);
    final onSelected = this.onSelected;
    final slot = TravelIcons.glyphSize(context, checkSize) + checkGap;
    final fit = _labelFit(context, slot);
    // The focus ring shows only while the platform shows focus highlights
    // (a keyboard, switch access): focus that a touch on Retry gives back
    // to the chip leaves no ring (PM decision 132 (17)).
    final themed = ChipTheme.of(context).side;
    // A selected chip keeps its Lemon fill in focus: the ring is drawn
    // around it, never instead of it (PM decision 134 (1), FAB-3). The
    // chip's ink focus highlight is never used: one built while the chip
    // was off keeps its opaque alpha when the chip turns on under focus
    // (Enter, Space, a keyboard Retry) and its colour turns clear, which
    // paints a solid Ink pill (RB-01, decision 136 (6)). An off chip's
    // focus fill (the theme's focus colour, Desk) is its background
    // instead, only while focus highlights show; the ring is the themed
    // 2 pt focus side, stroked inside the pill's outline.
    final theme = Theme.of(context);
    final fill = ChipTheme.of(context).color;
    return _HighlightMode(
      builder: (context, highlights) => Theme(
        data: theme.copyWith(focusColor: Colors.transparent),
        child: FilterChip(
          selected: selected,
          showCheckmark: false,
          focusNode: focusNode,
          color: WidgetStateProperty.resolveWith(
            (states) =>
                highlights &&
                    states.contains(WidgetState.focused) &&
                    !states.contains(WidgetState.selected) &&
                    !states.contains(WidgetState.disabled)
                ? theme.focusColor
                : fill?.resolve(states),
          ),
          side: highlights || themed == null
              ? null
              : WidgetStateBorderSide.resolveWith(
                  (states) => WidgetStateProperty.resolveAs<BorderSide?>(
                    themed,
                    {...states}..remove(WidgetState.focused),
                  ),
                ),
          materialTapTargetSize: MaterialTapTargetSize.padded,
          padding: _padding,
          labelPadding: _labelPadding,
          labelStyle: t.label.copyWith(
            color: onSelected == null ? t.secondary : DjlColor.ink,
          ),
          onSelected: onSelected == null
              ? null
              : (value) {
                  if (held) return;
                  TravelFeedback.selectionClick();
                  onSelected(value);
                },
          // The check's slot is always reserved, half on each side of the label
          // at rest and all before it when on, so a chip keeps its width when it
          // turns on: chips can share a row and none of them moves (decision
          // 46). A long label is set smaller rather than wrapped or cut.
          label: _MeasuredLikeLaidOut(
            // The chip's own horizontal padding and label padding.
            inset: _padding.horizontal + _labelPadding.horizontal,
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                AnimatedPadding(
                  duration: duration,
                  curve: DjlMotion.ease,
                  padding: EdgeInsetsDirectional.only(
                    start: selected ? slot : slot / 2,
                    end: selected ? 0 : slot / 2,
                  ),
                  // The chip sets its label on one line and fades it; a DjlChip
                  // label keeps one line in a row, fitted to the row's width
                  // ([_labelScaler]), so no word of it is ever cut. Outside a
                  // row it wraps, on as many lines as it needs (a Text's own
                  // null maxLines would inherit the chip's one line, hence the
                  // fresh default).
                  child: Builder(
                    builder: (context) => DefaultTextStyle(
                      style: DefaultTextStyle.of(context).style,
                      child: fit == null
                          ? Text(trCopy(context, label))
                          // One line as tall as the reader's, so a fitted
                          // label keeps the row's one height (decision 108).
                          : SizedBox(
                              height: fit.height,
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                widthFactor: 1,
                                child: Text(
                                  trCopy(context, label),
                                  maxLines: 1,
                                  softWrap: false,
                                  textScaler:
                                      identical(
                                        fit.scaler,
                                        MediaQuery.textScalerOf(context),
                                      )
                                      ? null
                                      : fit.scaler,
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
                if (selected)
                  PositionedDirectional(
                    start: 0,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: .25, end: 1),
                      duration: duration,
                      curve: DjlMotion.ease,
                      builder: (context, value, child) => Opacity(
                        opacity: ((value - .25) / .75).clamp(0, 1),
                        child: Transform.scale(scale: value, child: child),
                      ),
                      child: const TravelIcon(
                        TravelIcons.check,
                        size: checkSize,
                        color: DjlColor.onLemon,
                        strokeWidth: 2.2,
                        scaleWithText: true,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _padding = EdgeInsets.symmetric(horizontal: 6, vertical: 9);
  static const _labelPadding = EdgeInsets.symmetric(horizontal: 6);

  /// The text scaler of the label in a [ChipRow] (null outside one), with
  /// the height of one line at the reader's size: the reader's own scaler
  /// while the label fits one line in the widest chip the row allows,
  /// otherwise one scaled down just far enough for it to (PM decision 124:
  /// chips keep one line in their sideways row).
  ({TextScaler scaler, double height})? _labelFit(
    BuildContext context,
    double slot,
  ) {
    final widest = context
        .dependOnInheritedWidgetOfExactType<_ChipRowScope>()
        ?.widest;
    if (widest == null) return null;
    final reader = MediaQuery.textScalerOf(context);
    // The chip's padding, label padding, the check's reserved slot and its
    // 1 pt border each side.
    final room =
        widest - _padding.horizontal - _labelPadding.horizontal - slot - 2;
    final style = DjlType.of(context).label;
    Size measure(TextScaler scaler) {
      final painter = TextPainter(
        text: TextSpan(text: trCopy(context, label), style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final size = painter.size;
      painter.dispose();
      return size;
    }

    double width(TextScaler scaler) => measure(scaler).width;
    final line = measure(reader);
    final measured = line.width;
    if (measured <= room || room <= 0) {
      return (scaler: reader, height: line.height);
    }
    final base = style.fontSize!;
    var size = reader.scale(base) * room / measured;
    var fitted = TextScaler.linear(size / base);
    for (var i = 0; i < 12 && width(fitted) > room; i++) {
      size *= .98;
      fitted = TextScaler.linear(size / base);
    }
    return (scaler: fitted, height: line.height);
  }
}

/// Gives keyboard focus back to a chip ([node]) and brings the chip fully
/// into view, as Tab traversal would. A Retry that returns focus to a
/// results filter chip calls this: a bare `requestFocus()` does not scroll,
/// so after Tab had carried the chip row past the chip on the way to Retry,
/// the focused chip stayed off screen (FAB-R13-1, decision 133).
///
/// Each scrollable around the chip (its row sideways, then the page) moves
/// only as far as it must to show the whole chip, so nothing else on the
/// page jumps; under reduced motion it moves at once.
void focusChipInView(FocusNode node) {
  node.requestFocus();
  SchedulerBinding.instance.addPostFrameCallback((_) {
    final context = node.context;
    if (context == null || !context.mounted) return;
    final chip = context.findRenderObject();
    if (chip == null || !chip.attached) return;
    final duration = DjlMotion.of(context, DjlMotion.state);
    var scrollable = Scrollable.maybeOf(context);
    while (scrollable != null) {
      final position = scrollable.position;
      for (final policy in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ]) {
        position.ensureVisible(
          chip,
          alignmentPolicy: policy,
          duration: duration,
          curve: DjlMotion.ease,
        );
      }
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
  });
}

/// The widest a chip may be in its [ChipRow].
class _ChipRowScope extends InheritedWidget {
  const _ChipRowScope({required this.widest, required super.child});

  final double widest;

  @override
  bool updateShouldNotify(_ChipRowScope oldWidget) =>
      widest != oldWidget.widest;
}

/// A chip measures its label's height at the chip's full width before it
/// lays the label out [inset] narrower, so a label that wraps only at the
/// narrower width would be clipped to one line. This reports the label's
/// measured (dry) size at the width it is really laid out at.
class _MeasuredLikeLaidOut extends SingleChildRenderObjectWidget {
  const _MeasuredLikeLaidOut({required this.inset, super.child});

  final double inset;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasuredLikeLaidOut(inset);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMeasuredLikeLaidOut renderObject,
  ) => renderObject.inset = inset;
}

class _RenderMeasuredLikeLaidOut extends RenderProxyBox {
  _RenderMeasuredLikeLaidOut(this._inset);

  double _inset;
  set inset(double value) {
    if (value == _inset) return;
    _inset = value;
    markNeedsLayout();
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final narrower = constraints.hasBoundedWidth
        ? constraints.copyWith(
            maxWidth: math.max(
              constraints.minWidth,
              constraints.maxWidth - _inset,
            ),
          )
        : constraints;
    return child?.getDryLayout(narrower) ?? narrower.smallest;
  }
}

/// A results page's chip row (PM decision 108, mobile.md 6.6, 6.8, 6.9):
/// one line of chips that scrolls sideways, in the order the page gives
/// them (toggles first, then the sort, Filters last).
///
/// Placed in a `FullBleed` on a list inset child by child, it runs to the
/// screen's edges with its first chip on the 20 pt gutter ([inset]), and it
/// fades out over its trailing 24 pt while a chip lies beyond that edge.
/// Its height is its tallest chip's and does not depend on which chips are
/// on (a chip keeps its width when it turns on), so the progress, notice
/// and count slots under it never move (decisions 25 and 46). No chip grows
/// wider than the row's visible width less both insets: at large text a
/// long label keeps its one line, set smaller, rather than wrapping, being
/// cut or being pushed past the edge (PM decision 124).
///
/// The chips keep their own semantics, focus and held state; keyboard focus
/// moving to a chip beyond the edge scrolls it into view.
class ChipRow extends StatefulWidget {
  const ChipRow({
    required this.chips,
    this.inset = DjlSpace.gutter,
    this.gap = DjlSpace.xs,
    super.key,
  });

  final List<Widget> chips;

  /// The space before the first chip and after the last.
  final double inset;

  /// The space between two chips.
  final double gap;

  /// The trailing fade's length.
  static const fade = 24.0;

  @override
  State<ChipRow> createState() => ChipRowState();
}

/// [ChipRow]'s state: whether its trailing edge fades.
class ChipRowState extends State<ChipRow> {
  /// Whether a chip lies beyond the trailing edge, so the edge fades.
  bool _more = false;

  /// Whether the trailing edge fades now.
  @visibleForTesting
  bool get fading => _more;

  bool _metrics(ScrollMetrics metrics) {
    final more = metrics.extentAfter > .5;
    if (more == _more) return false;
    void apply() {
      if (mounted && more != _more) setState(() => _more = more);
    }

    // A notification sent while a frame is being laid out waits for the
    // frame's end.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final widest = math.max(0.0, constraints.maxWidth - widget.inset * 2);
      final row = _ChipRowScope(
        widest: widest,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: widget.inset),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (final (index, chip) in widget.chips.indexed) ...[
                if (index > 0) SizedBox(width: widget.gap),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: widest),
                  child: chip,
                ),
              ],
            ],
          ),
        ),
      );
      final rtl = Directionality.of(context) == TextDirection.rtl;
      // The mask is always there (only its gradient changes), so the row's
      // scroll position and its chips' focus survive the fade coming and
      // going.
      return NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) => _metrics(notification.metrics),
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) => _metrics(notification.metrics),
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) {
              final stop = !_more || bounds.width <= 0
                  ? 1.0
                  : (1 - ChipRow.fade / bounds.width).clamp(0.0, 1.0);
              return LinearGradient(
                begin: rtl ? Alignment.centerRight : Alignment.centerLeft,
                end: rtl ? Alignment.centerLeft : Alignment.centerRight,
                colors: [
                  DjlColor.ink,
                  DjlColor.ink,
                  _more ? Colors.transparent : DjlColor.ink,
                ],
                stops: [0, stop, 1],
              ).createShader(bounds);
            },
            child: row,
          ),
        ),
      );
    },
  );
}

/// Builds with whether focus highlights show ([FocusManager.highlightMode]
/// is traditional: the last input was a key or a mouse), and again when
/// that changes.
class _HighlightMode extends StatefulWidget {
  const _HighlightMode({required this.builder});

  final Widget Function(BuildContext context, bool highlights) builder;

  @override
  State<_HighlightMode> createState() => _HighlightModeState();
}

class _HighlightModeState extends State<_HighlightMode> {
  bool get _highlights =>
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  late bool _shown = _highlights;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_changed);
  }

  void _changed(FocusHighlightMode mode) {
    if (_shown != _highlights) setState(() => _shown = _highlights);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _shown);
}
