/// The ledger: trip stubs with their date gutter and the Ink refund tracker.
/// The receipt itself is composed by the trips feature
/// (lib/features/trips receipt_page.dart and receipt_parts.dart).
library;

import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/travel_icons.dart';
import 'documents.dart';
import 'glyph.dart';
import 'layout.dart';
import 'money.dart';
import 'pressable.dart';
import 'route.dart';
import 'tokens.dart';
import 'type.dart';

/// The trip's date beside its stub (mobile.md 6.12): the month, the day
/// (25 / 780, tabular) and the weekday; the next trip's day sits on the
/// screen's one Lemon disc, which grows with the text size. A cancelled
/// trip's date is struck.
class DateGutter extends StatelessWidget {
  const DateGutter({
    required this.weekday,
    required this.day,
    required this.month,
    this.next = false,
    this.struck = false,
    super.key,
  });

  final String weekday;
  final String day;
  final String month;
  final bool next;
  final bool struck;

  /// The disc's diameter: it holds the day with 9.5 pt around it at any text
  /// size (44 pt at 100%).
  static double discOf(BuildContext context) =>
      math.max(44.0, MediaQuery.textScalerOf(context).scale(25) + 19);

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final deco = struck ? TextDecoration.lineThrough : null;
    final disc = discOf(context);
    final quiet = t
        .geist(13, 600, height: 1.25, color: t.secondary)
        .copyWith(decoration: deco);
    return ExcludeSemantics(
      child: SizedBox(
        width: math.max(56.0, disc + 8),
        child: Column(
          children: [
            Text(trCopy(context, month), style: quiet, maxLines: 1),
            const SizedBox(height: 4),
            Container(
              width: disc,
              height: disc,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: next ? DjlColor.lemon : Colors.transparent,
              ),
              alignment: Alignment.center,
              child: Text(
                trCopy(context, day),
                maxLines: 1,
                style: t
                    .geist(25, 780, height: 1, trackingEm: -.03)
                    .copyWith(decoration: deco),
              ),
            ),
            const SizedBox(height: 4),
            Text(trCopy(context, weekday), style: quiet, maxLines: 1),
          ],
        ),
      ),
    );
  }
}

/// The route row of a trip stub: two big anchors (dates such as "Jan 8" and
/// "Jan 10" at 21 / 760, or [codes] such as "YYZ" and "BZE" at 24 / 760)
/// joined by the route line with the span on its capsule. The card's own
/// label already says all of it, so the row is excluded from semantics.
/// From 130% text, or in a narrow column, the anchors stack with the span
/// between them; [struck] strikes them on a cancelled trip.
class TripRoute extends StatelessWidget {
  const TripRoute({
    required this.from,
    required this.to,
    required this.span,
    this.codes = false,
    this.struck = false,
    super.key,
  });

  final String from;
  final String to;
  final String span;
  final bool codes;
  final bool struck;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style =
        (codes
                ? t.geist(24, 760, height: 1.1, trackingEm: -.02)
                : t.geist(21, 760, height: 1.15, trackingEm: -.025))
            .copyWith(
              color: struck ? t.secondary : DjlColor.ink,
              decoration: struck ? TextDecoration.lineThrough : null,
            );
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (djlStacks(context) || constraints.maxWidth < 220) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(trCopy(context, from), style: style),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 12,
                        child: Center(
                          child: Container(
                            width: 1.4,
                            height: 20,
                            color: DjlColor.control,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(child: RouteTag(span, muted: struck)),
                    ],
                  ),
                ),
                Text(trCopy(context, to), style: style),
              ],
            );
          }
          // The line is as tall as the span's capsule at the reader's text
          // size, so the capsule is never clipped (PM decision 109).
          final scaler = MediaQuery.textScalerOf(context);
          final tagStyle = RouteTag.textStyle(t);
          final tag =
              scaler.scale(tagStyle.fontSize!) * tagStyle.height! +
              RouteTag.padding.vertical +
              2;
          return Row(
            children: [
              Text(trCopy(context, from), style: style),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: RouteLine(
                    height: math.max(28, tag),
                    middle: RouteTag(span, muted: struck),
                  ),
                ),
              ),
              Text(trCopy(context, to), style: style),
            ],
          );
        },
      ),
    );
  }
}

/// One trip in My Trips (mobile.md 6.12): the date gutter beside a white
/// stub card (24 radius): the kind glyph and title, the [route] row with its
/// big anchors, a [detail] meta line (flights and cars), the status pills in
/// words, and the money stub at an 8 inset (16 radius, concentric) with its
/// [meta] and the [total] at 17 / 700. States: next (Lemon disc), upcoming,
/// past, cancelled (struck anchors, secondary ink). From 175% text the
/// gutter becomes a dated line above the stub so the stub keeps the full
/// width. The title never breaks inside a word: when a word would not fit
/// beside the kind glyph, the glyph moves above it (PM decision 75). The
/// whole row is one button.
///
/// A trip without dates ("Other bookings") passes no [gutter] and no
/// [datedLine]: the stub keeps the column the dated stubs use, with the
/// gutter's width left empty, so every stub in the list lines up.
class TripStubCard extends StatelessWidget {
  const TripStubCard({
    required this.title,
    required this.status,
    required this.semanticLabel,
    this.detail,
    this.route,
    this.meta,
    this.icon = TravelIcons.receipt,
    this.total,
    this.cancelled = false,
    this.onTap,
    this.gutter,
    this.datedLine,
    super.key,
  });

  /// The trip's date beside the stub; null for a trip without dates.
  final DateGutter? gutter;

  /// The gutter as one line ("Fri, Jan 8") for very large text; null for a
  /// trip without dates.
  final String? datedLine;

  /// The width a [DateGutter] takes at the reader's text size: the space a
  /// dateless stub leaves empty so it lines up with dated ones.
  static double gutterWidth(BuildContext context) =>
      math.max(56.0, DateGutter.discOf(context) + 8);
  final TravelIconData icon;
  final String title;

  /// A meta line under the route ("Depart 08:10 · Nonstop · Economy").
  final String? detail;

  /// The route row, usually a [TripRoute].
  final Widget? route;
  final Widget status;

  /// What the money stub says beside the total ("Toronto · Lake View King",
  /// "Trip total").
  final String? meta;
  final String? total;
  final bool cancelled;
  final String semanticLabel;
  final VoidCallback? onTap;

  /// The money stub's inset in the card, so its radius is concentric.
  static const _stubInset = 8.0;

  /// The kind glyph's size at 100% text and its gap to the title.
  static const _glyph = 20.0;
  static const _glyphGap = 10.0;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final huge = djlTextScale(context) >= 1.75;
    final strike = cancelled ? TextDecoration.lineThrough : null;
    final titleStyle = t.geist(
      17,
      680,
      height: 1.25,
      color: cancelled ? t.secondary : DjlColor.ink,
    );
    final glyphColor = cancelled ? t.secondary : DjlColor.ink;
    // The kind glyph leads the title while every word of the title fits
    // beside it; otherwise it moves above, as iOS rows do at accessibility
    // sizes, and the title takes the full width (PM decision 75).
    final titleRow = LayoutBuilder(
      builder: (context, constraints) {
        final glyph = TravelIcons.glyphSize(context, _glyph);
        final beside = WordFit.fits(
          title,
          WordFit.resolve(context, titleStyle),
          constraints.maxWidth - glyph - _glyphGap,
          scaler: MediaQuery.textScalerOf(context),
          textDirection: Directionality.of(context),
        );
        if (beside) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LineGlyph(
                icon,
                size: _glyph,
                line: titleStyle,
                color: glyphColor,
                strokeWidth: TravelIcons.restStroke,
              ),
              const SizedBox(width: _glyphGap),
              Expanded(
                child: DocumentTitle(trCopy(context, title), style: titleStyle),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TravelIcon(
              icon,
              size: _glyph,
              color: glyphColor,
              strokeWidth: TravelIcons.restStroke,
              scaleWithText: true,
            ),
            const SizedBox(height: 6),
            DocumentTitle(trCopy(context, title), style: titleStyle),
          ],
        );
      },
    );
    final head = Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          titleRow,
          if (route != null) ...[const SizedBox(height: 10), route!],
          if (detail != null) ...[
            const SizedBox(height: 6),
            // Units kept together, as on every stub line (PM decision 93);
            // the card reads its own sentence.
            KeptText(
              trCopy(context, detail!),
              style: t
                  .geist(14.5, 500, color: t.secondary)
                  .copyWith(decoration: strike),
            ),
          ],
          const SizedBox(height: 10),
          status,
        ],
      ),
    );
    final metaText = meta == null
        ? null
        : KeptText(
            trCopy(context, meta!),
            style: t.geist(14.5, 480, height: 1.35, color: t.secondary),
          );
    final amount = total == null ? null : Amount(total!, figure: t.figS);
    // The total sits at the stub's end on every card, as a ledger; the meta
    // wraps beside it. From 130% text the total drops under the meta.
    final money = metaText == null && amount == null
        ? null
        : DjlStub(
            radius: DjlRadius.card - _stubInset,
            padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
            child: djlStacks(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [?metaText, ?amount],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: metaText ?? const SizedBox()),
                      if (amount != null) ...[
                        const SizedBox(width: 12),
                        amount,
                      ],
                    ],
                  ),
          );
    final stub = DjlDocument(
      radius: DjlRadius.card,
      padding: const EdgeInsets.all(_stubInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          head,
          SizedBox(height: money == null ? 10 : 12),
          ?money,
        ],
      ),
    );
    final gutter = this.gutter;
    final datedLine = this.datedLine;
    final Widget row;
    if (huge) {
      row = datedLine == null
          ? stub
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (gutter?.next ?? false) ...[
                      Container(
                        width: TravelIcons.glyphSize(context, 12),
                        height: TravelIcons.glyphSize(context, 12),
                        decoration: const BoxDecoration(
                          color: DjlColor.lemon,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        trCopy(context, datedLine),
                        style: t.geist(15, 650).copyWith(decoration: strike),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                stub,
              ],
            );
    } else {
      row = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          gutter ?? SizedBox(width: gutterWidth(context)),
          const SizedBox(width: 8),
          Expanded(child: stub),
        ],
      );
    }
    return Pressable.card(
      onTap: onTap,
      semanticLabel: trCopy(context, semanticLabel),
      borderRadius: BorderRadius.circular(DjlRadius.card),
      child: row,
    );
  }
}

/// Where a cancelled booking's refund stands, from the server's state only.
enum RefundStage {
  /// The booking is cancelled and the server reports no refund state yet.
  cancelled,

  /// `refundStatus` is `pending`.
  pending,

  /// `refundStatus` is `settled`.
  settled,
}

/// The refund on a cancelled receipt (mobile.md 6.13): an Ink panel, the
/// receipt's only Ink surface, above the Cancellation document.
///
/// - Three steps from the server's state only, in the app's own words:
///   "Booking cancelled", "Refund pending", "Refund settled" ([steps]). No
///   dates and no estimates.
/// - Reached steps read white, later ones 74% white; the current step's dot
///   is Lemon, later dots are hollow at 30% white, earlier ones are filled
///   white and the rail between them fills white. Each rail runs from one
///   marker to the next with a [railGap] on either side, so the steps read
///   as one connected line at every text size.
/// - Settled fills every step, puts a Lemon check on the last and shows a
///   mint "Refund settled" pill. The check and the pill wait for the fill to
///   arrive: the pill then fades in (200 ms); it is there at once on first
///   render and under reduced motion.
/// - The pill's row keeps one height in every stage (PM decision 103): it
///   is reserved, empty, before the refund settles, so settling only swaps
///   what the row shows and nothing in or under the tracker moves.
/// - "Refunded" with its amount only when [refundedMinor] is above zero,
///   unless [refundedRoom] is given: the row is then there in every stage,
///   reading the server's amount (USD 0.00 until the refund settles, as on
///   the web receipt), and keeps the room of [refundedRoom], the largest
///   amount it can come to read, so settling only changes the figure and
///   nothing in or under the tracker moves (PM decision 120).
/// - The fill runs once, in 240 ms on the state curve, when the stage
///   changes while the page is visible; never on first render, and
///   instantly under reduced motion or on a page another route covers.
/// - The status is one polite live region read as the reached steps and the
///   refunded amount; [action] stays its own button after it.
/// - While the booking's cancellation is still on its way ([cancelled]
///   false: the server's `cancellation_pending`, with the refund reserved),
///   the first step reads "Cancellation requested" ([requestedStep]) and is
///   the current step, whatever the refund's state; "Booking cancelled" is
///   reached only once the booking is cancelled, and the refund steps follow
///   it (PM decision 134 (1), FAM-1). Once shown that way, the first step
///   keeps the room of the taller of its two readings, so the later change
///   only swaps glyphs and words (PM decision 120).
class RefundTracker extends StatefulWidget {
  const RefundTracker({
    required this.stage,
    this.refundedMinor = 0,
    this.refunded,
    this.refundedRoom,
    this.steps = defaultSteps,
    this.refundedLabel = 'Refunded',
    this.action,
    this.cancelled = true,
    super.key,
  });

  /// The steps in the app's own words: the receipt's cancelled status and
  /// its refund lines (lib/features/trips receipt_page.dart). The first is
  /// reached only once the booking is cancelled; before that it reads
  /// [requestedStep].
  static const defaultSteps = [
    'Booking cancelled',
    'Refund pending',
    'Refund settled',
  ];

  /// The first step while the booking's cancellation is on its way
  /// (`cancellation_pending`), in place of "Booking cancelled".
  static const requestedStep = 'Cancellation requested';

  /// The steps as drawn: [steps], their first reading [requestedStep] until
  /// the booking is [cancelled].
  static List<String> stepsFor(List<String> steps, {required bool cancelled}) =>
      cancelled || steps.isEmpty ? steps : [requestedStep, ...steps.skip(1)];

  /// The index of the current step: the [stage]'s, or the first while the
  /// booking is not yet [cancelled].
  static int currentIndex(RefundStage stage, {required bool cancelled}) =>
      cancelled ? stage.index : 0;

  /// The space between a rail's end and the marker it joins.
  static const railGap = 2.0;

  /// The row of the "Refund settled" pill, one height in every stage.
  static const pillRowKey = ValueKey('refund-pill-row');

  /// The stage for a trip's `details['refundStatus']` as the server sends
  /// it: `pending`, `settled`, or nothing yet.
  static RefundStage stageOf(Object? refundStatus) => switch (refundStatus) {
    'pending' => RefundStage.pending,
    'settled' => RefundStage.settled,
    _ => RefundStage.cancelled,
  };

  final RefundStage stage;

  /// The trip's `refundedMinor`; the refunded line shows only above zero.
  final int refundedMinor;

  /// [refundedMinor] formatted by the screen ("USD 461.00").
  final String? refunded;

  /// The largest amount the refunded row can come to read, formatted by the
  /// screen (the trip's accepted total): given, the row shows from the
  /// first stage and keeps this amount's room.
  final String? refundedRoom;

  /// "Booking cancelled", "Refund pending", "Refund settled": one label per
  /// [RefundStage], in order.
  final List<String> steps;
  final String refundedLabel;

  /// A Lemon pill on Ink, when the receipt offers one.
  final Widget? action;

  /// Whether the booking is cancelled (the server's `cancelled`); false
  /// while its cancellation is still on its way (`cancellation_pending`).
  final bool cancelled;

  @override
  State<RefundTracker> createState() => _RefundTrackerState();
}

class _RefundTrackerState extends State<RefundTracker>
    with SingleTickerProviderStateMixin {
  late final _fill = AnimationController(vsync: this, duration: DjlMotion.fill);
  late double _from = _index(widget);
  late double _to = _from;

  /// Whether the first step has read [RefundTracker.requestedStep] while
  /// this tracker was shown: it then keeps the room of both its readings.
  late bool _requested = !widget.cancelled;

  /// Whether the stage has changed since the first render: only then does
  /// the settled pill fade in.
  bool _changed = false;

  static double _index(RefundTracker tracker) => RefundTracker.currentIndex(
    tracker.stage,
    cancelled: tracker.cancelled,
  ).toDouble();

  /// Where the fill stands: a step index, fractional while it runs.
  double get _progress =>
      _from + (_to - _from) * DjlMotion.ease.transform(_fill.value);

  @override
  void didUpdateWidget(RefundTracker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.cancelled) _requested = true;
    final target = _index(widget);
    if (target == _to) return;
    // A change during the session fills forward once from where the fill
    // stands; a step back, reduced motion, or a page out of sight (under
    // another route, where tickers are off) lands at once with nothing
    // animating.
    final from = _progress;
    _to = target;
    _changed = true;
    if (target > from &&
        !DjlMotion.reduced(context) &&
        TickerMode.of(context)) {
      _from = from;
      _fill.forward(from: 0);
    } else {
      _from = target;
      _fill.value = 0;
    }
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final steps = RefundTracker.stepsFor(
      widget.steps,
      cancelled: widget.cancelled,
    );
    final current = RefundTracker.currentIndex(
      widget.stage,
      cancelled: widget.cancelled,
    );
    final settled = current == RefundStage.settled.index;
    final refunded = widget.refundedMinor > 0 || widget.refundedRoom != null
        ? widget.refunded
        : null;
    final reached = steps.take(current + 1);
    // Once the first step has read "Cancellation requested", it keeps the
    // room of the taller of that and "Booking cancelled".
    final firstRoom = _requested && widget.steps.isNotEmpty
        ? (widget.cancelled ? RefundTracker.requestedStep : widget.steps.first)
        : null;
    // Translate individual milestones before combining the single live
    // region. Unreached steps must never be announced as completed.
    final refundedLabel = trCopy(context, widget.refundedLabel);
    final spoken = [
      for (final step in reached) trCopy(context, step),
      if (refunded != null) '$refundedLabel ${trCopy(context, refunded)}',
    ].join(', ');
    final labelStyle = t.geist(15, 560, color: DjlColor.onInkQuiet);
    Widget refundedLine(String amount, _RefundedForm form) {
      final label = Text(refundedLabel, style: labelStyle);
      final figure = Amount(amount, onInk: true, figure: t.figM);
      return SizedBox(
        width: double.infinity,
        child: switch (form) {
          // The amount right-aligned against its label.
          _RefundedForm.beside => Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            runSpacing: 4,
            children: [label, figure],
          ),
          // The amount on a line of its own under the label: one line, or
          // its code above its figure.
          _RefundedForm.under || _RefundedForm.stacked => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label,
              const SizedBox(height: 4),
              if (form == _RefundedForm.stacked)
                ConstrainedBox(
                  // Just short of its one-line width: the amount breaks at
                  // its one space, the code above the figure, whatever the
                  // figure reads.
                  constraints: BoxConstraints(
                    maxWidth: math.max(
                      0,
                      _oneLine(
                            context,
                            _amountSpan(t, trCopy(context, amount)),
                          ) -
                          1,
                    ),
                  ),
                  child: figure,
                )
              else
                figure,
            ],
          ),
        },
      );
    }

    /// The form the line takes at [width]: the form of the largest amount it
    /// can come to read, so settling changes only the digits (PM decision
    /// 129 (12)).
    _RefundedForm formAt(double width, String room) {
      final amount = _oneLine(context, _amountSpan(t, trCopy(context, room)));
      final label = _oneLine(
        context,
        TextSpan(text: refundedLabel, style: labelStyle),
      );
      if (label + 12 + amount <= width) return _RefundedForm.beside;
      if (amount <= width) return _RefundedForm.under;
      return _RefundedForm.stacked;
    }

    final status = Semantics(
      container: true,
      liveRegion: true,
      label: spoken,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedBuilder(
            animation: _fill,
            builder: (context, _) {
              // Every step filled: only then the Lemon check and the pill.
              final arrived = settled && _progress >= steps.length - 1;
              final motion = DjlMotion.of(context, DjlMotion.status);
              Widget settledPill() => Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: DjlSpace.md),
                  child: StatusPill(
                    steps.last,
                    tone: DjlTone.success,
                    icon: TravelIcons.check,
                  ),
                ),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The pill's row, reserved at the settled pill's height in
                  // every stage, so it never opens or closes.
                  ReserveRoom(
                    key: RefundTracker.pillRowKey,
                    reserve: settledPill(),
                    child: SizedBox(
                      width: double.infinity,
                      child: arrived
                          ? TweenAnimationBuilder<double>(
                              // Fades in when the fill arrives during the
                              // session; already there on first render.
                              tween: Tween(begin: _changed ? 0 : 1, end: 1),
                              duration: motion,
                              curve: DjlMotion.ease,
                              builder: (context, opacity, pill) =>
                                  Opacity(opacity: opacity, child: pill),
                              child: settledPill(),
                            )
                          : null,
                    ),
                  ),
                  _RefundSteps(
                    steps: steps,
                    progress: _progress,
                    settled: arrived,
                    firstRoom: firstRoom,
                  ),
                ],
              );
            },
          ),
          if (refunded != null) ...[
            const SizedBox(height: DjlSpace.md),
            const Hairline(color: DjlColor.onInkRule),
            const SizedBox(height: DjlSpace.sm),
            // A ledger line: the amount right-aligned against its label,
            // under it when they do not fit; as tall as the largest amount
            // it can come to read.
            LayoutBuilder(
              builder: (context, constraints) {
                final room = widget.refundedRoom;
                final form = formAt(constraints.maxWidth, room ?? refunded);
                return ReserveRoom(
                  reserve: room == null ? null : refundedLine(room, form),
                  child: refundedLine(refunded, form),
                );
              },
            ),
          ],
        ],
      ),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(DjlSpace.lg),
      decoration: BoxDecoration(
        color: DjlColor.ink,
        borderRadius: BorderRadius.circular(DjlRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          status,
          if (widget.action != null) ...[
            const SizedBox(height: DjlSpace.md),
            widget.action!,
          ],
        ],
      ),
    );
  }
}

/// How the tracker's refunded line sets its amount at the width it has.
enum _RefundedForm {
  /// Beside "Refunded", right-aligned.
  beside,

  /// On one line under "Refunded".
  under,

  /// Under "Refunded", the currency code above the figure.
  stacked,
}

/// [amount] as [Amount] draws it on Ink in the figM role: the code span, a
/// space, the figure span.
TextSpan _amountSpan(DjlType t, String amount) {
  final (code, value) = Amount.split(amount);
  final figure = t.figM.copyWith(color: DjlColor.onInk);
  final size = math.min(13.0, (figure.fontSize ?? 13) * .86);
  final currency = t.currency.copyWith(
    fontSize: size,
    letterSpacing: .02 * size,
    color: DjlColor.onInkQuiet,
  );
  return TextSpan(
    children: [
      if (code != null) TextSpan(text: '$code ', style: currency),
      TextSpan(text: value, style: figure),
    ],
  );
}

/// The width of [span] on one line at the reader's text size.
double _oneLine(BuildContext context, InlineSpan span) {
  final painter = TextPainter(
    text: TextSpan(style: DefaultTextStyle.of(context).style, children: [span]),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.maxIntrinsicWidth;
  painter.dispose();
  return width;
}

/// The tracker's steps: a dot per step on a rail, filled up to [progress].
class _RefundSteps extends StatelessWidget {
  const _RefundSteps({
    required this.steps,
    required this.progress,
    required this.settled,
    this.firstRoom,
  });

  final List<String> steps;

  /// The first step's other reading, whose room the first step keeps.
  final String? firstRoom;

  /// The current step's index; fractional while the fill runs.
  final double progress;

  /// Every step filled: the last carries the Lemon check.
  final bool settled;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    // The current step: the last one the fill has reached.
    final current = (progress + 1e-6).floor();
    final style = t.geist(15.5, 600, height: 1.35);
    final line = LineGlyph.lineHeight(context, style);
    final disc = TravelIcons.glyphSize(context, 20);
    final dot = TravelIcons.glyphSize(context, 12);
    // Every marker sits in a disc-sized box centred on its step's first
    // line; the rail runs from under one box to the next row.
    final lead = math.max(0.0, (line - disc) / 2);
    final later = DjlColor.onInk.withValues(alpha: .3);
    // The drawn size of step i's marker: the Lemon check fills the disc box,
    // the current dot is 2 pt larger than the others.
    double size(int i) {
      if (i != current) return dot;
      return settled && i == steps.length - 1 ? disc : dot + 2;
    }

    Widget marker(int i) {
      if (i == current) {
        if (settled && i == steps.length - 1) {
          return Container(
            width: disc,
            height: disc,
            decoration: const BoxDecoration(
              color: DjlColor.lemon,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: TravelIcon(
              TravelIcons.check,
              size: disc * .6,
              color: DjlColor.onLemon,
              strokeWidth: 2.4,
            ),
          );
        }
        return Container(
          width: dot + 2,
          height: dot + 2,
          decoration: const BoxDecoration(
            color: DjlColor.lemon,
            shape: BoxShape.circle,
          ),
        );
      }
      final done = i < current;
      return Container(
        width: dot,
        height: dot,
        decoration: BoxDecoration(
          color: done ? DjlColor.onInk : null,
          shape: BoxShape.circle,
          border: done ? null : Border.all(color: later, width: 1.5),
        ),
      );
    }

    final reachedStyle = style.copyWith(color: DjlColor.onInk);
    Widget label(int i) {
      final reached = i <= current;
      final text = Text(
        trCopy(context, steps[i]),
        style: reached
            ? reachedStyle
            : t.geist(15.5, 480, height: 1.35, color: DjlColor.onInkQuiet),
      );
      final room = i == 0 ? firstRoom : null;
      if (reached && room == null) return text;
      // A later step keeps the room its words take once reached (set
      // heavier), and a first step that read "Cancellation requested" the
      // room of both its readings, so reaching a step never moves what
      // follows (PM decisions 120 and 134 (1)).
      return ReserveRoom(
        reserve: Stack(
          children: [
            Text(trCopy(context, steps[i]), style: reachedStyle),
            if (room != null) Text(trCopy(context, room), style: reachedStyle),
          ],
        ),
        child: SizedBox(width: double.infinity, child: text),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: disc,
                  child: Column(
                    children: [
                      SizedBox(height: lead),
                      SizedBox.square(
                        dimension: disc,
                        child: Center(child: marker(i)),
                      ),
                      if (i < steps.length - 1)
                        Expanded(
                          child: _Rail(
                            fill: (progress - i).clamp(0.0, 1.0),
                            later: DjlColor.onInkRule,
                            // From this marker's lower edge to the next
                            // one's upper edge, a rail gap short of each.
                            above: (disc - size(i)) / 2 - RefundTracker.railGap,
                            below:
                                lead +
                                (disc - size(i + 1)) / 2 -
                                RefundTracker.railGap,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: math.max(0, (disc - line) / 2),
                      bottom: i < steps.length - 1 ? 18 : 0,
                    ),
                    child: label(i),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The rail between two steps, filled white from the top by [fill]. It
/// fills its box and reaches [above] past its top and [below] past its
/// bottom, to the markers it joins.
class _Rail extends StatelessWidget {
  const _Rail({
    required this.fill,
    required this.later,
    required this.above,
    required this.below,
  });

  final double fill;
  final Color later;
  final double above;
  final double below;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _RailPainter(fill: fill, later: later, above: above, below: below),
    child: const SizedBox(width: 2),
  );
}

class _RailPainter extends CustomPainter {
  _RailPainter({
    required this.fill,
    required this.later,
    this.above = 0,
    this.below = 0,
  });

  final double fill;
  final Color later;
  final double above;
  final double below;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    // Round caps reach a point past each end: inset them by that point.
    final top = 1 - above;
    final bottom = size.height + below - 1;
    if (bottom <= top) return;
    final paint = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x, top), Offset(x, bottom), paint..color = later);
    if (fill <= 0) return;
    canvas.drawLine(
      Offset(x, top),
      Offset(x, top + (bottom - top) * fill),
      paint..color = DjlColor.onInk,
    );
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.fill != fill ||
      old.later != later ||
      old.above != above ||
      old.below != below;
}
