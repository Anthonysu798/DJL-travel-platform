/// The price stub, the signature of the money path, and the price details
/// sheet it opens (mobile.md 6.7 and 6.10).
library;

import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../core/travel_icons.dart';
import 'actions.dart';
import 'documents.dart' show KeptText, WordFit, keepUnitsTogether;
import 'money.dart';
import 'notices.dart' show WaitLineTone;
import 'shell/sheets.dart' show showDjlModalSheet;
import 'tokens.dart';
import 'type.dart';
import 'ticket.dart';

/// The spoken name of the stub's custom action.
const showPriceDetailsLabel = 'Show price details';

/// One Ink ticket stub carrying the money and the next action, from offer
/// detail through checkout. A dashed perforation with the ticket's notches
/// splits it: the facts (the amount, or on checkout what is bought, with a
/// caption) and the one action as a Lemon pill (on Ink the primary flips to
/// Lemon: the Black Action Rule).
///
/// - Side by side when the whole amount and the whole action fit in the
///   capsule (a vertical perforation, notches top and bottom); otherwise,
///   and from 130% text, stacked (facts above a horizontal perforation,
///   notches left and right, the action at full width, the capsule's 38
///   radius concentric with the 26 pill at a 12 inset). An amount is never
///   cut, an action label never wraps inside the side-by-side capsule, and
///   a title lead is never cut to a stub: when fewer than
///   [minTitleCharacters] of it would show, the stub stacks.
/// - Side by side, the pill is as wide as the widest of [action] and
///   [reserveLabels] (the current phase's labels), so a label that changes
///   in place ("Pay USD 486.00" to "Checking payment") keeps the pill's
///   width and the seam does not move within the phase. An amount stub
///   (offer detail) also keeps a progress ring's room; the checkout dock
///   (a title lead) sizes the pill to its labels alone, its busy progress
///   drawn under the label (PM decision 126 (4)), and gives the title up to
///   two lines before an ellipsis, on iOS and Android alike (PM decisions
///   125 (8) and 129 (13)).
/// - Busy, the label stays centred where it rests and a progress line runs
///   centred under it, inside the pill ([DjlPill.progressBelow]).
/// - In flow ([inFlow], or from 150% text, with the keyboard open, or in a
///   viewport shorter than 480 pt) it sits in the page with no float shadow;
///   otherwise it floats above the home indicator and the Android gesture
///   inset over a fade into the page [ground].
/// - The facts are one button (tap, or the custom action "Show price
///   details", opens the sheet); their chevron points up while the sheet is
///   closed and down while it is [sheetOpen]. The action's label crossfades
///   in 150 ms and the pill keeps its width; the amount never animates.
/// - The [caption] is never cut: side by side it takes a second line when
///   the capsule has the height for it; otherwise the stub stacks and the
///   caption wraps. Its units stay together ("1 passenger", "2 nights",
///   "Jan 8 – 10"): it breaks only at its " · " separators (PM decision 93,
///   [keepUnitsTogether]).
/// - A [footnote] (the Retry-After wait, the pending line, mobile.md 6.10)
///   never changes the layout (PM decision 93): side by side it sits under
///   the capsule, on the page in Secondary; stacked it sits under the
///   action, inside the stub, in [DjlColor.onInkQuiet]. A [WaitLine] with no
///   colour of its own takes the right one ([WaitLineTone]).
/// - In semantics it sorts after the page, facts then action, then the
///   footnote.
class PriceStub extends StatelessWidget {
  const PriceStub({
    required this.lead,
    required this.caption,
    required this.action,
    this.leadIsAmount = true,
    this.onAction,
    this.onOpen,
    this.busy = false,
    this.sheetOpen = false,
    this.inFlow,
    this.ground = DjlColor.paper,
    this.actionKey,
    this.reserveLabels = const [],
    this.footnote,
    super.key,
  });

  /// The amount ("USD 486.00") or, on checkout, what is bought.
  final String lead;
  final String caption;
  final String action;
  final bool leadIsAmount;

  /// Null disables the action (raised Ink, quiet text).
  final VoidCallback? onAction;

  /// Opens the price details sheet; null hides the chevron and the action.
  final VoidCallback? onOpen;
  final bool busy;
  final bool sheetOpen;

  /// Forces the placement; by default it follows [PriceStub.unpinned].
  final bool? inFlow;

  /// The page ground the content fades into under a floating stub.
  final Color ground;
  final Key? actionKey;

  /// The other labels this stub's action takes in place in the current
  /// phase. On checkout (PM decision 74) the pay phase reserves
  /// "Pay USD 486.00" and "Checking payment", the retry phase
  /// "Retry same purchase" and "Checking purchase". The side-by-side pill
  /// is sized for the widest of [action] and these, so within a phase it
  /// keeps its width and the seam never moves; between phases it may move
  /// once. Passing the phase's every label in each of its states gives the
  /// same seam (mobile.md 4.6 and 6.10).
  final Iterable<String> reserveLabels;

  /// The Retry-After wait or the pending line: under the side-by-side
  /// capsule, or under the action inside a stacked stub.
  final Widget? footnote;

  /// The capsule height side by side; the pill inside is 52 at a 12 inset.
  static const height = 76.0;
  static const _inset = 12.0;

  /// The facts keep 6 pt above and below inside the side-by-side capsule.
  static const _factsMargin = 6.0;

  /// The most lines the caption takes side by side.
  static const maxSideCaptionLines = 2;

  /// The most lines a checkout title takes side by side before an
  /// ellipsis (PM decisions 125 (8) and 129 (13)).
  static const maxSideTitleLines = 2;

  /// Whether this stub is the checkout dock: a title lead (what is bought),
  /// whose pill is sized to its labels alone and whose title may take two
  /// lines, on every platform (PM decisions 125 (8) and 129 (13)).
  bool get _dock => !leadIsAmount;

  /// The fewest characters of a title lead the side-by-side facts may show
  /// before an ellipsis; any fewer and the stub stacks so the title reads
  /// whole.
  static const minTitleCharacters = 10;

  /// Whether the stub belongs in the page rather than floating: from 150%
  /// text, with the keyboard open, or in a viewport shorter than 480 pt.
  static bool unpinned(BuildContext context) {
    final media = MediaQuery.of(context);
    // A Scaffold removes the keyboard inset from its body's MediaQuery, so
    // the view's own inset is read as well.
    final keyboard =
        media.viewInsets.bottom > 0 ||
        (View.maybeOf(context)?.viewInsets.bottom ?? 0) > 0;
    return djlUnpins(context) || keyboard || media.size.height < 480;
  }

  /// The margin under a floating stub: above the home indicator on iOS and
  /// above the gesture inset on Android, never over the handle.
  static double bottomMargin(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    final ios = switch (Theme.of(context).platform) {
      TargetPlatform.iOS || TargetPlatform.macOS => true,
      _ => false,
    };
    return ios ? (inset > 0 ? inset - 4 : 10) : inset + 10;
  }

  /// The caption's style on Ink.
  static TextStyle captionStyle(DjlType t) =>
      t.geist(13, 520, height: 1.25, color: DjlColor.onInkQuiet);

  @override
  Widget build(BuildContext context) {
    final flow = inFlow ?? _StubPlacement.flowOf(context) ?? unpinned(context);
    final t = DjlType.of(context);
    final leadStyle = leadIsAmount
        ? t.geist(21, 760, height: 1.1, trackingEm: -.025)
        : t.geist(16.5, 680, height: 1.2, trackingEm: -.01);
    _StubAction pill({bool compact = false}) => _StubAction(
      label: action,
      busy: busy,
      onPressed: onAction,
      actionKey: actionKey,
      compact: compact,
    );
    _Facts facts(int? captionLines, {int titleLines = 1}) => _Facts(
      lead: lead,
      caption: caption,
      leadIsAmount: leadIsAmount,
      leadStyle: leadStyle,
      onOpen: onOpen,
      sheetOpen: sheetOpen,
      captionLines: captionLines,
      titleLines: titleLines,
    );
    final dock = _dock;
    final shadows = flow ? null : DjlShadow.float;
    final footnote = this.footnote;

    Widget stacked() => _StackedStub(
      facts: facts(null),
      pill: pill(),
      shadows: shadows,
      footnote: footnote,
    );

    // Side by side, the footnote sits under the capsule, aligned with the
    // facts, on the page ground.
    Widget sideBySide(Widget capsule) => footnote == null
        ? capsule
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              capsule,
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(22, 8, 16, 0),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: WaitLineTone(color: t.secondary, child: footnote),
                ),
              ),
            ],
          );

    final stub = djlStacks(context)
        ? stacked()
        : LayoutBuilder(
            builder: (context, constraints) {
              final scaler = MediaQuery.textScalerOf(context);
              double width(String text, TextStyle style) {
                final painter = TextPainter(
                  text: TextSpan(text: trCopy(context, text), style: style),
                  textDirection: TextDirection.ltr,
                  textScaler: scaler,
                  maxLines: 1,
                )..layout();
                final w = painter.width;
                painter.dispose();
                return w;
              }

              // The action's pill is sized for the widest label it can take
              // here, so a label change or busy keeps the pill's width and
              // the seam never moves. Busy draws its progress under the
              // label; an amount stub keeps the ring's room as well, the
              // checkout dock does not, on either platform (PM decisions
              // 125 (8), 126 (4) and 129 (13)).
              var label = width(action, t.button);
              for (final other in reserveLabels) {
                final w = width(other, t.button);
                if (w > label) label = w;
              }
              final ring = dock ? 0.0 : TravelIcons.glyphSize(context, 16) + 8;
              // 20 is the pill's two 10 pt margins; one point of slack keeps
              // a label at its exact width from wrapping.
              final needed = (label + 20 + ring).ceilToDouble() + 1;
              final widest = constraints.maxWidth * .62;
              // An action that would wrap inside the 76 pt capsule stacks
              // instead, at full width.
              if (needed > widest) return stacked();
              final actionWidth = needed < 120 ? 120.0 : needed;
              final seam = constraints.maxWidth - actionWidth - _inset * 2;
              // The facts keep their padding (22 + 10) and, when they open
              // the sheet, the chevron and its gap.
              final chevron = onOpen == null
                  ? 0.0
                  : TravelIcons.glyphSize(context, 16) + 6;
              final room = seam - 22 - 10 - chevron;
              // The caption is never cut: it takes a second line when the
              // capsule has the height for it, and the stub stacks when it
              // has not ("Round trip · 1 passenger" beside the action). It
              // sits under the lead and its chevron, so it is measured at
              // the facts' whole width, where it is drawn (PM decision
              // 129 (13)).
              final captionStyle = PriceStub.captionStyle(t);
              final captionLines = _lines(
                keepUnitsTogether(caption),
                captionStyle,
                scaler,
                seam - 22 - 10,
              );
              double lineOf(TextStyle style) =>
                  scaler.scale(style.fontSize!) * style.height!;
              bool fitsHeight(int titleLines) =>
                  titleLines * lineOf(leadStyle) +
                      3 +
                      captionLines * lineOf(captionStyle) <=
                  height - _factsMargin * 2;
              // The dock's title takes a second line before an ellipsis
              // when the capsule has the height for it and no word of it
              // is wider than the line (a word is never split).
              var titleLines = 1;
              if (dock &&
                  _lines(lead, leadStyle, scaler, room) > 1 &&
                  fitsHeight(maxSideTitleLines) &&
                  WordFit.fits(lead, leadStyle, room, scaler: scaler)) {
                titleLines = maxSideTitleLines;
              }
              // An amount must fit whole; a title may lose its end to an
              // ellipsis, never all but a stub of it.
              if (leadIsAmount
                  ? width(lead, leadStyle) > room
                  : titleLines == 1 &&
                        _shown(lead, leadStyle, scaler, room) <
                            math.min(minTitleCharacters, lead.length)) {
                return stacked();
              }
              if (captionLines > maxSideCaptionLines ||
                  !fitsHeight(titleLines)) {
                return stacked();
              }
              return sideBySide(
                Container(
                  height: height,
                  decoration: ShapeDecoration(
                    color: DjlColor.ink,
                    // The notches centre on the 2 pt perforation after the
                    // facts.
                    shape: TicketBorder(notchX: seam + 1),
                    shadows: shadows,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: seam,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            22,
                            0,
                            10,
                            0,
                          ),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: facts(captionLines, titleLines: titleLines),
                          ),
                        ),
                      ),
                      const SizedBox(
                        width: 2,
                        height: 46,
                        child: Perforation(vertical: true),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: _inset - 1,
                          ),
                          child: pill(compact: dock),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
    final placed = Semantics(
      container: true,
      sortKey: const OrdinalSortKey(1000),
      explicitChildNodes: true,
      child: Padding(
        padding: flow
            ? EdgeInsets.zero
            : EdgeInsets.fromLTRB(10, 0, 10, bottomMargin(context)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: stub,
        ),
      ),
    );
    if (flow) return placed;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: -28,
          bottom: 0,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    ground.withValues(alpha: 0),
                    ground.withValues(alpha: .94),
                    ground,
                  ],
                  stops: const [0, .42, 1],
                ),
              ),
            ),
          ),
        ),
        placed,
      ],
    );
  }
}

/// How many lines [text] takes set in [style] at [width].
int _lines(String text, TextStyle style, TextScaler scaler, double width) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout(maxWidth: math.max(1, width));
  final lines = painter.computeLineMetrics().length;
  painter.dispose();
  return lines;
}

/// How many characters of [text], set in [style] on one line [room] points
/// wide, show before the engine's ellipsis: all of them when it fits. It is
/// laid out as the facts draw it (one line, cut with "…"), and the
/// characters the engine draws are counted, so the stub stacks whenever the
/// drawn title would show fewer than [PriceStub.minTitleCharacters]. A
/// space left before the ellipsis is not counted ("Creekside …" shows
/// nine).
int _shown(String text, TextStyle style, TextScaler scaler, double room) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
    ellipsis: '\u2026',
  )..layout(maxWidth: math.max(1, room));
  try {
    if (!painter.didExceedMaxLines) return text.length;
    var drawn = 0;
    while (drawn < text.length) {
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: drawn, extentOffset: drawn + 1),
      );
      if (boxes.isEmpty || boxes.first.right - boxes.first.left < .01) break;
      drawn++;
    }
    return text.substring(0, drawn).trimRight().length;
  } finally {
    painter.dispose();
  }
}

class _StackedStub extends StatelessWidget {
  const _StackedStub({
    required this.facts,
    required this.pill,
    required this.shadows,
    this.footnote,
  });

  final Widget facts;
  final Widget pill;
  final List<BoxShadow>? shadows;
  final Widget? footnote;

  @override
  Widget build(BuildContext context) {
    final footnote = this.footnote;
    // The perforation's y is measured after layout so the notches sit
    // exactly on it at every text size.
    return _NotchedColumn(
      shadows: shadows,
      facts: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(22, 16, 16, 16),
        child: Align(alignment: AlignmentDirectional.centerStart, child: facts),
      ),
      pill: Padding(
        padding: EdgeInsets.fromLTRB(12, 16, 12, footnote == null ? 12 : 10),
        child: pill,
      ),
      footnote: footnote == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(22, 0, 16, 14),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: WaitLineTone(
                  color: DjlColor.onInkQuiet,
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(color: DjlColor.onInkQuiet),
                    child: IconTheme.merge(
                      data: const IconThemeData(color: DjlColor.onInkQuiet),
                      child: footnote,
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Lays out the facts over the action and cuts the notches at the seam
/// between them.
class _NotchedColumn extends StatefulWidget {
  const _NotchedColumn({
    required this.facts,
    required this.pill,
    required this.shadows,
    this.footnote,
  });

  final Widget facts;
  final Widget pill;
  final List<BoxShadow>? shadows;
  final Widget? footnote;

  @override
  State<_NotchedColumn> createState() => _NotchedColumnState();
}

class _NotchedColumnState extends State<_NotchedColumn> {
  double? _seam;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: DjlColor.ink,
      // Concentric: the 52 pt pill (radius 26) sits at a 12 inset.
      shape: TicketBorder(radius: DjlRadius.priceStub, notchY: _seam),
      shadows: widget.shadows,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SizeReporter(
          onHeight: (height) {
            if (_seam != height) setState(() => _seam = height);
          },
          child: widget.facts,
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: SizedBox(height: 2, child: Perforation()),
        ),
        widget.pill,
        ?widget.footnote,
      ],
    ),
  );
}

/// Reports its child's height after layout (once per change).
class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onHeight, super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSizeReporter renderObject,
  ) => renderObject.onHeight = onHeight;
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height + 1;
    if (_last == height) return;
    _last = height;
    SchedulerBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}

class _Facts extends StatelessWidget {
  const _Facts({
    required this.lead,
    required this.caption,
    required this.leadIsAmount,
    required this.leadStyle,
    required this.onOpen,
    required this.sheetOpen,
    this.captionLines,
    this.titleLines = 1,
  });

  final String lead;
  final String caption;
  final bool leadIsAmount;
  final TextStyle leadStyle;
  final VoidCallback? onOpen;
  final bool sheetOpen;

  /// The caption's lines side by side; null (stacked) lets it wrap freely.
  final int? captionLines;

  /// The most lines a title lead takes side by side before an ellipsis.
  final int titleLines;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final stacked = djlStacks(context);
    final open = onOpen;
    void show() {
      TravelFeedback.lightImpact();
      open!();
    }

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: leadIsAmount
                  ? Amount(lead, onInk: true, figure: leadStyle)
                  : stacked
                  // Stacked, the title wraps between words; a word wider
                  // than the stub is set smaller rather than broken (PM
                  // decision 124).
                  ? FitText(
                      trCopy(context, lead),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: leadStyle.copyWith(color: DjlColor.onInk),
                    )
                  : Text(
                      trCopy(context, lead),
                      maxLines: titleLines,
                      overflow: TextOverflow.ellipsis,
                      style: leadStyle.copyWith(color: DjlColor.onInk),
                    ),
            ),
            if (open != null) ...[
              const SizedBox(width: 6),
              TravelIcon(
                sheetOpen ? TravelIcons.chevronDown : TravelIcons.chevronUp,
                size: 16,
                color: DjlColor.onInkQuiet,
                strokeWidth: 2,
                scaleWithText: true,
              ),
            ],
          ],
        ),
        const SizedBox(height: 3),
        // Read whole in the facts' label above.
        KeptText(
          trCopy(context, caption),
          maxLines: stacked ? null : captionLines,
          style: PriceStub.captionStyle(t),
        ),
      ],
    );
    return Semantics(
      container: true,
      button: open != null,
      label: trCopy(context, '$lead, $caption'),
      excludeSemantics: true,
      onTap: open == null ? null : show,
      customSemanticsActions: open == null
          ? null
          : {const CustomSemanticsAction(label: showPriceDetailsLabel): show},
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: open == null ? null : show,
        child: ConstrainedBox(
          // 44 pt on iOS, 48 dp on Android.
          constraints: BoxConstraints(minHeight: DjlSpace.target(context)),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            heightFactor: 1,
            child: body,
          ),
        ),
      ),
    );
  }
}

class _StubAction extends StatelessWidget {
  const _StubAction({
    required this.label,
    required this.busy,
    required this.onPressed,
    this.actionKey,
    this.compact = false,
  });

  final String label;
  final bool busy;
  final VoidCallback? onPressed;
  final Key? actionKey;

  /// The checkout dock's pill, sized to its labels alone: no ring slot in
  /// its margins.
  final bool compact;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: DjlMotion.of(context, DjlMotion.fast),
    switchInCurve: DjlMotion.ease,
    switchOutCurve: DjlMotion.exitEase,
    // The label fading out is only drawn: it takes no taps and is not read,
    // so while "Pay USD 486.00" gives way to "Checking payment" no live Pay
    // remains anywhere (PM decision 129 (13)). Each child keeps one wrapper,
    // keyed as it is, so nothing is rebuilt as it moves to the back.
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.center,
      children: [
        for (final child in previous) _settled(child, live: false),
        if (current != null) _settled(current, live: true),
      ],
    ),
    child: SizedBox(
      key: ValueKey(label),
      width: double.infinity,
      child: DjlPill(
        label,
        key: actionKey,
        tone: PillTone.lemon,
        large: true,
        expand: true,
        busy: busy,
        onPressed: onPressed,
        // "Checking payment" stays centred, its progress centred under it
        // (PM decision 125 (8)).
        progressBelow: (color) => BusyLine(color: color),
        dropRingSlot: compact,
      ),
    ),
  );
}

/// [child] of the stub's action switcher, live (the current label) or only
/// drawn (a label fading out).
Widget _settled(Widget child, {required bool live}) => IgnorePointer(
  key: child.key,
  ignoring: !live,
  child: ExcludeSemantics(excluding: !live, child: child),
);

/// The price stub pill's progress while busy ("Checking payment",
/// "Checking purchase"): a short rounded line centred under the label, a
/// segment in the label's colour (Ink on Lemon, far above the 3:1 a
/// graphic needs) gliding to and fro across a faint track of the same
/// colour, always whole and in view. It grows with the text, capped at
/// 1.5x like a glyph. Under reduced motion the segment holds still over
/// three quarters of the track, as [BusyRing] does.
class BusyLine extends StatefulWidget {
  const BusyLine({required this.color, super.key});

  final Color color;

  /// The track's length and thickness at 100% text.
  static const length = 32.0;
  static const thickness = 3.0;

  /// The share of the track the still segment covers under reduced motion.
  static const stillValue = .75;

  /// The moving segment's share of the track.
  static const segment = .4;

  /// The track's opacity of [color].
  static const trackAlpha = .22;

  /// One pass of the segment across the track.
  static const period = Duration(milliseconds: 700);

  /// Where the segment lies on the track, as shares of its length, at
  /// [phase] of a pass (0 at the start edge, 1 at the end edge); null is
  /// the still segment of reduced motion.
  static (double, double) segmentAt(double? phase) {
    if (phase == null) return (0, stillValue);
    final start = Curves.easeInOut.transform(phase.clamp(0, 1)) * (1 - segment);
    return (start, start + segment);
  }

  @override
  State<BusyLine> createState() => _BusyLineState();
}

class _BusyLineState extends State<BusyLine>
    with SingleTickerProviderStateMixin {
  late final _sweep = AnimationController(
    vsync: this,
    duration: BusyLine.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (DjlMotion.reduced(context)) {
      _sweep.stop();
    } else if (!_sweep.isAnimating) {
      unawaited(_sweep.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = DjlMotion.reduced(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: TravelIcons.glyphSize(context, BusyLine.length),
        height: TravelIcons.glyphSize(context, BusyLine.thickness),
        child: CustomPaint(
          painter: _BusyLinePainter(
            color: widget.color,
            sweep: still ? null : _sweep,
          ),
        ),
      ),
    );
  }
}

class _BusyLinePainter extends CustomPainter {
  _BusyLinePainter({required this.color, this.sweep}) : super(repaint: sweep);

  final Color color;

  /// The running sweep; null draws the still segment.
  final Animation<double>? sweep;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    final track = Paint()
      ..color = color.withValues(alpha: color.a * BusyLine.trackAlpha);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, radius),
      track,
    );
    final (start, end) = BusyLine.segmentAt(sweep?.value);
    final fill = Paint()..color = color;
    canvas.drawRRect(
      RRect.fromLTRBR(
        start * size.width,
        0,
        end * size.width,
        size.height,
        radius,
      ),
      fill,
    );
  }

  @override
  bool shouldRepaint(_BusyLinePainter old) =>
      old.color != color || old.sweep != sweep;
}

/// Places a [PriceStub] for a page: floating over the content, which gets
/// bottom padding equal to the stub's height plus 16 pt plus the bottom
/// inset (so the last row and a focused field scroll above it), or, when the
/// stub belongs in the page, handed to the content as its last item.
///
/// [builder] receives the widget to put at the end of the scroll content:
/// a spacer as tall as the floating stub, or the stub itself.
///
/// It follows the keyboard even inside a [Scaffold] body (which hides the
/// keyboard inset from its MediaQuery): when the keyboard opens the stub
/// moves into the page, and back when it closes. The page [builder] builds
/// keeps its place in the tree through that move, so a focused field keeps
/// its focus, its text and the scroll position; the stub keeps its own
/// state too.
class PriceStubLayout extends StatefulWidget {
  const PriceStubLayout({required this.stub, required this.builder, super.key});

  final PriceStub stub;
  final Widget Function(BuildContext context, Widget footer) builder;

  @override
  State<PriceStubLayout> createState() => _PriceStubLayoutState();
}

class _PriceStubLayoutState extends State<PriceStubLayout>
    with WidgetsBindingObserver {
  double _height = PriceStub.height;
  final _bodyKey = GlobalKey(debugLabel: 'price stub page');
  final _stubKey = GlobalKey(debugLabel: 'price stub');
  bool? _flow;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The keyboard opening or closing changes the view's insets, which a
  /// Scaffold body does not see through its MediaQuery.
  @override
  void didChangeMetrics() {
    if (!mounted || widget.stub.inFlow != null) return;
    if (PriceStub.unpinned(context) != _flow) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final flow = widget.stub.inFlow ?? PriceStub.unpinned(context);
    _flow = flow;
    final stub = KeyedSubtree(
      key: _stubKey,
      child: _StubPlacement(flow: flow, child: widget.stub),
    );
    final reserve = _height + DjlSpace.md + PriceStub.bottomMargin(context);
    final footer = flow
        ? Padding(
            padding: const EdgeInsets.only(top: DjlSpace.lg),
            child: stub,
          )
        : SizedBox(height: reserve);
    // One shape in both placements, so the page keeps its elements (focus,
    // text, scroll) when the stub moves in or out.
    return Stack(
      children: [
        Positioned.fill(
          child: KeyedSubtree(
            key: _bodyKey,
            child: widget.builder(context, footer),
          ),
        ),
        if (!flow)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _SizeReporter(
              onHeight: (height) {
                // Reported after the frame: the page may have gone since.
                if (!mounted) return;
                final stub = height - 1 - PriceStub.bottomMargin(context);
                if (stub != _height) setState(() => _height = stub);
              },
              child: stub,
            ),
          ),
      ],
    );
  }
}

/// Tells a [PriceStub] where [PriceStubLayout] placed it, so the stub
/// follows the layout's decision (and rebuilds when it changes) without
/// reading the keyboard itself.
class _StubPlacement extends InheritedWidget {
  const _StubPlacement({required this.flow, required super.child});

  final bool flow;

  static bool? flowOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_StubPlacement>()?.flow;

  @override
  bool updateShouldNotify(_StubPlacement oldWidget) => flow != oldWidget.flow;
}

/// The sheet the price stub opens: "Price details", the ledger rows, the
/// binding total under the double rule, the tier in force, and the stub as
/// its foot. Closing it returns focus to the stub's facts.
///
/// Below 150% text the stub stays pinned at the foot; from 150% it joins
/// the end of the sheet's scroll, after the ledger and the total, so the
/// money rows are never hidden behind it (PM decision 100).
///
/// The pinned stub rests exactly where the page's floating stub rests, so
/// opening and closing the sheet never moves it up or down (PM decision 125
/// (8)): its foot sits [PriceStub.bottomMargin] above the screen's bottom,
/// the stub's own [footInset] included.
class PriceDetailsSheet extends StatelessWidget {
  const PriceDetailsSheet({
    required this.rows,
    required this.total,
    this.title = 'Price details',
    this.tier,
    this.stub,
    super.key,
  });

  final String title;

  /// [LedgerRow]s, top to bottom.
  final List<Widget> rows;

  /// The [LedgerTotal].
  final Widget total;

  /// The [TierBlock] in force, if any.
  final Widget? tier;

  /// The foot: a [PriceStub] inset [footInset] from the sheet's sides and
  /// from the bottom of its safe area.
  final Widget? stub;

  /// The inset the [stub] passed as the foot keeps on its sides and under
  /// it (both callers wrap it in `EdgeInsets.fromLTRB(10, 0, 10, 10)`), the
  /// floating stub's side margin.
  static const footInset = 10.0;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final stub = this.stub;
    final unpinned = stub != null && djlUnpins(context);
    final pinned = stub != null && !unpinned;
    // The pinned foot sits where the page's floating stub sits: its own
    // inset and this gap make [PriceStub.bottomMargin] above the screen's
    // bottom (above the home indicator on iOS, the gesture inset on
    // Android), in place of the safe area's bottom inset.
    final footGap = math.max(0.0, PriceStub.bottomMargin(context) - footInset);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: DjlColor.paper,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(DjlRadius.ticket),
        ),
      ),
      child: SafeArea(
        top: false,
        bottom: !pinned,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Center(
              child: Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(
                  color: djlHairline(context),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        DjlSpace.gutter,
                        18,
                        DjlSpace.gutter,
                        DjlSpace.md,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            header: true,
                            namesRoute: true,
                            child: FitText.title(
                              trCopy(context, title),
                              style: t.title2,
                            ),
                          ),
                          const SizedBox(height: DjlSpace.xs),
                          ...rows,
                          total,
                          if (tier != null) ...[
                            const SizedBox(height: 18),
                            tier!,
                          ],
                        ],
                      ),
                    ),
                    // From 150% text the stub is the scroll's last part.
                    if (unpinned) stub,
                  ],
                ),
              ),
            ),
            if (pinned)
              // Held where it rests while the sheet slides in or out (and
              // while it is dragged down), so a money stub always shows:
              // it covers the page's stub, which rests at the same place,
              // from the sheet's first frame, and leaves only with the
              // sheet's last (PM decision 132 (20)).
              _HeldAtRest(
                restBottom: MediaQuery.sizeOf(context).height,
                child: Padding(
                  padding: EdgeInsets.only(bottom: footGap),
                  child: stub,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Draws [child] no lower than where it rests: its bottom at [restBottom]
/// (the screen's bottom, where the sheet's foot rests). While the sheet
/// is below its resting place (sliding in or out, dragged down), the child
/// is drawn, and hit, where it rests; at rest it is drawn as laid out.
class _HeldAtRest extends SingleChildRenderObjectWidget {
  const _HeldAtRest({required this.restBottom, required super.child});

  final double restBottom;

  @override
  _RenderHeldAtRest createRenderObject(BuildContext context) =>
      _RenderHeldAtRest(restBottom);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderHeldAtRest renderObject,
  ) => renderObject.restBottom = restBottom;
}

class _RenderHeldAtRest extends RenderProxyBox {
  _RenderHeldAtRest(this._restBottom);

  double get restBottom => _restBottom;
  double _restBottom;
  set restBottom(double value) {
    if (value == _restBottom) return;
    _restBottom = value;
    markNeedsPaint();
  }

  /// How far up the child is drawn: how far below its resting place the
  /// sheet has put it (0 at rest).
  double get _lift {
    if (!attached || !hasSize) return 0;
    final bottom = localToGlobal(Offset(0, size.height)).dy;
    return math.max(0, bottom - restBottom);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    context.paintChild(child, offset - Offset(0, _lift));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    final lift = _lift;
    return result.addWithPaintOffset(
      offset: Offset(0, -lift),
      position: position,
      hitTest: (result, position) => child.hitTest(result, position: position),
    );
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    // The child may be drawn above this box's own bounds while lifted.
    final lift = _lift;
    if (lift == 0) return super.hitTest(result, position: position);
    if (position.dy < -lift ||
        position.dy > size.height ||
        position.dx < 0 ||
        position.dx > size.width) {
      return false;
    }
    if (hitTestChildren(result, position: position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final lift = _lift;
    if (lift != 0) transform.translateByDouble(0, -lift, 0, 1);
  }
}

/// Opens [sheet] as the price details sheet: an iOS sheet with a grabber, a
/// Material modal bottom sheet with predictive Back on Android (its preview
/// included, PM decision 105). Large text opens it at full height.
Future<void> showPriceDetailsSheet(BuildContext context, Widget sheet) {
  return showDjlModalSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: DjlColor.ink.withValues(alpha: .32),
    builder: (_) => sheet,
  );
}
