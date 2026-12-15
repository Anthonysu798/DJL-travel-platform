/// Layout helpers shared by the components: a row that stacks when its
/// first child would be squeezed.
library;

import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'documents.dart' show WordFit;
import 'tokens.dart';
import 'type.dart';

/// Two children side by side, or stacked when the first would be squeezed.
///
/// [trailing] keeps its natural width (its maximum intrinsic width: a pill,
/// a Retry button) at the row's end, and [lead] takes the rest, as long as
/// no text in [lead] has to break inside a word there and [lead] keeps at
/// least [minLeadWidth] (or [minLeadFraction] of the row). Otherwise
/// [trailing] moves under [lead], at full width when [stretchStacked]. With
/// [stacked] it always stacks (from 130% text, for example).
///
/// [lead] is laid out for real (it may hold a [LayoutBuilder]) and then
/// each paragraph in it is checked against its longest word, so a search
/// ticket's party or a notice's sentence never breaks inside a word beside
/// its action. [trailing] must report its intrinsic width (no
/// [LayoutBuilder] inside). A [Flexible] around either child is accepted
/// and ignored.
///
/// An optional [footer] spans the full width under the row in both layouts
/// (a Retry-After wait under a ticket's action); while it shows anything it
/// keeps [footerGap] from the row. Reading order follows the drawing:
/// [lead], [trailing], then [footer].
class FitRow extends MultiChildRenderObjectWidget {
  FitRow({
    required Widget lead,
    required Widget trailing,
    Widget? footer,
    this.footerGap = 0,
    this.gap = 12,
    this.runGap = 12,
    this.stacked = false,
    this.stretchStacked = true,
    this.minLeadWidth = 0,
    this.minLeadFraction = 0,
    this.centered = true,
    super.key,
  }) : super(children: [lead, trailing, ?footer]);

  /// The space between the row and a [footer] that shows something.
  final double footerGap;

  /// The space between the two side by side.
  final double gap;

  /// The space between the two when stacked.
  final double runGap;

  /// Always stack.
  final bool stacked;

  /// Stacked, [trailing] takes the full width (an action pill); otherwise
  /// it keeps its natural width at the start.
  final bool stretchStacked;

  /// The narrowest [lead] may be beside [trailing], in points.
  final double minLeadWidth;

  /// The narrowest [lead] may be beside [trailing], as a fraction of the
  /// row's width.
  final double minLeadFraction;

  /// Side by side, the shorter child centres on the taller one; otherwise
  /// both align to the top.
  final bool centered;

  @override
  RenderFitRow createRenderObject(BuildContext context) => RenderFitRow(
    footerGap: footerGap,
    gap: gap,
    runGap: runGap,
    stacked: stacked,
    stretchStacked: stretchStacked,
    minLeadWidth: minLeadWidth,
    minLeadFraction: minLeadFraction,
    centered: centered,
    textDirection: Directionality.of(context),
  );

  @override
  void updateRenderObject(BuildContext context, RenderFitRow renderObject) {
    renderObject
      ..footerGap = footerGap
      ..gap = gap
      ..runGap = runGap
      ..stacked = stacked
      ..stretchStacked = stretchStacked
      ..minLeadWidth = minLeadWidth
      ..minLeadFraction = minLeadFraction
      ..centered = centered
      ..textDirection = Directionality.of(context);
  }
}

/// [FitRow]'s parent data: flex data, so a [Flexible] wrapped around a
/// child (as a [Row] would take it) applies harmlessly.
class _FitRowParentData extends FlexParentData {}

/// The render object of [FitRow].
class RenderFitRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FitRowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FitRowParentData> {
  RenderFitRow({
    required double footerGap,
    required double gap,
    required double runGap,
    required bool stacked,
    required bool stretchStacked,
    required double minLeadWidth,
    required double minLeadFraction,
    required bool centered,
    required TextDirection textDirection,
  }) : _footerGap = footerGap,
       _gap = gap,
       _runGap = runGap,
       _stacked = stacked,
       _stretchStacked = stretchStacked,
       _minLeadWidth = minLeadWidth,
       _minLeadFraction = minLeadFraction,
       _centered = centered,
       _textDirection = textDirection;

  double _footerGap;
  set footerGap(double value) {
    if (value == _footerGap) return;
    _footerGap = value;
    markNeedsLayout();
  }

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  double _runGap;
  set runGap(double value) {
    if (value == _runGap) return;
    _runGap = value;
    markNeedsLayout();
  }

  bool _stacked;
  set stacked(bool value) {
    if (value == _stacked) return;
    _stacked = value;
    markNeedsLayout();
  }

  bool _stretchStacked;
  set stretchStacked(bool value) {
    if (value == _stretchStacked) return;
    _stretchStacked = value;
    markNeedsLayout();
  }

  double _minLeadWidth;
  set minLeadWidth(double value) {
    if (value == _minLeadWidth) return;
    _minLeadWidth = value;
    markNeedsLayout();
  }

  double _minLeadFraction;
  set minLeadFraction(double value) {
    if (value == _minLeadFraction) return;
    _minLeadFraction = value;
    markNeedsLayout();
  }

  bool _centered;
  set centered(bool value) {
    if (value == _centered) return;
    _centered = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  /// Whether the last layout stacked the two (for tests).
  bool get isStacked => _isStacked;
  bool _isStacked = false;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FitRowParentData) {
      child.parentData = _FitRowParentData();
    }
  }

  RenderBox get _lead => firstChild!;
  RenderBox get _trailing => childAfter(firstChild!)!;
  RenderBox? get _footer => childCount > 2 ? lastChild : null;

  _FitRowParentData _data(RenderBox child) =>
      child.parentData! as _FitRowParentData;

  @override
  double computeMinIntrinsicWidth(double height) => math.max(
    math.max(
      _lead.getMinIntrinsicWidth(height),
      _trailing.getMinIntrinsicWidth(height),
    ),
    _footer?.getMinIntrinsicWidth(height) ?? 0,
  );

  @override
  double computeMaxIntrinsicWidth(double height) => math.max(
    _lead.getMaxIntrinsicWidth(height) +
        _gap +
        _trailing.getMaxIntrinsicWidth(height),
    _footer?.getMaxIntrinsicWidth(height) ?? 0,
  );

  double _footerHeight(double width, double Function(RenderBox) of) {
    final footer = _footer;
    if (footer == null) return 0;
    final height = of(footer);
    return height > 0 ? height + _footerGap : 0;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      _lead.getMinIntrinsicHeight(width) +
      _runGap +
      _trailing.getMinIntrinsicHeight(width) +
      _footerHeight(width, (child) => child.getMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _lead.getMaxIntrinsicHeight(width) +
      _runGap +
      _trailing.getMaxIntrinsicHeight(width) +
      _footerHeight(width, (child) => child.getMaxIntrinsicHeight(width));

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    // A dry layout cannot try the side-by-side layout; it reports the
    // stacked one, the taller of the two.
    final width = constraints.maxWidth;
    if (!width.isFinite) {
      final lead = _lead.getDryLayout(
        BoxConstraints(maxHeight: constraints.maxHeight),
      );
      final trailing = _trailing.getDryLayout(
        BoxConstraints(maxHeight: constraints.maxHeight),
      );
      return constraints.constrain(
        Size(
          lead.width + _gap + trailing.width,
          math.max(lead.height, trailing.height),
        ),
      );
    }
    final lead = _lead.getDryLayout(BoxConstraints.tightFor(width: width));
    final trailing = _trailing.getDryLayout(
      _stretchStacked
          ? BoxConstraints.tightFor(width: width)
          : BoxConstraints(maxWidth: width),
    );
    final footer = _footer?.getDryLayout(BoxConstraints.tightFor(width: width));
    final below = footer == null || footer.height <= 0
        ? 0
        : footer.height + _footerGap;
    return constraints.constrain(
      Size(width, lead.height + _runGap + trailing.height + below),
    );
  }

  /// Whether a paragraph under [node] breaks inside a word: its longest
  /// word is wider than the width it was laid out at.
  static bool _breaksWord(RenderObject node) {
    var broken = false;
    void visit(RenderObject child) {
      if (broken) return;
      if (child is RenderParagraph && child.hasSize) {
        final laidOut = child.constraints;
        if (laidOut.hasBoundedWidth) {
          final longest = child.getMinIntrinsicWidth(double.infinity);
          if (longest > laidOut.maxWidth + .5) {
            broken = true;
            return;
          }
        }
      }
      child.visitChildren(visit);
    }

    visit(node);
    return broken;
  }

  @override
  void performLayout() {
    final footer = _footer;
    if (footer == null) {
      _layoutRow(constraints);
      return;
    }
    // The row first, then the footer under it at the row's width.
    _layoutRow(constraints.loosen().copyWith(maxHeight: double.infinity));
    final row = size;
    footer.layout(
      BoxConstraints.tightFor(width: row.width),
      parentUsesSize: true,
    );
    final gap = footer.size.height > 0 ? _footerGap : 0.0;
    _data(footer).offset = Offset(0, row.height + gap);
    size = constraints.constrain(
      Size(row.width, row.height + gap + footer.size.height),
    );
  }

  void _layoutRow(BoxConstraints constraints) {
    final width = constraints.maxWidth;
    final height = constraints.maxHeight;
    final ltr = _textDirection == TextDirection.ltr;
    if (!width.isFinite) {
      // Unbounded: both at their natural widths, side by side.
      _lead.layout(BoxConstraints(maxHeight: height), parentUsesSize: true);
      _trailing.layout(BoxConstraints(maxHeight: height), parentUsesSize: true);
      size = constraints.constrain(
        Size(
          _lead.size.width + _gap + _trailing.size.width,
          math.max(_lead.size.height, _trailing.size.height),
        ),
      );
      _data(_lead).offset = Offset.zero;
      _data(_trailing).offset = Offset(_lead.size.width + _gap, 0);
      _isStacked = false;
      return;
    }
    if (!_stacked) {
      final natural = math.min(
        _trailing.getMaxIntrinsicWidth(double.infinity),
        width,
      );
      final leadWidth = width - natural - _gap;
      final floor = math.max(_minLeadWidth, _minLeadFraction * width);
      if (leadWidth > 0 && leadWidth >= floor) {
        _trailing.layout(
          BoxConstraints(maxWidth: natural, maxHeight: height),
          parentUsesSize: true,
        );
        final room = math.max(0.0, width - _trailing.size.width - _gap);
        _lead.layout(
          BoxConstraints(minWidth: room, maxWidth: room, maxHeight: height),
          parentUsesSize: true,
        );
        if (!_breaksWord(_lead)) {
          final rowHeight = math.max(_lead.size.height, _trailing.size.height);
          size = constraints.constrain(Size(width, rowHeight));
          double y(Size child) =>
              _centered ? (size.height - child.height) / 2 : 0.0;
          _data(_lead).offset = Offset(
            ltr ? 0 : size.width - _lead.size.width,
            y(_lead.size),
          );
          _data(_trailing).offset = Offset(
            ltr ? size.width - _trailing.size.width : 0,
            y(_trailing.size),
          );
          _isStacked = false;
          return;
        }
      }
    }
    _lead.layout(
      BoxConstraints(minWidth: width, maxWidth: width),
      parentUsesSize: true,
    );
    _trailing.layout(
      _stretchStacked
          ? BoxConstraints(minWidth: width, maxWidth: width)
          : BoxConstraints(maxWidth: width),
      parentUsesSize: true,
    );
    size = constraints.constrain(
      Size(width, _lead.size.height + _runGap + _trailing.size.height),
    );
    _data(_lead).offset = Offset.zero;
    _data(_trailing).offset = Offset(
      ltr ? 0 : size.width - _trailing.size.width,
      _lead.size.height + _runGap,
    );
    _isStacked = true;
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// Scrolls [controller]'s own scroll view so [target] (a child inside it)
/// sits at [alignment] of its viewport, and nothing else: unlike
/// [Scrollable.ensureVisible], which also scrolls every scrollable around
/// it, a rail that reveals its selection never moves the page holding it.
/// Under reduced motion pass a zero [duration]; it then jumps.
void revealInOwnScroll(
  ScrollController controller,
  BuildContext target, {
  double alignment = .5,
  Duration duration = Duration.zero,
  Curve curve = Curves.linear,
}) {
  if (!controller.hasClients || !target.mounted) return;
  final object = target.findRenderObject();
  if (object == null || !object.attached) return;
  final viewport = RenderAbstractViewport.maybeOf(object);
  if (viewport == null) return;
  final position = controller.position;
  final offset = viewport
      .getOffsetToReveal(object, alignment)
      .offset
      .clamp(position.minScrollExtent, position.maxScrollExtent);
  if (duration == Duration.zero) {
    position.jumpTo(offset);
  } else {
    position.animateTo(offset, duration: duration, curve: curve);
  }
}

/// Keeps the room its [child] last took while [hold] is off, once [hold]
/// turns on: the child may grow, but the box never shrinks below that
/// height, so content after it does not move up (PM decision 92: a
/// cancellation deadline that passes while the page is open swaps its
/// sentence with no movement of the page). The room is measured afresh
/// whenever [hold] is off or the width changes; a box that has never been
/// laid out with [hold] off keeps no room. Extra room is empty space under
/// the child; it takes no touches and says nothing to assistive technology.
///
/// The room belongs to the reader's text size it was measured at (PM
/// decision 134 (1), FAM-2): when the text size changes while the box is
/// mounted, the room is measured again at the new size from the child as
/// it now lays out, so a room taken at 200% never leaves an empty band
/// once the reader goes back to 100%, and the box still never shrinks
/// below the child's new height from then on.
class HoldRoom extends SingleChildRenderObjectWidget {
  const HoldRoom({required this.hold, required super.child, super.key});

  /// Whether to keep the room measured before.
  final bool hold;

  @override
  RenderHoldRoom createRenderObject(BuildContext context) => RenderHoldRoom(
    hold: hold,
    textScaler: MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling,
  );

  @override
  void updateRenderObject(BuildContext context, RenderHoldRoom renderObject) =>
      renderObject
        ..hold = hold
        ..textScaler =
            MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling;
}

/// The render object of [HoldRoom].
class RenderHoldRoom extends RenderProxyBox {
  RenderHoldRoom({
    required bool hold,
    TextScaler textScaler = TextScaler.noScaling,
  }) : _hold = hold,
       _textScaler = textScaler;

  bool _hold;
  bool get hold => _hold;
  set hold(bool value) {
    if (value == _hold) return;
    _hold = value;
    markNeedsLayout();
  }

  /// The reader's text size the room was measured at.
  TextScaler _textScaler;
  TextScaler get textScaler => _textScaler;
  set textScaler(TextScaler value) {
    if (value == _textScaler) return;
    _textScaler = value;
    _rescaled = true;
    markNeedsLayout();
  }

  /// Whether the text size changed since the room was measured.
  bool _rescaled = false;

  /// The height and width last measured with [hold] off.
  double? _room;
  double? _width;

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints, parentUsesSize: true);
    final width = child.size.width;
    if (!_hold || _width != width) {
      // Off, or a new width (rotation): measure the room again.
      _room = _hold ? null : child.size.height;
      _width = width;
    } else if (_rescaled) {
      // A new text size: the room is the child as it lays out at that size.
      _room = child.size.height;
    }
    _rescaled = false;
    final room = _room ?? 0;
    size = constraints.constrain(
      Size(width, math.max(child.size.height, room)),
    );
  }

  /// The size [performLayout] would give, without changing the room.
  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    final size = child.getDryLayout(constraints);
    final room = _hold && !_rescaled && _width == size.width
        ? (_room ?? 0)
        : 0.0;
    return constraints.constrain(Size(size.width, math.max(size.height, room)));
  }
}

/// Lays out [child] with room for [reserve] too: as tall as the taller of
/// the two, drawing only [child] (PM decision 92). [reserve] is the content
/// [child] will swap to in place (a cancellation section as it reads once
/// its deadline passes), laid out at the same width so the swap never moves
/// what follows. It is never painted, hit-tested, read by assistive
/// technology or found by a test's onstage finders. Without [reserve] it is
/// [child].
class ReserveRoom extends MultiChildRenderObjectWidget {
  ReserveRoom({required Widget child, Widget? reserve, super.key})
    : super(children: [child, ?reserve]);

  @override
  MultiChildRenderObjectElement createElement() => _ReserveRoomElement(this);

  @override
  RenderReserveRoom createRenderObject(BuildContext context) =>
      RenderReserveRoom();
}

/// Keeps a [ReserveRoom]'s reserve offstage for the widget tree's onstage
/// walks (`find` in tests, as for an [Offstage] child).
class _ReserveRoomElement extends MultiChildRenderObjectElement {
  _ReserveRoomElement(ReserveRoom super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {
    final first = children.firstOrNull;
    if (first != null) visitor(first);
  }
}

class _ReserveRoomParentData extends ContainerBoxParentData<RenderBox> {}

/// The render object of [ReserveRoom].
class RenderReserveRoom extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ReserveRoomParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ReserveRoomParentData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ReserveRoomParentData) {
      child.parentData = _ReserveRoomParentData();
    }
  }

  RenderBox? get _reserve =>
      firstChild == null ? null : childAfter(firstChild!);

  @override
  double computeMinIntrinsicWidth(double height) =>
      firstChild?.getMinIntrinsicWidth(height) ?? 0;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      firstChild?.getMaxIntrinsicWidth(height) ?? 0;

  @override
  double computeMinIntrinsicHeight(double width) => math.max(
    firstChild?.getMinIntrinsicHeight(width) ?? 0,
    _reserve?.getMinIntrinsicHeight(width) ?? 0,
  );

  @override
  double computeMaxIntrinsicHeight(double width) => math.max(
    firstChild?.getMaxIntrinsicHeight(width) ?? 0,
    _reserve?.getMaxIntrinsicHeight(width) ?? 0,
  );

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      firstChild?.getDistanceToActualBaseline(baseline);

  /// The size [performLayout] gives: the child's, as tall as the reserve
  /// at the child's width when that is taller.
  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = firstChild;
    if (child == null) return constraints.smallest;
    final size = child.getDryLayout(constraints);
    final reserve = _reserve;
    final height = reserve == null
        ? size.height
        : math.max(
            size.height,
            reserve
                .getDryLayout(BoxConstraints.tightFor(width: size.width))
                .height,
          );
    return constraints.constrain(Size(size.width, height));
  }

  @override
  void performLayout() {
    final child = firstChild;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints, parentUsesSize: true);
    final reserve = _reserve;
    var height = child.size.height;
    if (reserve != null) {
      // The reserve at the child's own width, so the two wrap alike.
      reserve.layout(
        BoxConstraints.tightFor(width: child.size.width),
        parentUsesSize: true,
      );
      height = math.max(height, reserve.size.height);
    }
    size = constraints.constrain(Size(child.size.width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = firstChild;
    if (child != null) context.paintChild(child, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = firstChild;
    if (child == null) return false;
    return child.hitTest(result, position: position);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    final child = firstChild;
    if (child != null) visitor(child);
  }
}

/// From 175% text a date sheet's two end fields collapse into one summary
/// line, and the vertical switch drops its glyphs (PM decision 109).
bool djlCondenses(BuildContext context) => djlTextScale(context) >= 1.75;

/// How many lines [text] takes in [style] at [scaler] across [width].
int textLines(
  String text,
  TextStyle style,
  double width, {
  TextScaler scaler = TextScaler.noScaling,
  TextDirection textDirection = TextDirection.ltr,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: textDirection,
    textScaler: scaler,
  )..layout(maxWidth: math.max(0, width));
  final lines = painter.computeLineMetrics().length;
  painter.dispose();
  return lines;
}

/// The key of a sheet's footer ([SheetScrollBody], [ContentSheetBody]),
/// pinned or in the scroll.
const sheetFooterKey = ValueKey('sheet-footer');

/// The key of a [SheetScrollBody]'s summary, over the footer or ending the
/// scroll.
const sheetSummaryKey = ValueKey('sheet-summary');

/// A picker's Done as a screen reader hears it (PM decisions 113 and 118):
/// [spoken], the selection it keeps, then every rule sentence in [rules]
/// that applies, whether or not the sheet shows it at this text size
/// ("Done, …, 3 days. Choose a pick-up time in the future. Choose a
/// drop-off after pick-up."). With no rule it is [spoken] alone.
String spokenWithRules(String spoken, Iterable<String> rules) =>
    rules.isEmpty ? spoken : '$spoken. ${rules.join(' ')}';

/// A picker sheet's body (PM decisions 100, 109 and 113): its [header] (the
/// end fields), its [slivers] (the calendar months, the time rails), its
/// [summary] (the selection in one sentence), its [notices] (a rule's
/// refusal) and its [footer] (Done), the last three on Paper over a
/// hairline, make one [CustomScrollView]. Below 150% text the header stays
/// pinned at the top of that scroll, so the end being set is always in
/// view, and the summary, the notices and the footer stay pinned under it,
/// above the home indicator. From 150% the header and the summary scroll
/// with the months: the header first, the summary as the last sliver, so
/// large text never leaves the calendar a sliver of the sheet (the price
/// stub's rule in mobile.md 6.7).
///
/// The footer follows [pinFooter]. A picker sheet sets it (PM decision
/// 113): Done is the only way to apply the choice and one pill never
/// overflows, so the footer stays pinned at every text size, with the
/// notices over it (they say why the choice is refused); from 150% they
/// scroll in place beyond a cap. On a phone as wide as the golden devices
/// ([fullRuleWidth]) the cap is [noticeGrowShare] of the body, so the one
/// rule a picker shows from 150% grows to fit its whole sentence at every
/// text size, up to AX5, and the months scroll in the rest (PM decisions
/// 118 and 124). On a narrower phone the cap is [noticeShare], with a
/// hairline at the edge where a sentence too long for it scrolls: the
/// fallback for phones too small to fit one rule (decision 119).
/// Without [pinFooter] the notices and the footer unpin with the header
/// and end the scroll from 150%, as the sheets with money actions do (PM
/// decision 100).
///
/// Under a pinned footer no day tap moves the months (PM decision 135
/// (1)): where the months lose room at their end while they are scrolled
/// to it (a rule notice cleared, a shorter summary or Done in the pinned
/// footer, the summary that ends the scroll gone), the scroll keeps that
/// room as an empty end ([_EndSlack]), so its offset is not pulled back;
/// the room goes as the reader scrolls back up, and does not come back.
class SheetScrollBody extends StatelessWidget {
  const SheetScrollBody({
    required this.slivers,
    required this.footer,
    this.header,
    this.summary,
    this.notices,
    this.controller,
    this.pinFooter = false,
    super.key,
  });

  final Widget? header;
  final List<Widget> slivers;
  final Widget? summary;
  final Widget? notices;
  final Widget footer;
  final ScrollController? controller;

  /// Whether the footer stays pinned at every text size (PM decision 113,
  /// picker sheets only).
  final bool pinFooter;

  /// The most of the body the notices take over a footer pinned at large
  /// text on a phone narrower than the golden devices, so the months keep
  /// most of the sheet (the fallback).
  static const noticeShare = .25;

  /// The most of the body the notices take over a footer pinned at large
  /// text on a phone at least [fullRuleWidth] wide: room for one rule's
  /// whole sentence at every text size (PM decision 124). Below 300% text
  /// a rule takes well under [noticeShare] of it.
  static const noticeGrowShare = .4;

  /// The narrowest phone whose notices take [noticeGrowShare]: the golden
  /// devices (402 pt and 411 dp) and wider.
  static const fullRuleWidth = 400.0;

  /// Whether the header and the summary stay pinned: below 150% text.
  static bool pins(BuildContext context) => !djlUnpins(context);

  @override
  Widget build(BuildContext context) {
    final pinned = pins(context);
    final footPinned = pinned || pinFooter;
    final header = this.header;
    // The months scroll under a pinned header, so it is opaque, to the
    // last pixel of its top edge (PM decision 132 (9)). It keeps the
    // tallest room it has taken, so a day tap that shortens the fields
    // never moves the months or the day under them (PM decision 134 (1)).
    final head = header == null
        ? null
        : OpaqueEdge(child: KeepRoom(child: header));
    final summary = this.summary == null
        ? null
        : KeyedSubtree(key: sheetSummaryKey, child: this.summary!);
    // The summary sits over the footer wherever the footer goes, except
    // when a picker's footer stays pinned alone from 150% text.
    final summaryInFoot = summary != null && (pinned || !pinFooter);
    // [cap] bounds the notices over a footer pinned at large text.
    Widget foot({double? cap}) {
      final notices = this.notices;
      return DecoratedBox(
        key: sheetFooterKey,
        decoration: BoxDecoration(
          color: DjlColor.paper,
          border: Border(top: BorderSide(color: djlHairline(context))),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              DjlSpace.gutter,
              DjlSpace.sm,
              DjlSpace.gutter,
              DjlSpace.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ?(summaryInFoot ? summary : null),
                if (notices != null)
                  cap == null
                      ? notices
                      : _CappedNotices(cap: cap, child: notices),
                footer,
              ],
            ),
          ),
        ),
      );
    }

    final endSummary = summary == null || summaryInFoot
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(
              DjlSpace.gutter,
              DjlSpace.md,
              DjlSpace.gutter,
              DjlSpace.md,
            ),
            child: summary,
          );
    final scroll = CustomScrollView(
      controller: controller,
      slivers: [
        if (head != null)
          pinned
              ? PinnedHeaderSliver(child: head)
              : SliverToBoxAdapter(child: head),
        // No row of the months is ever drawn cut through under the header
        // (PM decision 134 (1)).
        for (final sliver in slivers) WholeRows(sliver: sliver),
        if (!footPinned) ...[
          ?(endSummary == null ? null : SliverToBoxAdapter(child: endSummary)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: DjlSpace.md),
              child: foot(),
            ),
          ),
        ] else
          // The summary ending the scroll, and the room the months lose at
          // their end under the pinned footer (PM decision 135 (1)).
          _EndSlack(child: endSummary),
      ],
    );
    if (!footPinned) return scroll;
    Widget body(Widget foot) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: scroll),
        foot,
      ],
    );
    if (pinned || notices == null) return body(foot());
    final share = MediaQuery.sizeOf(context).width >= fullRuleWidth
        ? noticeGrowShare
        : noticeShare;
    return LayoutBuilder(
      builder: (context, constraints) =>
          body(foot(cap: constraints.maxHeight * share)),
    );
  }
}

/// The end of a picker sheet's scroll under a pinned footer: the summary
/// that ends it from 150% text ([child], if any), then the room the months
/// lose at their end while they are scrolled to it (a rule notice cleared,
/// a shorter summary or Done in the pinned footer, the summary gone while a
/// stay has no check-out), so the scroll's end does not come up and pull
/// the months, and the day just tapped, down (PM decision 135 (1)). That
/// room is never more than what is left under the months and [child] in
/// view, so it goes as the reader scrolls back up, and once gone does not
/// come back. It draws nothing and takes no touches.
class _EndSlack extends SingleChildRenderObjectWidget {
  const _EndSlack({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderEndSlack();
}

class _RenderEndSlack extends RenderSliverSingleBoxAdapter {
  /// The scroll's room and the child's height at the last layout, and the
  /// room kept.
  double? _viewport;
  double? _child;
  double _slack = 0;

  @override
  void performLayout() {
    final constraints = this.constraints;
    final child = this.child;
    var extent = 0.0;
    if (child != null) {
      child.layout(constraints.asBoxConstraints(), parentUsesSize: true);
      extent = child.size.height;
    }
    final viewport = constraints.viewportMainAxisExtent;
    final lastViewport = _viewport;
    final lastChild = _child;
    _viewport = viewport;
    _child = extent;
    // The room the scroll's end would come up by.
    if (lastViewport != null && viewport > lastViewport) {
      _slack += viewport - lastViewport;
    }
    if (lastChild != null && extent < lastChild) {
      _slack += lastChild - extent;
    }
    // Never more than the room under the months and the child in view:
    // the reader scrolling up takes it back for good.
    final shown = math.max(0.0, extent - constraints.scrollOffset);
    _slack = clampDouble(
      math.min(_slack, constraints.remainingPaintExtent - shown),
      0,
      double.infinity,
    );
    final total = extent + _slack;
    final paint = calculatePaintOffset(constraints, from: 0, to: total);
    geometry = SliverGeometry(
      scrollExtent: total,
      paintExtent: paint,
      layoutExtent: paint,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: total),
      maxPaintExtent: total,
      hitTestExtent: paint,
      hasVisualOverflow:
          extent > constraints.remainingPaintExtent ||
          constraints.scrollOffset > 0,
    );
    if (child != null) setChildParentData(child, constraints, geometry!);
  }
}

/// A pinned footer's notices at large text: at most [cap] tall, scrolling
/// in place beyond it. While they overflow, a hairline marks the edge where
/// they scroll and a gap keeps them off Done, so a sentence cut at that
/// edge reads as more to scroll rather than as a box run into Done. Their
/// scroll never takes the route's primary controller from the months.
class _CappedNotices extends StatefulWidget {
  const _CappedNotices({required this.cap, required this.child});

  final double cap;
  final Widget child;

  @override
  State<_CappedNotices> createState() => _CappedNoticesState();
}

class _CappedNoticesState extends State<_CappedNotices> {
  /// Whether the notices are taller than [_CappedNotices.cap].
  bool _overflows = false;

  bool _measure(ScrollMetricsNotification notification) {
    final overflows = notification.metrics.maxScrollExtent > 0;
    if (overflows != _overflows) setState(() => _overflows = overflows);
    return false;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: _overflows ? DjlSpace.xs : 0),
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: _overflows
            ? Border(bottom: BorderSide(color: djlHairline(context)))
            : null,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.cap),
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: _measure,
          child: SingleChildScrollView(primary: false, child: widget.child),
        ),
      ),
    ),
  );
}

/// A content-sized sheet's body (the guests and the passengers pickers)
/// whose [footer] (Done) stays pinned under its [content] at every text
/// size (PM decision 113): where the sheet holds both, they read as one
/// column; where it cannot, the content scrolls above the footer, which
/// then shows a hairline over it. The footer sits above the home indicator
/// or the gesture handle.
class ContentSheetBody extends StatefulWidget {
  const ContentSheetBody({
    required this.content,
    required this.footer,
    super.key,
  });

  final Widget content;
  final Widget footer;

  @override
  State<ContentSheetBody> createState() => _ContentSheetBodyState();
}

class _ContentSheetBodyState extends State<ContentSheetBody> {
  /// Whether the content is taller than the room above the footer.
  bool _overflows = false;

  bool _measure(ScrollMetricsNotification notification) {
    final overflows = notification.metrics.maxScrollExtent > 0;
    if (overflows != _overflows) setState(() => _overflows = overflows);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: _measure,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: DjlSpace.gutter),
              child: widget.content,
            ),
          ),
        ),
        DecoratedBox(
          key: sheetFooterKey,
          decoration: BoxDecoration(
            border: _overflows
                ? Border(top: BorderSide(color: djlHairline(context)))
                : null,
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              DjlSpace.gutter,
              _overflows ? DjlSpace.sm : 0,
              DjlSpace.gutter,
              DjlSpace.lg + bottom,
            ),
            child: widget.footer,
          ),
        ),
      ],
    );
  }
}

/// One segment of [StackedSegments].
@immutable
class Segment<T> {
  const Segment(this.value, this.label);

  final T value;
  final String label;
}

/// A segmented switch whose labels no longer fit side by side, stacked as
/// full-width rows (PM decision 109): a tray at the control radius plus its
/// 4 pt inset (18) holding 14 radius rows, the selected one filled
/// ([selectedColor], with [selectedShadow]). Each row is one button that
/// takes the full width and wraps its label between words, never inside
/// one ([FitText]).
///
/// Rows read as selected buttons, or with [exclusive] as the checked choice
/// of a single-choice group ("Trip type"). Null [onChanged] disables them.
class StackedSegments<T> extends StatelessWidget {
  const StackedSegments({
    required this.segments,
    required this.value,
    required this.onChanged,
    this.selectedColor = DjlColor.lemon,
    this.selectedShadow = const [],
    this.trayColor = DjlColor.desk,
    this.exclusive = false,
    super.key,
  });

  final List<Segment<T>> segments;
  final T? value;
  final ValueChanged<T>? onChanged;
  final Color selectedColor;
  final List<BoxShadow> selectedShadow;
  final Color trayColor;
  final bool exclusive;

  /// The rows' radius: the control radius once a switch wraps.
  static const radius = DjlRadius.control;

  /// The label style of a segment, selected or not.
  static TextStyle labelStyle(DjlType t, {required bool on}) => t
      .geist(16, 560, height: 1.25)
      .copyWith(
        color: on ? DjlColor.ink : t.secondary,
        fontVariations: [FontVariation('wght', t.weightFor(on ? 700 : 560))],
        fontWeight: DjlType.nearestWeight(t.weightFor(on ? 700 : 560)),
      );

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final contrast = djlHighContrast(context);
    final duration = DjlMotion.of(context, DjlMotion.state);
    Widget row(Segment<T> segment) {
      final on = segment.value == value;
      final enabled = onChanged != null;
      void pick() {
        if (!enabled || on) return;
        TravelFeedback.selectionClick();
        onChanged!(segment.value);
      }

      return Semantics(
        container: true,
        button: true,
        enabled: enabled,
        selected: exclusive ? null : on,
        checked: exclusive ? on : null,
        inMutuallyExclusiveGroup: exclusive ? true : null,
        label: trCopy(context, segment.label),
        excludeSemantics: true,
        onTap: enabled ? pick : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? pick : null,
          child: AnimatedContainer(
            duration: duration,
            curve: DjlMotion.ease,
            constraints: BoxConstraints(minHeight: DjlSpace.target(context)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            alignment: AlignmentDirectional.centerStart,
            decoration: BoxDecoration(
              color: on ? selectedColor : selectedColor.withValues(alpha: 0),
              borderRadius: BorderRadius.circular(radius),
              border: contrast && on
                  ? Border.all(color: DjlColor.control)
                  : null,
              boxShadow: on ? selectedShadow : null,
            ),
            child: FitText(
              trCopy(context, segment.label),
              style: labelStyle(t, on: on),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(DjlSpace.xxs),
      decoration: BoxDecoration(
        color: contrast ? DjlColor.paper : trayColor,
        borderRadius: BorderRadius.circular(radius + DjlSpace.xxs),
        border: contrast ? Border.all(color: DjlColor.control) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < segments.length; i++) ...[
            if (i > 0) const SizedBox(height: 2),
            row(segments[i]),
          ],
        ],
      ),
    );
  }
}

/// Whether any of [labels] would wrap (or break) in a segment of [width]
/// with [padding] on each side, set in [style] at the reader's size: the
/// side-by-side switch then stacks as [StackedSegments].
bool segmentLabelsWrap(
  BuildContext context,
  List<String> labels,
  TextStyle style,
  double width, {
  double padding = 16,
}) {
  final scaler = MediaQuery.textScalerOf(context);
  final room = width - padding * 2;
  return labels.any(
    (label) => textLines(label, style, room, scaler: scaler) > 1,
  );
}

/// A child that runs to the edges of a list whose other children are inset
/// one by one (the shared `TravelScroll` built with `bleed`), and takes
/// touches there: a results chip row that scrolls sideways under the
/// screen's edges, with its first chip on the gutter. Anywhere else it is
/// its child.
class FullBleed extends StatelessWidget {
  const FullBleed({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// A dates sheet's fields from 150% text (PM decisions 109, 129 and 130
/// (3); the flight and hotel dates sheets): a
/// sliver that scrolls away with the months like any other, comes back in
/// over them while the traveler scrolls toward the start, and leaves again
/// as they scroll on. [RenderFloatingSheetFields.reveal] shows it over the
/// months wherever the scroll is, which the sheet does once at open. While
/// it is out of view it sits where the scroll has put it, as if it had
/// scrolled with the months.
///
/// Where the fields' top edge falls between two device pixels, the pixel
/// row it crosses is covered in [ground] too, so a calendar row passing
/// under the fields never shows through that row as a clipped sliver of
/// digits between the sheet's title and the fields (PM decision 132 (9)).
class FloatingSheetFields extends SingleChildRenderObjectWidget {
  const FloatingSheetFields({
    this.revealAtStart = false,
    this.ground = DjlColor.paper,
    super.key,
    super.child,
  });

  /// Shows the fields whole over the months at the first layout, wherever
  /// the scroll opens (the hotel dates sheet, which opens on the check-in's
  /// month).
  final bool revealAtStart;

  /// The fields' own opaque ground, which also covers the pixel row their
  /// top edge crosses.
  final Color ground;

  @override
  RenderFloatingSheetFields createRenderObject(BuildContext context) =>
      RenderFloatingSheetFields(ground: ground)
        .._revealing = revealAtStart
        ..ratio = OpaqueEdge.ratioOf(context);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderFloatingSheetFields renderObject,
  ) => renderObject
    ..ground = ground
    ..ratio = OpaqueEdge.ratioOf(context);
}

/// The render object of [FloatingSheetFields].
class RenderFloatingSheetFields extends RenderSliverSingleBoxAdapter {
  RenderFloatingSheetFields({Color ground = DjlColor.paper}) : _ground = ground;

  Color _ground;
  set ground(Color value) {
    if (value == _ground) return;
    _ground = value;
    markNeedsPaint();
  }

  /// The device's pixel ratio.
  double ratio = 1;

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child != null && geometry!.visible) {
      final data = child.parentData! as SliverPhysicalParentData;
      OpaqueEdge.paintGround(
        context.canvas,
        (offset + data.paintOffset) & child.size,
        _ground,
        top: child.localToGlobal(Offset.zero).dy,
        ratio: ratio,
      );
    }
    super.paint(context, offset);
  }

  /// How far above the top of the scroll the fields' top sits: 0 when they
  /// show whole, their scroll offset when they sit where the scroll put
  /// them.
  double _hidden = 0;
  double? _lastScrollOffset;
  bool _revealing = false;

  /// Shows the fields whole at the top, over the months, at the next
  /// layout.
  void reveal() {
    _revealing = true;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      geometry = SliverGeometry.zero;
      return;
    }
    child.layout(constraints.asBoxConstraints(), parentUsesSize: true);
    final extent = child.size.height;
    final offset = constraints.scrollOffset;
    final last = _lastScrollOffset;
    if (last == null || (offset >= last && _hidden >= extent)) {
      // Out of view and scrolling on (or laid out for the first time):
      // where the scroll puts them.
      _hidden = offset;
    } else {
      // Toward the start the fields come in, by as much as the months
      // move, whether a drag or a fling moves them (as a floating app bar
      // does); toward the end they leave with the months.
      final delta = last - offset;
      if (delta > 0) _hidden = math.min(_hidden, extent);
      _hidden = clampDouble(_hidden - delta, 0, offset);
    }
    if (_revealing) {
      _revealing = false;
      _hidden = 0;
    }
    _lastScrollOffset = offset;
    // Painted, hit and measured where they sit (a vertical scroll).
    (child.parentData! as SliverPhysicalParentData).paintOffset = Offset(
      0,
      -_hidden,
    );
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: clampDouble(
        extent - _hidden,
        0,
        constraints.remainingPaintExtent,
      ),
      // They lie over the months instead of pushing them down.
      layoutExtent: clampDouble(
        extent - offset,
        0,
        constraints.remainingPaintExtent,
      ),
      maxPaintExtent: extent,
      hasVisualOverflow: true,
    );
  }

  @override
  double childMainAxisPosition(RenderBox child) => -_hidden;
}

/// A sheet's sliver (the months of a dates sheet) whose [WholeRow]s (a
/// month's heading, its weekday heads, each week of days) are never drawn
/// cut through where the scroll is covered (PM decision 134 (1), FB-IOS-2
/// and FAB-4): nothing of it is drawn under a pinned or floating header,
/// and a row that edge crosses is left out whole, so the band between the
/// header (or the top of the scroll) and the first whole row is Paper. No
/// descender of a month heading and no tops or bottoms of digits ever show
/// under the header, at any text size, at rest or while the months scroll.
/// The band takes no touches. [SheetScrollBody] puts every sliver it is
/// given in one.
class WholeRows extends SingleChildRenderObjectWidget {
  const WholeRows({required Widget sliver, super.key}) : super(child: sliver);

  @override
  RenderWholeRows createRenderObject(BuildContext context) => RenderWholeRows();
}

/// The render object of [WholeRows].
class RenderWholeRows extends RenderProxySliver {
  /// The rows inside it, as they attach.
  final _rows = <RenderWholeRow>{};

  /// A row that ends within this of the covered edge is on it, not across
  /// it.
  static const _tolerance = .01;

  /// Where the drawn part of the sliver started at its last paint, in its
  /// own coordinates: the covered edge, or the bottom of the row it cuts.
  double _drawnFrom = 0;

  /// Whether the scroll runs down the screen, the one direction the rows
  /// are kept whole in.
  bool get _down => constraints.axisDirection == AxisDirection.down;

  /// The end of the part of the sliver covered by the slivers before it (a
  /// pinned header, floating fields), in its own coordinates; 0, the top of
  /// the scroll, where nothing covers it.
  double get coveredEdge => math.max(0, constraints.overlap);

  /// The row the covered edge cuts through, its top and bottom in the
  /// sliver's coordinates; null where the edge falls between rows.
  ({double top, double bottom})? get cutRow {
    if (!_down) return null;
    final edge = coveredEdge;
    ({double top, double bottom})? cut;
    for (final row in _rows) {
      if (!row.attached || !row.hasSize) continue;
      final top = MatrixUtils.transformPoint(
        row.getTransformTo(this),
        Offset.zero,
      ).dy;
      final bottom = top + row.size.height;
      if (top < edge - _tolerance && bottom > edge + _tolerance) {
        if (cut == null || bottom > cut.bottom) {
          cut = (top: top, bottom: bottom);
        }
      }
    }
    return cut;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null || !child.geometry!.visible) {
      layer = null;
      return;
    }
    final from = _down ? math.max(coveredEdge, cutRow?.bottom ?? 0) : 0.0;
    _drawnFrom = from;
    if (from <= 0) {
      layer = null;
      context.paintChild(child, offset);
      return;
    }
    layer = context.pushClipRect(
      needsCompositing,
      offset,
      Rect.fromLTRB(
        0,
        from,
        constraints.crossAxisExtent,
        math.max(from, constraints.remainingPaintExtent),
      ),
      (context, offset) => context.paintChild(child, offset),
      oldLayer: layer is ClipRectLayer ? layer! as ClipRectLayer : null,
    );
  }

  @override
  bool hitTest(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) {
    // The band over a row left out takes no touches.
    if (mainAxisPosition < _drawnFrom) return false;
    return super.hitTest(
      result,
      mainAxisPosition: mainAxisPosition,
      crossAxisPosition: crossAxisPosition,
    );
  }
}

/// One row of a [WholeRows] sliver (a month heading, the weekday heads, a
/// week of days): drawn whole or not at all where the scroll is covered.
/// Outside one it is its child.
class WholeRow extends SingleChildRenderObjectWidget {
  const WholeRow({super.key, super.child});

  @override
  RenderWholeRow createRenderObject(BuildContext context) => RenderWholeRow();
}

/// The render object of [WholeRow].
class RenderWholeRow extends RenderProxyBox {
  /// The sliver it is a row of, while attached.
  RenderWholeRows? _group;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    RenderObject? node = parent;
    while (node != null && node is! RenderAbstractViewport) {
      if (node is RenderWholeRows) {
        _group = node.._rows.add(this);
        break;
      }
      node = node.parent;
    }
  }

  @override
  void detach() {
    _group?._rows.remove(this);
    _group = null;
    super.detach();
  }
}

/// Moves [position] the least it takes for the covered edge of each
/// [WholeRows] under [context] to fall between two rows, so a sheet opens
/// on a row boundary (PM decision 134 (1), FB-IOS-2 and FAB-4): back, so
/// the row it cut shows whole, where [keep] (the day the sheet opens on)
/// still shows whole above the foot of the scroll; otherwise on, so that
/// row passes under the header whole. Floating fields over the months show
/// whole again after the move. Returns whether it moved.
bool alignScrollToRows(
  BuildContext context,
  ScrollPosition position, {
  RenderBox? keep,
}) {
  if (!context.mounted || !position.hasPixels) return false;
  final groups = <RenderWholeRows>[];
  final fields = <RenderFloatingSheetFields>[];
  void visit(Element element) {
    final object = element.renderObject;
    if (element.widget is WholeRows && object is RenderWholeRows) {
      groups.add(object);
    } else if (element.widget is FloatingSheetFields &&
        object is RenderFloatingSheetFields) {
      fields.add(object);
    }
    element.visitChildren(visit);
  }

  context.visitChildElements(visit);
  for (final group in groups) {
    if (!group.attached || group.geometry == null) continue;
    final cut = group.cutRow;
    if (cut == null) continue;
    final edge = group.coveredEdge;
    final back = edge - cut.top;
    final on = cut.bottom - edge;
    var fitsBack = position.pixels - back >= position.minScrollExtent - .01;
    if (fitsBack && keep != null && keep.attached && keep.hasSize) {
      final RenderObject? viewport = RenderAbstractViewport.maybeOf(keep);
      if (viewport is RenderBox) {
        final bottom = MatrixUtils.transformPoint(
          keep.getTransformTo(viewport),
          Offset(0, keep.size.height),
        ).dy;
        fitsBack = bottom + back <= viewport.size.height + .01;
      }
    }
    final fitsOn = position.pixels + on <= position.maxScrollExtent + .01;
    if (!fitsBack && !fitsOn) continue;
    position.jumpTo(position.pixels + (fitsBack ? -back : on));
    for (final floating in fields) {
      floating.reveal();
    }
    return true;
  }
  return false;
}

/// Keeps the tallest room its [child] has taken at one width and text
/// size: the child may grow, but the box never shrinks while it lives, so
/// what follows it never moves up (PM decision 134 (1), FAB-1: a dates
/// sheet's fields that read shorter after a day tap keep their room, so
/// the months under them, and the day just tapped, stay where they were).
/// A new width or text size measures the room again. The extra room is
/// empty space under the child.
class KeepRoom extends SingleChildRenderObjectWidget {
  const KeepRoom({super.key, super.child});

  @override
  RenderKeepRoom createRenderObject(BuildContext context) =>
      RenderKeepRoom(MediaQuery.textScalerOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderKeepRoom renderObject) =>
      renderObject.scaler = MediaQuery.textScalerOf(context);
}

/// The render object of [KeepRoom].
class RenderKeepRoom extends RenderProxyBox {
  RenderKeepRoom(this._scaler);

  TextScaler _scaler;
  set scaler(TextScaler value) {
    if (value == _scaler) return;
    _scaler = value;
    _room = 0;
    markNeedsLayout();
  }

  /// The tallest the child has been at [_width].
  double _room = 0;
  double? _width;

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints, parentUsesSize: true);
    final width = child.size.width;
    if (width != _width) {
      _width = width;
      _room = 0;
    }
    _room = math.max(_room, child.size.height);
    size = constraints.constrain(Size(width, _room));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    final size = child.getDryLayout(constraints);
    final room = size.width == _width ? _room : 0.0;
    return constraints.constrain(Size(size.width, math.max(size.height, room)));
  }
}

/// An opaque [color] ground under [child] (a sheet's pinned header) that
/// also covers the device pixel row its top edge crosses: where that edge
/// falls between two pixels, what scrolls under the header (a calendar
/// row) would otherwise show through that row as a clipped sliver (PM
/// decision 132 (9)). The extra sliver of ground, under one device pixel,
/// lies above the box, where the scroll view around it clips anything
/// outside it.
class OpaqueEdge extends SingleChildRenderObjectWidget {
  const OpaqueEdge({
    this.color = DjlColor.paper,
    required super.child,
    super.key,
  });

  final Color color;

  /// The device pixel ratio under [context].
  static double ratioOf(BuildContext context) =>
      MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;

  /// Paints the ground of a box at [rect] whose top edge is at the global
  /// y [top] on a screen of [ratio] device pixels to a point, reaching up
  /// to the top of the device pixel row that edge crosses (nothing more
  /// where the edge lies on a pixel boundary). One rect: two rects meeting
  /// inside a device pixel would each cover only part of it, and what lies
  /// under would still show through.
  static void paintGround(
    Canvas canvas,
    Rect rect,
    Color color, {
    required double top,
    required double ratio,
  }) {
    final row = (top * ratio + 1e-6).floorToDouble() / ratio;
    final reach = math.max(0.0, top - row);
    canvas.drawRect(
      Rect.fromLTRB(rect.left, rect.top - reach, rect.right, rect.bottom),
      Paint()..color = color,
    );
  }

  @override
  RenderOpaqueEdge createRenderObject(BuildContext context) =>
      RenderOpaqueEdge(color)..ratio = ratioOf(context);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderOpaqueEdge renderObject,
  ) => renderObject
    ..color = color
    ..ratio = ratioOf(context);
}

/// The render object of [OpaqueEdge].
class RenderOpaqueEdge extends RenderProxyBox {
  RenderOpaqueEdge(this._color);

  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  /// The device's pixel ratio.
  double ratio = 1;

  @override
  void paint(PaintingContext context, Offset offset) {
    OpaqueEdge.paintGround(
      context.canvas,
      offset & size,
      _color,
      top: localToGlobal(Offset.zero).dy,
      ratio: ratio,
    );
    super.paint(context, offset);
  }
}

/// A block of a scrolling page whose height may change while the page is
/// covered (Explore's "Continue your search", which gains a row when a
/// board row below it sends a search and its results cover Explore). While
/// [keep] is on, a change of its height moves the scroll by as much in the
/// same layout, so what follows it (the board row the traveler tapped)
/// stays where it was on screen, and the page comes back as it was left
/// (PM decision 132 (20)). Off, it pushes what follows as any block does.
class KeepBelowInPlace extends SingleChildRenderObjectWidget {
  const KeepBelowInPlace({required this.keep, required super.child, super.key});

  /// Whether what follows the block keeps its place on screen.
  final bool keep;

  @override
  RenderKeepBelowInPlace createRenderObject(BuildContext context) =>
      RenderKeepBelowInPlace(Scrollable.maybeOf(context)?.position)
        ..keep = keep;

  @override
  void updateRenderObject(
    BuildContext context,
    RenderKeepBelowInPlace renderObject,
  ) => renderObject
    ..position = Scrollable.maybeOf(context)?.position
    ..keep = keep;
}

/// The render object of [KeepBelowInPlace].
class RenderKeepBelowInPlace extends RenderProxyBox {
  RenderKeepBelowInPlace(this.position);

  /// The scroll the block is in.
  ScrollPosition? position;

  /// Whether what follows the block keeps its place on screen.
  bool keep = false;

  /// The height of the block at its last layout.
  double? _height;

  @override
  void performLayout() {
    super.performLayout();
    final before = _height;
    _height = size.height;
    final position = this.position;
    if (!keep || before == null || position == null || !position.hasPixels) {
      return;
    }
    final change = size.height - before;
    if (change.abs() < .5) return;
    position.correctBy(change);
  }
}

/// A line of text that keeps given phrases whole: a date ("Feb 6, 2027"),
/// a zone ("Toronto time"), a duration ("1 h 35 min") (PM decisions 93,
/// 124 and 132 (7)). Where the line as written breaks inside none of them
/// on the width it is given, it is drawn exactly as written; otherwise each
/// phrase is bound with no-break spaces, so it moves to the next line
/// whole, and where a phrase is wider than the whole line the text is set
/// just small enough for it to fit ([WordFit.scalerFor]). It always reads
/// as written.
///
/// [phrases] finds the phrases in [text]; [PhraseText.dates] and
/// [PhraseText.zones] are the usual ones.
class PhraseText extends StatelessWidget {
  const PhraseText(
    this.text, {
    required this.style,
    required this.phrases,
    this.textAlign,
    super.key,
  });

  final String text;
  final TextStyle style;
  final List<RegExp> phrases;
  final TextAlign? textAlign;

  /// "Feb 6, 2027", "Feb 6", "Sat, Feb 6".
  static final dates = RegExp(
    r'(?:(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun), )?'
    r'(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) \d{1,2}'
    r'(?:, \d{4})?',
  );

  /// "Toronto time", "Belize City time".
  static final zones = RegExp(
    r"[\p{Lu}][\p{L}.'\-]*(?: [\p{Lu}][\p{L}.'\-]*)* time",
    unicode: true,
  );

  /// "1 h 35 min", "4 h", "45 min".
  static final durations = RegExp(r'\d+ h(?: \d+ min)?|\d+ min');

  /// [text] with the spaces inside its [phrases] made no-break.
  static String bind(String text, List<RegExp> phrases) {
    var bound = text;
    for (final phrase in phrases) {
      bound = bound.replaceAllMapped(
        phrase,
        (match) => match[0]!.replaceAll(' ', ' '),
      );
    }
    return bound;
  }

  /// Whether [text] set in [style] across [width] breaks inside one of its
  /// [phrases].
  static bool splits(
    String text,
    TextStyle style,
    double width, {
    required List<RegExp> phrases,
    TextScaler scaler = TextScaler.noScaling,
    TextDirection textDirection = TextDirection.ltr,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textScaler: scaler,
    )..layout(maxWidth: width);
    try {
      for (final phrase in phrases) {
        for (final match in phrase.allMatches(text)) {
          final boxes = painter.getBoxesForSelection(
            TextSelection(baseOffset: match.start, extentOffset: match.end),
          );
          if ({for (final box in boxes) box.top.round()}.length > 1) {
            return true;
          }
        }
      }
      return false;
    } finally {
      painter.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final scaler = MediaQuery.textScalerOf(context);
      final direction = Directionality.of(context);
      final resolved = WordFit.resolve(context, style);
      if (!width.isFinite ||
          !splits(
            text,
            resolved,
            width,
            phrases: phrases,
            scaler: scaler,
            textDirection: direction,
          )) {
        return Text(trCopy(context, text), style: style, textAlign: textAlign);
      }
      final bound = bind(text, phrases);
      final fitted = WordFit.scalerFor(
        bound,
        resolved,
        width,
        scaler: scaler,
        textDirection: direction,
      );
      return Text(
        trCopy(context, bound),
        style: style,
        textAlign: textAlign,
        semanticsLabel: trCopy(context, text),
        textScaler: identical(fitted, scaler) ? null : fitted,
      );
    },
  );
}

/// A short phrase that never wraps (a zone, "Toronto time"): drawn as
/// written on one line, and set just small enough to fit where the line is
/// narrower than it (PM decision 132 (7)). It answers intrinsic
/// measurements, so it may sit in an [IntrinsicHeight].
class OneLine extends StatelessWidget {
  const OneLine(this.text, {required this.style, super.key});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(
      trCopy(context, text),
      style: style,
      maxLines: 1,
      softWrap: false,
    ),
  );
}
