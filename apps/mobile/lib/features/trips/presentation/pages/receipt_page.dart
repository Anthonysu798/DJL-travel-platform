import '../view_models/booking_help.dart';
import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/travel_navigation.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';

import '../../../../core/app_services.dart';
import '../../../../core/clock.dart';
import '../../../../core/deadline_watch.dart';
import '../../../../core/offer_kind.dart';
import '../../../../core/retry_gate.dart';
import '../../../../core/travel_failure.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/traveler_session.dart';
import '../../../../shared/offer_kinds/offer_kind_view.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../shared/widgets/travel_widgets.dart' show money;
import '../../../../ui/shell/shell.dart';
import '../../../../ui/ui.dart';
import '../../data/trips_repository.dart';
import '../view_models/trip_labels.dart';
import '../widgets/cancellation_sheet.dart';
import '../widgets/receipt_parts.dart';

export '../view_models/trip_labels.dart' show tripStatus;

/// Titles set larger than the text around them (the receipt's trip name, the
/// My Trips large title) follow the reader's text size up to this factor,
/// as the platforms' large titles do.
const titleTextScaleCap = 1.5;

/// The labels a receipt section heading introduces ("Check-in" at 12.5,
/// "Traveler", "Cancelling now" and "Cancel before" at 13): a heading never
/// renders smaller than them ([SectionHead.labels]).
TextStyle receiptSectionLabels(DjlType t) => t.caption;

/// The sentence a cancelled receipt's Cancellation document holds instead
/// of the forward-looking terms.
const receiptCancelledSentence =
    'This booking is cancelled. No further changes can be made.';

/// The sentence the Cancellation document holds while a cancellation waits
/// for the supplier.
const receiptCancellationPendingSentence =
    'Cancellation requested. This receipt updates when the supplier '
    'confirms.';

/// Keys the sentence that replaces the terms on a cancelled or
/// cancellation-pending receipt.
const receiptClosingKey = ValueKey('receipt-cancellation-closing');

/// What a receipt in [status] says in its Cancellation document in place of
/// the generic terms, or null where the terms still show (PM decision 130
/// (1)).
String? receiptClosingSentence(String status) => switch (status) {
  'cancelled' => receiptCancelledSentence,
  'cancellation_pending' => receiptCancellationPendingSentence,
  _ => null,
};

/// The issued ticket (docs/design/mobile.md 6.11 and 6.13): the receipt
/// after a purchase and the trip receipt from My Trips.
///
/// One document split by the seam: the face (status, title, reference, the
/// kind's booking details, the traveler) and the money stub. The Ink refund
/// tracker follows a cancelled booking whose refund the server reports, then
/// the Cancellation document with "Review cancellation", and "Booking help"
/// closes the page. A pending or held booking refreshes every 4 seconds in
/// the foreground; a failed or timed-out refresh never stops that schedule,
/// and its notice with Retry stays until a read succeeds (PM decision 125,
/// item 5). That notice docks at the bottom over the page, above the home
/// indicator or the navigation bar, and the page gains room under its end
/// so the last content scrolls clear of it: it never moves the title, the
/// ledger or anything under them (decision 127 (1)). A cancellation
/// request's refusal answers the reader's own tap and stays in place, under
/// "Review cancellation". Refresh, the cancellation quote and its confirm
/// are single flight; Back is held while a confirm is in flight (PM
/// decision 20).
///
/// Money screens never move under the reader (PM decision 120): the status
/// header has one structure in every state (the status row, the two
/// progress rows and the "Updated" line, laid out from the moment the
/// receipt opens), keeps the room of every state it can move to while open,
/// and never shrinks once the state changed; the Cancellation document
/// keeps its slot below the ticket in every state, only its content
/// changing.
class ReceiptPage extends StatefulWidget {
  const ReceiptPage({
    required this.session,
    required this.repository,
    required this.initial,
    super.key,
  });
  final TravelerSession session;
  final TripsRepository repository;
  final Trip initial;

  @override
  State<ReceiptPage> createState() => _ReceiptPageState();
}

class _ReceiptPageState extends State<ReceiptPage> with WidgetsBindingObserver {
  late Trip _trip;
  bool _refreshing = false;
  bool _showHelp = false;
  bool _foreground = true;
  bool _scrolled = false;
  Object? _refreshProblem;

  /// The room under the page for the docked refresh notice (PM decision
  /// 127 (1)): what the notice asks ([_noticeRoom]), what the page is laid
  /// out with ([_room], given back only as the reader's position allows),
  /// and what the last build used ([_builtRoom]).
  double _noticeRoom = 0;
  double _room = 0;
  double _builtRoom = 0;

  /// The page's scroll position, from its notifications.
  ScrollPosition? _pagePosition;

  /// When the trip was last read successfully ("Updated 09:41"): from the
  /// moment the receipt opens, the time the trip it opened with arrived
  /// (the purchase response, or My Trips' read), so the line is always laid
  /// out (PM decision 120). Set before the first build.
  DateTime? _updated;

  /// Whether the booking's or the payment's status changed while the
  /// receipt was open: the status header then never shrinks below the room
  /// it had (PM decisions 106 and 120).
  bool get _resolved =>
      _trip.status != widget.initial.status ||
      _trip.paymentStatus != widget.initial.paymentStatus;

  /// Every booking and payment status the status header could move to
  /// since the receipt opened ([receiptHeaderStatuses],
  /// [receiptHeaderPayments]), gathered as the trip changes and never
  /// dropped: the status row, both progress rows and the ledger's Payment
  /// row keep the room of all of them, so none of them shrinks when the
  /// state resolves and nothing in the header or under the ledger moves
  /// (PM decision 120).
  late final _headerStatuses = {...receiptHeaderStatuses(widget.initial)};
  late final _headerPayments = {...receiptHeaderPayments(widget.initial)};

  /// The ledger's Payment row's words in every state [_headerStatuses] and
  /// [_headerPayments] reach.
  List<String> get _paymentReserve => {
    for (final status in _headerStatuses)
      for (final payment in _headerPayments)
        paymentLabel(tripAs(_trip, status: status, paymentStatus: payment)),
  }.toList();
  Timer? _refreshTimer;
  Clock _clock = systemClock;

  final _flow = CancellationFlow();
  late final _refreshGate = RetryGate(clock: () => _clock());
  late final _cancelGate = RetryGate(clock: () => _clock());
  final _reviewFocus = FocusNode(debugLabel: 'Review cancellation');
  final _statusFocus = FocusNode(debugLabel: 'Receipt status');

  /// The open cancellation quote sheet, if any.
  ModalBottomSheetRoute<void>? _sheet;

  /// Whether the open sheet is closing because its quote was confirmed
  /// (focus then moves to the status, not back to the entry).
  bool _sheetConfirmed = false;

  bool get _working => _refreshing || _flow.busy;

  bool get _pending =>
      const [
        'pending',
        'held',
        'cancellation_pending',
      ].contains(_trip.status) ||
      _trip.details['refundStatus'] == 'pending';

  // A pending or held booking is not confirmed yet, so its cancellation
  // tier stays hidden until it is.
  bool get _showsCancellation =>
      cancellationVisibleStatuses.contains(_trip.status);

  // Cancellation is offered only for kinds this build can show, and never
  // when the server says the trip is in tier none; the server still
  // authorizes every cancellation.
  bool get _canCancel =>
      offerKindView(_trip.kind) != null &&
      const ['confirmed', 'ticketed'].contains(_trip.status) &&
      (_trip.details['capabilities'] as List?)?.contains('cancel') == true &&
      cancellationStatusOf(_trip.details)?.tierValue != CancellationTier.none;

  /// A cancelled booking, or one whose cancellation is on its way.
  bool get _cancelledOrCancelling =>
      const {'cancelled', 'cancellation_pending'}.contains(_trip.status);

  /// The refund tracker shows once the server reports a refund state on a
  /// cancelled booking, or one whose cancellation is on its way: pending or
  /// settled, never estimated. A refund on a booking the traveler has not
  /// cancelled (a staff refund on a confirmed booking, a compensation refund
  /// on one that needs attention) draws no cancellation steps: its stub's
  /// Refunded line shows the amount (PM decision 134 (1), FAM-1).
  bool get _tracksRefund =>
      _cancelledOrCancelling &&
      const {'pending', 'settled'}.contains(_trip.details['refundStatus']);

  @override
  void initState() {
    super.initState();
    _trip = widget.initial;
    _flow.addListener(_flowChanged);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _clock = clockIn(context);
    _updated ??= _clock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) _refreshTimer?.cancel();
    if (_foreground) {
      widget.session.afterVerifiedReturn(() {
        if (mounted && _foreground) unawaited(_refresh());
      });
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _flow
      ..removeListener(_flowChanged)
      ..dispose();
    _refreshGate.dispose();
    _cancelGate.dispose();
    _reviewFocus.dispose();
    _statusFocus.dispose();
    super.dispose();
  }

  void _flowChanged() {
    if (mounted) setState(() {});
  }

  /// Reads the trip again. A newer version drops an open quote, which was
  /// bound to the version it was priced for. A Retry-After wait holds every
  /// read, not only Retry: a resume, a passed deadline or the 4-second
  /// refresh sends nothing until the server's wait is over, and the pending
  /// refresh tries again on its schedule after it. A failed read keeps its
  /// notice, Retry included, until a read succeeds; it never stops the
  /// pending refresh (PM decision 125, item 5).
  Future<void> _refresh() async {
    if (_working || widget.session.alias == null) return;
    // A pending receipt must not extend an unattended session. Resume the
    // read only if the original owner returns and the route is still open.
    if (widget.session.resumeRequired) {
      widget.session.afterVerifiedReturn(() {
        if (mounted && _foreground) unawaited(_refresh());
      });
      return;
    }
    if (_refreshGate.waiting) {
      _scheduleRefresh();
      return;
    }
    setState(() => _refreshing = true);
    _flow.reading = true;
    try {
      final latest = await widget.repository.get(_trip.id);
      if (!mounted) return;
      // The read answered: an ended wait's room goes with its notice (PM
      // decision 134 (1)).
      _refreshGate.release();
      final stale = latest.version != _trip.version;
      setState(() => _refreshProblem = null);
      _setTrip(latest);
      if (stale && _flow.quote != null) {
        _flow.keep();
        _closeSheet();
      }
    } on Object catch (problem) {
      _refreshGate.holdFor(problem);
      if (mounted) setState(() => _refreshProblem = problem);
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
        _flow.reading = false;
        _scheduleRefresh();
      }
    }
  }

  /// Shows [latest], read just now; a status that changed is announced
  /// politely (iOS reads announcements, not live regions: decision 46).
  void _setTrip(Trip latest) {
    final before = tripStatus(_trip);
    setState(() {
      _trip = latest;
      _updated = _clock();
      _headerStatuses.addAll(receiptHeaderStatuses(latest));
      _headerPayments.addAll(receiptHeaderPayments(latest));
    });
    final after = tripStatus(latest);
    if (after != before) _announce(after);
  }

  /// VoiceOver does not read Flutter live regions, so iOS hears the new
  /// status as an announcement; TalkBack reads the status row's own polite
  /// live region, and an announcement there would say it twice.
  void _announce(String message) {
    if (Theme.of(context).platform != TargetPlatform.iOS) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        trCopy(context, message),
        Directionality.of(context),
      ),
    );
  }

  /// A watched deadline passed while the receipt was open: the end of the
  /// trip's cancellation tier, the booked deadline, or an open cancellation
  /// quote's expiry (never after its tier's deadline). The ended tier is
  /// already worded as ended; the trip is read again for the current one,
  /// and an expired cancellation quote can no longer be confirmed, even
  /// while a refresh is running (one starts when the app resumes). A
  /// confirmation already sent is left to the server.
  void _onDeadline(DateTime reached) {
    final quote = _flow.quote;
    if (!_working) unawaited(_refresh());
    // A quote is open only while its sheet shows it, which swaps its
    // actions for the expired sentence in place.
    if (!_flow.confirming &&
        !_flow.expired &&
        quote != null &&
        !stillAhead(quote.expiresAt, reached)) {
      _flow.expire();
      // The warning haptic of a quote expired in place (mobile.md 4.7),
      // once, beside the sentence that replaces the actions.
      unawaited(TravelFeedback.heavyImpact());
    }
  }

  /// The 4-second refresh of a pending booking, in the foreground; a read
  /// that failed or timed out keeps it going (PM decision 125, item 5).
  void _scheduleRefresh() {
    _refreshTimer?.cancel();
    if (_foreground && _pending) {
      _refreshTimer = Timer(const Duration(seconds: 4), _refresh);
    }
  }

  /// "Review cancellation": asks the server for a quote bound to this
  /// version of the trip, then opens the sheet over the receipt.
  Future<void> _requestQuote() async {
    if (_working || _cancelGate.waiting) return;
    _flow.requestStarted();
    Object? failure;
    try {
      final quote = await widget.repository.cancellationQuote(_trip.id);
      if (!mounted) return;
      if (!cancellationQuoteMatches(_trip, quote)) {
        throw const TravelFailure(
          'invalid_cancellation_quote',
          detail:
              'We couldn’t verify the cancellation terms. Refresh the trip and review them again.',
        );
      }
      if (!stillAhead(quote.expiresAt, _clock())) {
        throw const TravelFailure(
          'quote_expired',
          detail: cancellationQuoteExpired,
        );
      }
      _cancelGate.release();
      _flow.quoted(quote);
      _openSheet();
    } on Object catch (problem) {
      failure = problem;
      _cancelGate.holdFor(problem);
      if (!mounted) return;
      _flow.refused(problem);
      _closeSheet();
    } finally {
      if (mounted) _scheduleRefresh();
    }
    _afterRefusal(failure);
  }

  /// "Confirm cancellation" with the open quote. Confirmed, the receipt
  /// updates in place: the sheet closes, the status crossfades, focus moves
  /// to it, and a polite announcement and the success haptic follow. A
  /// refusal clears the quote and shows on the receipt; an uncertain answer
  /// keeps the quote and the same confirm.
  Future<void> _confirm() async {
    final quote = _flow.quote;
    if (quote == null || _working || _flow.expired || _cancelGate.waiting) {
      return;
    }
    final now = _clock();
    if (!stillAhead(quote.expiresAt, now)) {
      _onDeadline(now);
      return;
    }
    _flow.confirmStarted();
    Object? failure;
    try {
      final updated = await widget.repository.cancel(_trip.id, quote.id);
      if (!mounted) return;
      _cancelGate.release();
      _flow.confirmed();
      _sheetConfirmed = true;
      _closeSheet();
      _setTrip(updated);
      unawaited(TravelFeedback.mediumImpact());
      _focusStatus();
    } on Object catch (problem) {
      _cancelGate.holdFor(problem);
      if (!mounted) return;
      if (problem is TravelFailure && !problem.uncertain) {
        failure = problem;
        _flow.refused(problem);
        _closeSheet();
      } else {
        _flow.uncertain(problem);
      }
    } finally {
      if (mounted) _scheduleRefresh();
    }
    _afterRefusal(failure);
  }

  /// Past its last deadline the server refuses with CANCELLATION_DEADLINE:
  /// the receipt is read again, which brings tier none and takes "Review
  /// cancellation" away.
  void _afterRefusal(Object? problem) {
    if (!mounted) return;
    if (problem is TravelFailure && problem.code == 'cancellation_deadline') {
      unawaited(_refresh());
    }
  }

  void _openSheet() {
    if (_sheet != null) return;
    final route = cancellationSheetRoute(
      context,
      flow: _flow,
      trip: _trip,
      gate: _cancelGate,
      onConfirm: _confirm,
      onKeep: _closeSheet,
      onReview: _requestQuote,
    );
    _sheet = route;
    unawaited(
      travelNavigator(context).push(route).whenComplete(() {
        if (!identical(_sheet, route)) return;
        _sheet = null;
        final confirmed = _sheetConfirmed;
        _sheetConfirmed = false;
        if (!mounted || confirmed) return;
        // Keep booking, a swipe down, the scrim or Back: keep means keep.
        // The quote is cleared and focus returns to "Review cancellation".
        if (_flow.quote != null || _flow.expired) _flow.keep();
        _focusReview();
      }),
    );
  }

  void _closeSheet() {
    final route = _sheet;
    if (route == null) return;
    if (route.isCurrent) {
      route.navigator?.pop();
    } else if (route.isActive) {
      route.navigator?.removeRoute(route);
    }
  }

  void _focusReview() => _focus(_reviewFocus);

  void _focusStatus() => _focus(_statusFocus);

  /// Moves keyboard and accessibility focus to [node] after the frame, when
  /// its control is still on the receipt.
  void _focus(FocusNode node) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = node.context;
      if (!mounted || target == null || !target.mounted) return;
      node.requestFocus();
      target.findRenderObject()?.sendSemanticsEvent(const FocusSemanticEvent());
    });
  }

  @override
  Widget build(BuildContext context) {
    final details = _trip.details;
    // Wakes the receipt when a shown deadline passes while it is open.
    return DeadlineWatch(
      clock: clockIn(context),
      instants: [
        if (_showsCancellation) ...[
          cancellationStatusOf(details)?.deadlineAt,
          if (details['cancellationDeadlineAt'] case final String booked)
            booked,
        ],
        _flow.quote?.expiresAt,
      ],
      onReached: _onDeadline,
      builder: _page,
    );
  }

  /// The room the docked refresh notice asks under the page: its height and
  /// gap while it shows, zero once it has gone (PM decision 127 (1)).
  void _noticeRoomChanged(double room) {
    _noticeRoom = room;
    _settleRoom();
  }

  /// Follows the page's scroll: the hairline under the bar, and the room
  /// the docked notice left behind, given back as the reader scrolls.
  bool _onScroll(Notification notification) {
    final metrics = switch (notification) {
      ScrollNotification(depth: 0, :final metrics) => metrics,
      ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
      _ => null,
    };
    if (metrics == null) return false;
    if (notification case ScrollNotification(:final context?)) {
      _pagePosition = Scrollable.maybeOf(context)?.position ?? _pagePosition;
    }
    if (notification is ScrollNotification) {
      final scrolled = metrics.pixels > 0;
      if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    }
    if (_room > _noticeRoom) {
      // Never inside a layout: a ballistic scroll may start in one.
      if (SchedulerBinding.instance.schedulerPhase ==
          SchedulerPhase.persistentCallbacks) {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted) _settleRoom();
        });
      } else {
        _settleRoom();
      }
    }
    return false;
  }

  /// Sets the room under the page for the docked notice (PM decision 127
  /// (1)). Added room only extends the page's end, so nothing above the
  /// reader moves. Once the notice has gone (or shrunk) the room is given
  /// back only as far as the reader's scroll position allows: the page
  /// never moves under the reader to close it (decision 120), and the rest
  /// goes as the reader scrolls up.
  void _settleRoom() {
    final want = _noticeRoom;
    var room = want;
    final position = _pagePosition;
    if (want < _room &&
        position != null &&
        position.hasPixels &&
        position.hasContentDimensions &&
        position.pixels > 0) {
      // The page's end without the room it was laid out with.
      final end = position.maxScrollExtent - _builtRoom;
      room = math.min(_room, math.max(want, position.pixels - end));
    }
    if (room != _room) setState(() => _room = room);
  }

  Widget _page(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final width = MediaQuery.sizeOf(context).width;
    final column = BoxConstraints(maxWidth: width >= 840 ? 720 : 640);
    final cancellation = _cancellationDocument(context);
    final problem = _refreshProblem;
    _builtRoom = _room;
    return PopScope(
      // A confirmed cancellation on its way is left to the server: Back,
      // the edge swipe and predictive Back are held until it answers.
      canPop: !_flow.confirming,
      child: Scaffold(
        backgroundColor: DjlColor.desk,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DjlNavBar(
              title: trCopy(context, 'Trip receipt'),
              hairline: _scrolled,
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: _scroll(context, column, cancellation),
                  ),
                  // A failed or timed-out status refresh (PM decision 125
                  // (5)) docks at the bottom over the page, inset by its
                  // margins above the home indicator or the navigation
                  // bar, so the title, the ledger and everything under
                  // them never move (decision 127 (1)). It is read after
                  // the page.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: ConstrainedBox(
                        constraints: column,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            DjlSpace.document,
                            0,
                            DjlSpace.document,
                            bottom + DockedNotice.gap,
                          ),
                          child: DockedNotice(
                            key: receiptRefreshNoticeKey,
                            announcement: problem == null
                                ? null
                                : failureSentence(problem),
                            onRoom: _noticeRoomChanged,
                            child: problem == null
                                ? null
                                : FailureNotice(
                                    problem,
                                    gate: _refreshGate,
                                    onRetry: _refresh,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The scrolling page: the ticket, the refund tracker, the Cancellation
  /// document and "Booking help", in the [column] at the document margins,
  /// with the docked notice's room under them while it needs it.
  Widget _scroll(
    BuildContext context,
    BoxConstraints column,
    Widget? cancellation,
  ) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return NotificationListener<Notification>(
      onNotification: _onScroll,
      child: RefreshIndicator.adaptive(
        onRefresh: () async {
          unawaited(TravelFeedback.lightImpact());
          await _refresh();
        },
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: column,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                DjlSpace.document,
                DjlSpace.xs,
                DjlSpace.document,
                DjlSpace.xxl + bottom + _room,
              ),
              children: [
                _ticket(context),
                if (_tracksRefund) ...[
                  const SizedBox(height: DjlSpace.md),
                  // The Refunded row is there from the moment the
                  // trip is cancelled, reading the server's amount
                  // (USD 0.00 until the refund settles), in the
                  // room of the accepted total (PM decision 120).
                  // "Booking cancelled" is reached only once the booking is
                  // cancelled; while its cancellation is on its way the
                  // first step reads "Cancellation requested" and is the
                  // current one (PM decision 134 (1), FAM-1).
                  RefundTracker(
                    stage: RefundTracker.stageOf(_trip.details['refundStatus']),
                    cancelled: _trip.status == 'cancelled',
                    refundedMinor: _trip.refundedMinor,
                    refunded: money(_trip.refundedMinor, _trip.currency),
                    refundedRoom: money(
                      math.max(_trip.totalMinor, _trip.refundedMinor),
                      _trip.currency,
                    ),
                  ),
                ],
                if (cancellation != null) ...[
                  const SizedBox(height: DjlSpace.md),
                  cancellation,
                ],
                const SizedBox(height: DjlSpace.sm),
                BookingHelp(
                  open: _showHelp,
                  topic: receiptTopic(_trip),
                  reference: _trip.id,
                  onToggle: () => setState(() => _showHelp = !_showHelp),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The supplier's own references (contract v1.2.6), each in the booking
  /// reference's block with its copy action: the confirmation code, then
  /// every e-ticket or voucher. None until the supplier confirmed.
  List<Widget> _supplierReferences() {
    final references = _trip.supplierReferences;
    if (references == null) return const [];
    final rows = <(String, String)>[
      if (references.confirmationCode case final String code
          when code.isNotEmpty)
        (supplierConfirmationLabel(_trip.kind), code),
      for (final (index, label) in supplierDocumentLabels(
        references.documents,
      ).indexed)
        (label, references.documents[index].reference),
    ];
    return [
      for (final (index, (label, reference)) in rows.indexed) ...[
        const SizedBox(height: DjlSpace.xs),
        ReferenceBlock(
          reference: reference,
          label: label,
          announcement: '$label copied',
          rowKey: ValueKey('supplier-reference-row-$index'),
          referenceKey: ValueKey('supplier-reference-$index'),
        ),
      ],
    ];
  }

  /// The ticket: the face, the seam, the money stub.
  Widget _ticket(BuildContext context) {
    final t = DjlType.of(context);
    final view = offerKindView(_trip.kind);
    final details = _trip.details;
    final subtitle = view?.hasPayAtProperty ?? false
        ? [
            details['room'],
            details['destination'],
          ].whereType<String>().where((part) => part.isNotEmpty).join(' · ')
        : '';
    final cancelled = _trip.status == 'cancelled';
    return DjlDocument(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The status header: one structure in every state, the
                // status row, the progress rows and the "Updated" line, each
                // as tall as the tallest state it can move to while the
                // receipt is open; once the state changed it never shrinks
                // either (PM decisions 106 and 120). The title and everything
                // under it never move.
                HoldRoom(
                  key: receiptHeaderKey,
                  hold: _resolved,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ReceiptStatusRow(
                        reserve: Stack(
                          children: [
                            for (final status in _headerStatuses)
                              receiptStatusPill(tripAs(_trip, status: status)),
                          ],
                        ),
                        status: Focus(
                          focusNode: _statusFocus,
                          child: ReceiptStatus(trip: _trip),
                        ),
                        // Beside the status it refreshes, never in the bar,
                        // at a place the pill's width never moves; under it
                        // from 130% text. Held, like Retry, while a
                        // Retry-After wait runs.
                        refresh: ListenableBuilder(
                          listenable: _refreshGate,
                          builder: (context, _) => TextAction(
                            trCopy(context, 'Refresh status'),
                            icon: TravelIcons.refresh,
                            onPressed: _working || _refreshGate.waiting
                                ? null
                                : _refresh,
                          ),
                        ),
                      ),
                      const SizedBox(height: DjlSpace.sm),
                      PendingProgress(
                        trip: _trip,
                        reserveStates: true,
                        statuses: _headerStatuses.toList(),
                        payments: _headerPayments.toList(),
                      ),
                      const SizedBox(height: DjlSpace.xxs),
                      QuietLine(updatedAt(_updated!)),
                    ],
                  ),
                ),
                // A failed refresh's notice docks at the bottom of the page
                // instead (PM decision 127 (1)), so the title never moves.
                const SizedBox(height: DjlSpace.md),
                Semantics(
                  container: true,
                  header: true,
                  // The title follows the reader's size to 150%, as the
                  // platform's large titles do (PM decision 77), and never
                  // breaks inside a word: a word wider than the line is set
                  // just small enough to fit (decisions 75 and 82).
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: titleTextScaleCap,
                    child: DocumentTitle(
                      trCopy(context, _trip.title),
                      style: t.geist(28, 780, height: 1.08, trackingEm: -.033),
                    ),
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  // Units kept together (PM decision 93); each " · " binds
                  // to the word before it, and where the room name is
                  // longer than its line its word spaces stay places to
                  // break, so no line starts with the separator and no
                  // word is cut (PM decision 124). Read as the plain words.
                  KeptText(
                    trCopy(context, subtitle),
                    semanticsLabel: trCopy(context, subtitle),
                    style: t.geist(15, 450, color: t.secondary),
                  ),
                ],
                const SizedBox(height: DjlSpace.md),
                ReferenceBlock(reference: _trip.id),
                ..._supplierReferences(),
                const SizedBox(height: DjlSpace.lg),
                // Section titles keep the 1.5x title cap (PM decision 124)
                // and never render smaller than the labels they introduce
                // (PM decisions 132 (19) and 134 (1)).
                SectionHead(
                  'Booking details',
                  labels: view?.receiptLabels(t) ?? receiptSectionLabels(t),
                ),
                const SizedBox(height: DjlSpace.xxs),
                if (view != null)
                  // The kind draws its own booking details (the dated
                  // route); a cancelled or declined trip's dates are struck
                  // and its route muted (mobile.md 6.11, 6.13).
                  ...view.tripSectionsFor(
                    context,
                    _trip,
                    tripSectionsState(_trip),
                  )
                else
                  const UnsupportedKindNotice(unsupportedKindMessage),
                if (details['passengerName'] case final String traveler) ...[
                  // A rental's sections close on its cancellation timeline
                  // (or its counter charges), not on a line, so its Lead
                  // driver keeps the receipt's section gap after it and
                  // never reads as the timeline's last step (PM decision
                  // 132 (19)). Stays and flights close on their own lines.
                  if (OfferKind.tryParse(_trip.kind) == OfferKind.car)
                    const SizedBox(
                      key: ValueKey('receipt-traveler-gap'),
                      height: DjlSpace.lg,
                    ),
                  LedgerRow.text(view?.travelerLabel ?? 'Traveler', traveler),
                ],
              ],
            ),
          ),
          // The seam between the face and the money stub.
          const Hairline(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: ReceiptStub(
              trip: _trip,
              muted: cancelled,
              showRefunded: !_tracksRefund,
              paymentReserve: _paymentReserve,
            ),
          ),
        ],
      ),
    );
  }

  /// The Cancellation document: what cancelling costs now, read before the
  /// "Review cancellation" tap, the generic terms once, and any refusal under
  /// the button. It keeps its slot below the ticket in every state, only its
  /// content changing (PM decision 120): a pending, held or declined
  /// booking keeps its terms here as the record; a confirmed one adds what
  /// cancelling costs now and "Review cancellation"; a cancelled one, or one
  /// whose cancellation is pending, drops the forward-looking terms (PM
  /// decision 129 (11)). A kind this build cannot show has none.
  Widget? _cancellationDocument(BuildContext context) {
    final view = offerKindView(_trip.kind);
    if (view == null) return null;
    final t = DjlType.of(context);
    final details = _trip.details;
    // Read on the app's clock: a tier, or a booked deadline, that has passed
    // since the trip was fetched is never shown as still in force.
    final now = nowIn(context);
    final status = _showsCancellation ? cancellationStatusOf(details) : null;
    final cancellingNow = status == null
        ? const <Widget>[]
        : _cancellationNow(context, view, status, now);
    final bookedDeadline =
        cancellingNow.isEmpty &&
        _showsCancellation &&
        details['cancellationDeadline'] is String &&
        stillAhead(details['cancellationDeadlineAt'], now);
    // The generic terms look forward ("Cancel before the deadline …"), so
    // a cancelled booking, or one whose cancellation is on its way, no
    // longer shows them (PM decision 129 (11)).
    final showTerms =
        !_cancelledOrCancelling && !hidesGenericTerms(status, now: now);
    // In their place, one sentence says where the booking stands, so the
    // document keeps its slot with something to read (PM decision 130 (1)).
    final closing = receiptClosingSentence(_trip.status);
    // A kind whose booking details already head their tiers "Cancellation"
    // (the car timeline) is not headed twice.
    final heading = !(view.tripSectionsShowCancellation && _showsCancellation);
    final problem = _flow.problem;
    return DjlDocument(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (heading) ...[
            // Section titles keep the 1.5x title cap, so "Cancellation"
            // never breaks inside the word (PM decision 124), and never
            // render smaller than the labels they introduce (PM decisions
            // 132 (19) and 134 (1)).
            SectionHead('Cancellation', labels: receiptSectionLabels(t)),
            const SizedBox(height: DjlSpace.sm),
          ],
          if (cancellingNow.isNotEmpty)
            Semantics(
              container: true,
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: cancellingNow,
              ),
            ),
          if (bookedDeadline)
            LedgerRow.text(
              'Cancel before',
              [
                formatLocalTime(details['cancellationDeadline'] as String),
                if (details['cancellationTimeZone'] case final String zone)
                  '(${zonePlace(zone)})',
              ].join(' '),
            ),
          if (closing != null)
            Text(
              trCopy(context, closing),
              key: receiptClosingKey,
              style: t.geist(14.5, 430, height: 1.45, color: t.secondary),
            ),
          if (showTerms) ...[
            if (cancellingNow.isNotEmpty || bookedDeadline)
              const SizedBox(height: DjlSpace.sm),
            // Drawn as written; its units ("USD 25.00", "24 hours") bound
            // only where a line would split one, as on the offer and at
            // checkout (PM decisions 93 and 124).
            KeptText(
              trCopy(context, _trip.terms),
              style: t.geist(14.5, 430, height: 1.45, color: t.secondary),
              binding: KeptBinding.sentence,
              plainWhenSafe: true,
            ),
          ],
          if (_canCancel) ...[
            const SizedBox(height: DjlSpace.md),
            // The pill keeps the 1.5x title cap, so "cancellation" never
            // breaks inside the word (PM decisions 124 and 125, item 8).
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: titleTextScaleCap,
              child: ListenableBuilder(
                listenable: _cancelGate,
                builder: (context, _) => DjlPill(
                  'Review cancellation',
                  tone: PillTone.outline,
                  expand: true,
                  busy: _flow.requesting,
                  focusNode: _reviewFocus,
                  onPressed: _working || _cancelGate.waiting
                      ? null
                      : _requestQuote,
                ),
              ),
            ),
          ],
          if (problem != null) ...[
            const SizedBox(height: DjlSpace.sm),
            FailureNotice(problem),
          ],
          if (_sheet == null) RetryWait(_cancelGate),
        ],
      ),
    );
  }

  /// What cancelling costs right now, from Trip.details.cancellation. A tier
  /// whose deadline has passed at [now] reads as ended (once: a kind whose
  /// booking details show the tiers already says so there).
  List<Widget> _cancellationNow(
    BuildContext context,
    OfferKindView view,
    CancellationStatus status,
    DateTime now,
  ) {
    final t = DjlType.of(context);
    if (hasEnded(status, now) && status.tierValue != null) {
      if (view.tripSectionsShowCancellation) return const [];
      return [
        TierBlock(
          cancellationEndedSentence(
            status,
            deadlineText(_trip.details, status.deadlineAt!),
            hint: refreshStatusHint,
          ),
          tier: TierTone.ended,
        ),
      ];
    }
    String until(String? deadlineAt) => deadlineAt == null
        ? ''
        : ' until ${view.cancellationDeadline(_trip.details, status.tier, deadlineAt)}';
    final fee = money(status.feeMinor ?? 0, _trip.currency);
    final line = switch (status.tierValue) {
      CancellationTier.free => (
        'Free${until(status.deadlineAt)}',
        TierTone.free,
      ),
      CancellationTier.fee => (
        '$fee fee${until(status.deadlineAt)}',
        TierTone.fee,
      ),
      CancellationTier.late => (
        '$fee late fee${until(status.deadlineAt)}',
        TierTone.late,
      ),
      CancellationTier.none => ('Not available online', TierTone.none),
      null => null,
    };
    if (line == null) return const [];
    return [
      Text(
        trCopy(context, 'Cancelling now'),
        style: t.geist(13, 600, height: 1.3, color: t.secondary),
      ),
      const SizedBox(height: 6),
      TierBlock(line.$1, tier: line.$2),
      if (status.tierValue == CancellationTier.late) ...[
        const SizedBox(height: DjlSpace.xs),
        Text(
          trCopy(context, 'The free cancellation window has ended.'),
          style: t.geist(14, 500, height: 1.35, color: t.secondary),
        ),
      ],
    ];
  }
}
