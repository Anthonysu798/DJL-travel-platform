/// The pieces of the issued ticket (docs/design/mobile.md 6.11): the status
/// row, the booking reference with its copy action, the money stub and the
/// "Booking help" disclosure. The receipt page composes them inside the
/// design system's documents.
library;

import 'package:djl_travel/core/i18n.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_languages/booking_help.dart';
import '../../../../core/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../../../core/retry_gate.dart';
import '../../../../core/travel_failure.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/offer_kinds/offer_kind_view.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../shared/widgets/travel_widgets.dart' show money;
import '../../../../ui/ui.dart';
import '../view_models/trip_labels.dart';

/// The key of the receipt's status row, so a screen reader announcement and
/// focus can find it after a cancellation is confirmed.
const receiptStatusKey = ValueKey('receipt-status');

/// The key of the receipt's status header (the status row, the progress
/// rows and the "Updated" line), whose height never changes with the
/// booking's state (PM decision 120).
const receiptHeaderKey = ValueKey('receipt-status-header');

/// The key of the receipt's refresh failure notice, docked at the bottom
/// over the page (PM decision 127 (1)).
const receiptRefreshNoticeKey = ValueKey('receipt-refresh-notice');

/// The status pill for [trip]: its status in words and tone, with a check
/// once confirmed, drawn up to [checkReveal]. Lemon never marks a status.
StatusPill receiptStatusPill(Trip trip, {Key? key, double checkReveal = 1}) =>
    StatusPill(
      tripStatus(trip),
      key: key,
      tone: tripStatusTone(trip),
      icon: tripConfirmed(trip) ? TravelIcons.check : null,
      iconReveal: checkReveal,
    );

/// [text] with each " · " bound to the word before it: a line may end with
/// the separator, never start with it, and every other space stays a place
/// to break (PM decisions 93 and 124). Drawn as [text]; read as [text].
String bindSeparators(String text) => text.replaceAll(' · ', '\u00A0· ');

/// A glyph inline with text grows with the reader's text size, capped at
/// 1.5x (PM decision 66).
double inlineGlyph(BuildContext context, double base) =>
    TravelIcons.glyphSize(context, base);

/// The status of the booking in words, as one persistent polite live region.
/// The pill crossfades when the status changes during the session; a
/// confirmed status carries a check. Lemon never marks a status.
///
/// The crossfade takes [DjlMotion.status] in two halves (PM decision 106):
/// the outgoing words leave in the first half on the exit curve, and the
/// incoming words arrive in the second on the state curve, so the two are
/// never seen together and the pill reads one label at every frame. The
/// box holds the larger of the two while they swap, starting at the same
/// edge.
///
/// When the booking becomes confirmed while the receipt is open, the
/// incoming pill's check draws once, in [DjlMotion.status] from the moment
/// the pill starts to arrive (mobile.md 4.6, PM decision 129 (10)). A
/// receipt that opens confirmed shows the check whole, and under reduced
/// motion the pill only crossfades.
class ReceiptStatus extends StatefulWidget {
  const ReceiptStatus({required this.trip, super.key});

  final Trip trip;

  /// The incoming label: nothing in the first half, then the state curve.
  static const incomingCurve = Interval(.5, 1, curve: DjlMotion.ease);

  /// The outgoing label, run in reverse: gone by the half on the exit
  /// curve.
  static const outgoingCurve = Interval(.5, 1, curve: DjlMotion.exitEase);

  /// The check's draw: from the crossfade's half, when the incoming pill
  /// starts to arrive, for [DjlMotion.status].
  static const drawDelay = Duration(milliseconds: 100);

  @override
  State<ReceiptStatus> createState() => _ReceiptStatusState();
}

class _ReceiptStatusState extends State<ReceiptStatus>
    with SingleTickerProviderStateMixin {
  /// The confirmed check's draw: complete (drawn whole) until a change to
  /// confirmed during the session runs it once.
  late final _draw = AnimationController(
    vsync: this,
    duration: ReceiptStatus.drawDelay + DjlMotion.status,
    value: 1,
  );

  static final _drawCurve = Interval(
    ReceiptStatus.drawDelay.inMicroseconds /
        (ReceiptStatus.drawDelay + DjlMotion.status).inMicroseconds,
    1,
    curve: DjlMotion.ease,
  );

  @override
  void didUpdateWidget(ReceiptStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    final confirmedNow =
        tripConfirmed(widget.trip) && !tripConfirmed(oldWidget.trip);
    if (!confirmedNow) return;
    if (DjlMotion.reduced(context) || !TickerMode.of(context)) {
      _draw.value = 1;
    } else {
      unawaited(_draw.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final label = tripStatus(trip);
    return Semantics(
      key: receiptStatusKey,
      container: true,
      liveRegion: true,
      // One label, the status now: the pill fading out in a crossfade is
      // never part of what the live region reads.
      label: trCopy(context, label),
      excludeSemantics: true,
      child: AnimatedSwitcher(
        duration: DjlMotion.status,
        switchInCurve: ReceiptStatus.incomingCurve,
        switchOutCurve: ReceiptStatus.outgoingCurve,
        layoutBuilder: (current, previous) => Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [...previous, ?current],
        ),
        child: AnimatedBuilder(
          key: ValueKey('status-$label'),
          animation: _draw,
          builder: (context, _) => receiptStatusPill(
            trip,
            checkReveal: _drawCurve.transform(_draw.value),
          ),
        ),
      ),
    );
  }
}

/// The receipt's status row (mobile.md 6.11): the status pill at the start
/// and "Refresh status" at the end, at a place the pill's width never moves
/// (PM decision 106). Side by side the pill takes the room the action
/// leaves, at least half the row, and wraps its words inside it; on a
/// narrower row, and from 130% text, the action sits under the pill on a
/// line of its own, whatever the pill says. A [reserve] (the pill the
/// receipt showed before, a pending label that took two lines) keeps the
/// pill's slot that tall, with the pill centred in it, so neither the action
/// beside it nor one under it moves. Reading order follows the drawing: the
/// status, then the action.
class ReceiptStatusRow extends StatelessWidget {
  const ReceiptStatusRow({
    required this.status,
    required this.refresh,
    this.reserve,
    super.key,
  });

  final Widget status;
  final Widget refresh;

  /// Laid out for its height only: never drawn, read or found.
  final Widget? reserve;

  @override
  Widget build(BuildContext context) => FitRow(
    key: const ValueKey('receipt-status-row'),
    stacked: djlStacks(context),
    stretchStacked: false,
    minLeadFraction: .5,
    gap: DjlSpace.sm,
    runGap: DjlSpace.xxs,
    // One shape with or without a reserve, so the pill keeps its state
    // (its crossfade) when the reserve arrives with a new status.
    lead: Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        ReserveRoom(
          reserve: reserve,
          child: const SizedBox(width: double.infinity),
        ),
        status,
      ],
    ),
    trailing: refresh,
  );
}

/// The receipt's two-row progress (mobile.md 6.11): the payment from
/// `paymentStatus`, then the booking, the kind's pending label while it is
/// unconfirmed and its status in words once it is not. It is not a live
/// region: the status row is the receipt's one polite live region (PM
/// decisions 78 and 129 (10)), so a change is announced once. Every receipt
/// shows it (PM decision 125, item 5), whatever state it opened in.
///
/// When the booking's state changes while the receipt is open, the rows
/// keep their count and their slot (PM decisions 106 and 120): only the
/// label and its glyph swap (a check once done, a clock while waiting, a
/// cancel circle when refused, an info circle otherwise). With
/// [reserveStates] each row also keeps the room of every label it can come
/// to read while the receipt is open ([receiptHeaderStatuses],
/// [receiptHeaderPayments]), so a longer label never pushes the title down.
///
/// The glyph sits in its own column, centred on the first line and capped
/// at 1.5x (PM decision 97); the words wrap in their text column, never
/// under it, and the payment's " · " binds to "Payment" so no line starts
/// with it (PM decisions 93 and 124).
class PendingProgress extends StatelessWidget {
  const PendingProgress({
    required this.trip,
    this.reserveStates = false,
    this.statuses,
    this.payments,
    super.key,
  });

  final Trip trip;

  /// Whether the rows keep the room of the labels they can come to read.
  final bool reserveStates;

  /// With [reserveStates], the booking and payment statuses whose words the
  /// rows keep room for: the receipt passes every state its header could
  /// reach since it opened, so a row never shrinks when the state resolves
  /// (PM decision 120). Null reads them from [trip] alone.
  final List<String>? statuses;
  final List<String>? payments;

  /// The booking row's words for [trip].
  static String bookingText(Trip trip) =>
      unconfirmedTripStatuses.contains(trip.status)
      ? offerKindView(trip.kind)?.pendingStatusLabel ??
            'Booking confirmation pending'
      : tripStatus(trip);

  /// The payment row's words for [trip] ("Payment · Paid").
  static String paymentText(Trip trip) => 'Payment · ${paymentLabel(trip)}';

  @override
  Widget build(BuildContext context) {
    final unconfirmed = unconfirmedTripStatuses.contains(trip.status);
    final booking = bookingText(trip);
    final statuses = reserveStates
        ? this.statuses ?? receiptHeaderStatuses(trip)
        : const <String>[];
    final payments = reserveStates
        ? this.payments ?? receiptHeaderPayments(trip)
        : const <String>[];
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _ProgressRow(
            step: ProgressStep.ofPayment(trip),
            text: paymentText(trip),
            reserve: {
              for (final status in statuses)
                for (final payment in payments)
                  paymentText(
                    tripAs(trip, status: status, paymentStatus: payment),
                  ),
            }.toList(),
          ),
          const SizedBox(height: 6),
          _ProgressRow(
            step: unconfirmed
                ? ProgressStep.waiting
                : ProgressStep.ofBooking(trip),
            text: booking,
            reserve: {
              for (final status in statuses)
                bookingText(tripAs(trip, status: status)),
            }.toList(),
            // Read once: the pill already says it for a pending booking,
            // and for every resolved one.
            spoken: tripStatus(trip) != booking,
          ),
        ],
      ),
    );
  }
}

/// Where one step of the receipt's progress stands, with its glyph.
enum ProgressStep {
  /// Taken or confirmed: a check in Success.
  done(TravelIcons.included),

  /// Still on its way: a clock in Warning.
  waiting(TravelIcons.time),

  /// Refused (a declined payment or booking, one that needs attention): a
  /// cancel circle in Error.
  refused(TravelIcons.excluded),

  /// Anything else the server reports (released, refunded, cancelled): an
  /// info circle in Secondary.
  noted(TravelIcons.info);

  const ProgressStep(this.icon);

  final TravelIconData icon;

  /// The payment step for [trip]'s `paymentStatus`.
  static ProgressStep ofPayment(Trip trip) => paymentDone(trip)
      ? done
      : switch (paymentLabel(trip)) {
          'Declined' => refused,
          'Pending' || 'Awaiting update' => waiting,
          _ => noted,
        };

  /// The booking step for [trip]'s status once it is no longer pending.
  static ProgressStep ofBooking(Trip trip) => tripConfirmed(trip)
      ? done
      : switch (tripStatusTone(trip)) {
          DjlTone.error => refused,
          DjlTone.warning => waiting,
          _ => noted,
        };
}

/// One step of the receipt's progress: its glyph ([ProgressStep]) in a
/// column of its own, centred on the first line, and the words beside it,
/// wrapping in their own column. [reserve] are the words the step can come
/// to read: the row keeps the room of the tallest.
class _ProgressRow extends StatelessWidget {
  const _ProgressRow({
    required this.step,
    required this.text,
    this.reserve = const [],
    this.spoken = true,
  });

  final ProgressStep step;
  final String text;
  final List<String> reserve;
  final bool spoken;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final done = step == ProgressStep.done;
    final color = switch (step) {
      ProgressStep.done => DjlColor.success,
      ProgressStep.waiting => DjlColor.warning,
      ProgressStep.refused => DjlColor.error,
      ProgressStep.noted => t.secondary,
    };
    final style = t.geist(14.5, done ? 560 : 520, height: 1.35);
    // The reserve in the heavier weight, so it is never narrower than the
    // words it stands for.
    final reserveStyle = t.geist(14.5, 560, height: 1.35);
    final words = Text(
      trCopy(context, bindSeparators(text)),
      semanticsLabel: trCopy(context, text),
      style: style,
      textAlign: TextAlign.start,
    );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LineGlyph(
          step.icon,
          size: 16,
          line: style,
          color: color,
          strokeWidth: 1.8,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ReserveRoom(
            reserve: reserve.isEmpty
                ? null
                : Stack(
                    children: [
                      for (final words in reserve)
                        Text(
                          trCopy(context, bindSeparators(words)),
                          style: reserveStyle,
                        ),
                    ],
                  ),
            child: SizedBox(width: double.infinity, child: words),
          ),
        ),
      ],
    );
    return spoken ? MergeSemantics(child: row) : ExcludeSemantics(child: row);
  }
}

/// The booking reference on the stub tone: its label, the reference set
/// large, tabular and tracked open, and the copy action, a 44 pt glyph
/// button (the copy glyph and "Copy") named "Copy booking reference".
///
/// Copying announces "Copied" politely (PM decision 61) and the action reads
/// "Copied", with a check, for two seconds; the layout around it stays as it
/// was (the action never moves under the reference, or back, because its
/// label changed).
///
/// The reference is the trip id, shown whole (PM decision 101): in the
/// code role (21 / 740, tabular, +0.02em), following the reader's text size
/// up to [scaleCap], and selectable. It is one line while it fits: the
/// action sits beside it while the whole reference fits there, and moves
/// under it otherwise and always from 150% text. A reference a little wider
/// than the block is set just small enough to fit, never below the body
/// size ([WordFit.floorSize], PM decision 82); one that would have to go
/// smaller (a 36-character id) wraps instead, between its hyphen-separated
/// groups and never inside one, so it stays readable aloud.
class ReferenceBlock extends StatefulWidget {
  const ReferenceBlock({
    required this.reference,
    this.label = 'Booking reference',
    this.announcement = 'Copied',
    this.rowKey = const ValueKey('booking-reference-row'),
    this.referenceKey = textKey,
    super.key,
  });

  final String reference;

  /// The label above the reference; the copy action is named "Copy" and
  /// the label in lower case ("Copy booking reference").
  final String label;

  /// What a copy announces politely.
  final String announcement;

  /// Keys of the row and of the reference's text (tests find them).
  final Key rowKey;
  final Key referenceKey;

  /// The largest text size the reference follows the reader to (PM
  /// decision 101).
  static const scaleCap = 1.5;

  /// The reference's text, one line or its wrapped groups.
  static const textKey = ValueKey('booking-reference');

  /// The groups of [reference] a wrapped reference breaks between: each
  /// keeps the hyphen that ends it ("b96891c3-", "1234-", ...).
  static List<String> groups(String reference) =>
      reference.split(RegExp('(?<=-)')).where((g) => g.isNotEmpty).toList();

  /// How long the action reads "Copied" after a copy.
  static const copiedFor = Duration(seconds: 2);

  @override
  State<ReferenceBlock> createState() => _ReferenceBlockState();
}

class _ReferenceBlockState extends State<ReferenceBlock> {
  /// The space after the reference, so a stacked reference keeps the
  /// block's 14 pt inner margin at its end (the block's own end padding is
  /// 4 pt, beside the action's target).
  static const _referenceEnd = 10.0;

  bool _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.reference));
    } on PlatformException {
      return;
    }
    if (!mounted) return;
    setState(() => _copied = true);
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        widget.announcement,
        Directionality.of(context),
      ),
    );
    _reset?.cancel();
    _reset = Timer(ReferenceBlock.copiedFor, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  /// The width of [text] on one line in [style] at the reader's size, or
  /// at [scaler] when given.
  double _oneLine(String text, TextStyle style, {TextScaler? scaler}) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: WordFit.resolve(context, style)),
      textDirection: Directionality.of(context),
      textScaler: scaler ?? MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// The reference in [room]: one line at the reader's size while it fits,
  /// set just smaller while that keeps it at or above the body size, and
  /// otherwise its groups wrapped at that size, each kept whole. [oneLine]
  /// is its one-line width at [size], the reader's size up to the cap.
  Widget _reference(
    TextStyle style, {
    required double oneLine,
    required double room,
    required double size,
  }) {
    final fitted = oneLine <= room ? size : size * room / oneLine;
    Widget line(String text) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(text, style: style, maxLines: 1, softWrap: false),
    );
    if (fitted >= WordFit.floorSize) {
      return KeyedSubtree(
        key: widget.referenceKey,
        child: line(widget.reference),
      );
    }
    // Read as the whole reference; selected and copied as it too, because
    // the groups carry every character, hyphens included.
    return Semantics(
      key: widget.referenceKey,
      label: widget.reference,
      child: ExcludeSemantics(
        child: Wrap(
          children: [
            for (final group in ReferenceBlock.groups(widget.reference))
              line(group),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(21, 740, height: 1.15, trackingEm: .02);
    final scaler = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: ReferenceBlock.scaleCap);
    // Beside the action the whole reference needs this much room, or the
    // action moves under it.
    final reference = _oneLine(
      widget.reference,
      style,
      scaler: scaler,
    ).ceilToDouble();
    // While the action reads "Copy" the reference also keeps the room
    // "Copied" will take ([TextAction]'s label style), so the row reads the
    // same in both states.
    final label = t.geist(15, 600, height: 1.25);
    final copiedRoom = math.max(
      0.0,
      (_oneLine('Copied', label) - _oneLine('Copy', label)).ceilToDouble(),
    );
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 4, 10),
      decoration: BoxDecoration(
        color: DjlColor.stub,
        borderRadius: BorderRadius.circular(DjlRadius.control),
      ),
      child: FitRow(
        key: widget.rowKey,
        stacked: djlUnpins(context),
        stretchStacked: false,
        minLeadWidth: reference + _referenceEnd + (_copied ? 0 : copiedRoom),
        gap: DjlSpace.xs,
        runGap: DjlSpace.xxs,
        lead: Padding(
          // Stacked, the reference keeps the block's inner margin on its
          // end too.
          padding: const EdgeInsetsDirectional.only(end: _referenceEnd),
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(trCopy(context, widget.label), style: t.ticketLabel),
                const SizedBox(height: 3),
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: ReferenceBlock.scaleCap,
                  child: SelectionArea(
                    child: LayoutBuilder(
                      builder: (context, constraints) => _reference(
                        style,
                        oneLine: reference,
                        room: constraints.maxWidth,
                        size: scaler.scale(style.fontSize!),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        trailing: Semantics(
          container: true,
          button: true,
          label: trCopy(
            context,
            'Copy {0}',
          ).replaceFirst('{0}', trCopy(context, widget.label).toLowerCase()),
          excludeSemantics: true,
          onTap: _copy,
          child: TextAction(
            trCopy(context, _copied ? 'Copied' : 'Copy'),
            icon: _copied ? TravelIcons.check : TravelIcons.copy,
            onPressed: _copy,
          ),
        ),
      ),
    );
  }
}

/// A text value under its label, toned as a money signal ("Paid" in
/// Success): DESIGN.md keeps text values off the right edge, so no receipt
/// becomes a key and value table.
class ToneValueRow extends StatelessWidget {
  const ToneValueRow(this.label, this.value, {required this.tone, super.key});

  final String label;
  final String value;
  final DjlTone tone;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final color = switch (tone) {
      DjlTone.success => DjlColor.success,
      DjlTone.error => DjlColor.error,
      DjlTone.warning => DjlColor.warning,
      DjlTone.neutral || DjlTone.ink => DjlColor.ink,
    };
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              trCopy(context, label),
              style: t.geist(13, 560, height: 1.3, color: t.secondary),
            ),
            const SizedBox(height: 2),
            Text(
              trCopy(context, value),
              style: t.geist(15.5, 620, height: 1.35, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// The money stub under the seam: the payment in words, the refunded amount
/// when it is above zero and the refund tracker does not already say it, the
/// double rule and the accepted total (or a stay's pay-now, pay-at-property
/// and stay-total trio). A cancelled booking's stub is muted.
class ReceiptStub extends StatelessWidget {
  const ReceiptStub({
    required this.trip,
    this.showRefunded = true,
    this.muted = false,
    this.paymentReserve = const [],
    super.key,
  });

  final Trip trip;
  final bool showRefunded;
  final bool muted;

  /// The words the Payment row can come to read while the receipt is open
  /// ("Authorization released" after a decline): the row keeps the room of
  /// the tallest, so the ledger under it and the Cancellation document
  /// never move when the payment's state changes (PM decision 120).
  final List<String> paymentReserve;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final view = offerKindView(trip.kind);
    final stayTotal = trip.details['stayTotalMinor'] as int?;
    final propertyFee =
        trip.details['propertyFeeMinor'] as int? ??
        (stayTotal ?? trip.totalMinor) - trip.totalMinor;
    final figure = muted ? t.figL.copyWith(color: t.secondary) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReserveRoom(
          reserve: paymentReserve.isEmpty
              ? null
              : Stack(
                  children: [
                    for (final label in paymentReserve)
                      ToneValueRow('Payment', label, tone: DjlTone.neutral),
                  ],
                ),
          child: ToneValueRow(
            'Payment',
            paymentLabel(trip),
            tone: muted ? DjlTone.neutral : paymentTone(trip),
          ),
        ),
        if (showRefunded && trip.refundedMinor > 0)
          LedgerRow('Refunded', money(trip.refundedMinor, trip.currency)),
        if ((view?.hasPayAtProperty ?? false) && propertyFee > 0) ...[
          LedgerRow(
            'Accepted online total',
            money(trip.totalMinor, trip.currency),
          ),
          LedgerRow(
            'Pay at property',
            money(propertyFee, trip.currency),
            tone: muted ? null : DjlTone.warning,
          ),
          LedgerTotal(
            'Stay total',
            money(trip.totalMinor + propertyFee, trip.currency),
            figure: figure,
          ),
        ] else
          LedgerTotal(
            'Accepted total',
            money(trip.totalMinor, trip.currency),
            figure: figure,
          ),
      ],
    );
  }
}

/// The disclosure that closes the receipt: the help glyph and "Booking
/// help", which expands in place to the help paragraph and the booking
/// reference, and then reads "Hide booking help". No contact channel exists,
/// so none is offered.
class BookingHelp extends StatelessWidget {
  const BookingHelp({
    required this.open,
    required this.onToggle,
    required this.reference,
    this.topic,
    super.key,
  });

  final bool open;
  final VoidCallback onToggle;
  final String reference;
  final BookingHelpTopic? topic;

  static const paragraph =
      'Keep the booking reference on this receipt for your records.';

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final label = open ? 'Hide booking help' : 'Booking help';
    final turns = DjlMotion.reduced(context) ? Duration.zero : DjlMotion.state;
    return Container(
      decoration: BoxDecoration(
        color: DjlColor.paper,
        borderRadius: BorderRadius.circular(DjlRadius.inner),
        boxShadow: DjlShadow.rest,
        border: djlHighContrast(context)
            ? Border.all(color: DjlColor.control)
            : null,
      ),
      padding: const EdgeInsets.all(DjlSpace.xs - 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            expanded: open,
            child: Pressable(
              onTap: onToggle,
              pressedScale: DjlMotion.cardPressScale,
              borderRadius: BorderRadius.circular(DjlRadius.inner - 4),
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 14, 12),
                child: Row(
                  children: [
                    TravelIcon(
                      TravelIcons.help,
                      size: inlineGlyph(context, 20),
                      color: DjlColor.ink,
                      strokeWidth: TravelIcons.restStroke,
                    ),
                    const SizedBox(width: DjlSpace.sm),
                    Expanded(
                      child: Text(
                        trCopy(context, label),
                        style: t.geist(15.5, 620),
                      ),
                    ),
                    AnimatedRotation(
                      turns: open ? .5 : 0,
                      duration: turns,
                      curve: DjlMotion.ease,
                      child: TravelIcon(
                        TravelIcons.chevronDown,
                        size: inlineGlyph(context, 18),
                        color: t.secondary,
                        strokeWidth: 1.8,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (topic case final item?) ...[
                    Text(trCopy(context, item.title), style: t.geist(16, 650)),
                    const SizedBox(height: DjlSpace.xs),
                    Text(
                      trCopy(context, item.body),
                      style: t.geist(15, 430, height: 1.45),
                    ),
                    const SizedBox(height: DjlSpace.sm),
                  ],
                  // Quiet copy, read in order: the status row is the
                  // receipt's one live region (PM decision 129 (10)).
                  Semantics(
                    container: true,
                    child: Text(
                      trCopy(context, paragraph),
                      style: t.geist(15, 430, height: 1.45, color: t.secondary),
                    ),
                  ),
                  const SizedBox(height: DjlSpace.xs),
                  LedgerRow.text('Booking reference', reference),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextAction(
                      trCopy(context, 'All help topics'),
                      onPressed: () => AppNavigator.push(
                        context,
                        const TravelSupportRoute(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A short tabular line in the secondary ink ("Updated 09:41"): quiet copy,
/// a polite live region only when asked.
class QuietLine extends StatelessWidget {
  const QuietLine(this.text, {this.live = false, super.key});

  final String text;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final line = Text(
      trCopy(context, text),
      style: t.geist(13, 480, height: 1.35, color: t.secondary),
    );
    return live
        ? Semantics(container: true, liveRegion: true, child: line)
        : line;
  }
}

/// Whether [problem] is a lost connection, which reads as a Warning notice
/// with the wifi-off glyph rather than an error (mobile.md 6.15).
bool isOffline(Object problem) =>
    problem is TravelFailure && problem.code == 'offline';

/// The sentence a [FailureNotice] shows for [problem]: [problem] itself when
/// it is already a sentence, else the mapped one, word for word.
String failureSentence(Object problem) =>
    problem is String ? problem : errorMessage(problem);

/// A failed request in the region it is about: the mapped sentence, word for
/// word (or [problem] itself when it is already a sentence), in an Error
/// notice (Warning with the wifi-off glyph when the
/// connection was lost). [onRetry] puts Retry inside; [gate] holds it, with
/// its countdown under the sentence, while a Retry-After wait runs.
class FailureNotice extends StatelessWidget {
  const FailureNotice(this.problem, {this.onRetry, this.gate, super.key});

  final Object problem;
  final VoidCallback? onRetry;
  final RetryGate? gate;

  @override
  Widget build(BuildContext context) {
    final gate = this.gate;
    final problem = this.problem;
    Widget notice(bool waiting) => InlineNotice(
      failureSentence(problem),
      tone: isOffline(problem) ? DjlTone.warning : DjlTone.error,
      icon: isOffline(problem) ? TravelIcons.offline : null,
      onRetry: waiting ? null : onRetry,
      retryHeld: onRetry != null && waiting,
      footer: gate == null ? null : RetryWait(gate),
    );
    if (gate == null) return notice(false);
    return ListenableBuilder(
      listenable: gate,
      builder: (context, _) => notice(gate.waiting),
    );
  }
}
