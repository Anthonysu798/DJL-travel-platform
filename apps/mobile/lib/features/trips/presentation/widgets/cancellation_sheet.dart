/// The cancellation quote sheet (docs/design/mobile.md 6.13): a protected
/// money decision bound to one server quote. The receipt owns the state
/// ([CancellationFlow]); the sheet only reads it, so the receipt's deadline
/// watch and single flight govern what the sheet shows.
library;

import 'package:djl_travel/core/travel_navigation.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/retry_gate.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/offer_kinds/offer_kind_view.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../shared/widgets/travel_widgets.dart' show money;
import '../../../../ui/shell/sheets.dart' show DjlModalSheetRoute;
import '../../../../ui/ui.dart';
import '../view_models/trip_stub_facts.dart';
import 'receipt_parts.dart' show FailureNotice;

/// The sentence that replaces the sheet's actions when its quote expires
/// while it is open.
const cancellationQuoteExpired =
    'This cancellation quote expired. Review cancellation again to see the current fee.';

/// Where one trip's cancellation stands: the quote it is bound to and the
/// request in flight. The receipt changes it; the sheet and the receipt's
/// "Review cancellation" read it.
class CancellationFlow extends ChangeNotifier {
  CancellationQuote? _quote;
  bool _requesting = false;
  bool _confirming = false;
  bool _expired = false;
  Object? _sheetProblem;
  Object? _problem;

  /// The open quote, or null.
  CancellationQuote? get quote => _quote;

  /// A quote request is in flight (progress inside the pill).
  bool get requesting => _requesting;

  /// A confirmed cancellation is on its way to the server, which alone
  /// decides whether the quote was still valid: the sheet cannot be
  /// dismissed and Back is held.
  bool get confirming => _confirming;

  /// The open quote expired while the sheet was showing it.
  bool get expired => _expired;

  /// An uncertain confirm failure, shown in the sheet beside the same
  /// confirm (the quote is kept).
  Object? get sheetProblem => _sheetProblem;

  /// A refusal shown on the receipt under "Review cancellation".
  Object? get problem => _problem;

  bool get busy => _requesting || _confirming;

  bool _reading = false;

  /// The receipt is reading the trip again: a new quote waits for that
  /// answer, which may be a newer version (and then closes the sheet).
  bool get reading => _reading;

  set reading(bool value) {
    if (value == _reading) return;
    _reading = value;
    notifyListeners();
  }

  void requestStarted() {
    _requesting = true;
    _problem = null;
    _sheetProblem = null;
    notifyListeners();
  }

  void quoted(CancellationQuote quote) {
    _quote = quote;
    _requesting = false;
    _expired = false;
    notifyListeners();
  }

  void confirmStarted() {
    _confirming = true;
    _sheetProblem = null;
    _problem = null;
    notifyListeners();
  }

  /// The cancellation was confirmed: the quote is spent.
  void confirmed() {
    _confirming = false;
    _quote = null;
    _expired = false;
    notifyListeners();
  }

  /// A refusal: the quote is cleared and [problem] shows on the receipt.
  void refused(Object problem) {
    _requesting = false;
    _confirming = false;
    _quote = null;
    _expired = false;
    _problem = problem;
    notifyListeners();
  }

  /// An uncertain failure of the confirm: the quote is kept and the same
  /// confirm stays available.
  void uncertain(Object problem) {
    _confirming = false;
    _sheetProblem = problem;
    notifyListeners();
  }

  /// The open quote expired: the sheet replaces its actions in place.
  void expire() {
    _expired = true;
    _sheetProblem = null;
    notifyListeners();
  }

  /// Keep booking (the button, a swipe down, the scrim or Back): the quote
  /// is cleared; a refusal already shown on the receipt stays.
  void keep() {
    _quote = null;
    _expired = false;
    _sheetProblem = null;
    notifyListeners();
  }
}

/// The sheet's route: a modal bottom sheet over the receipt (iOS: with its
/// grabber at content height; Android: the Material modal bottom sheet with
/// predictive Back and its preview, PM decision 105). Swipe down, the scrim
/// and Back keep the booking, except while a confirm is in flight, when the
/// sheet cannot be dismissed.
ModalBottomSheetRoute<void> cancellationSheetRoute(
  BuildContext context, {
  required CancellationFlow flow,
  required Trip trip,
  required RetryGate gate,
  required VoidCallback onConfirm,
  required VoidCallback onKeep,
  required VoidCallback onReview,
}) {
  final navigator = travelNavigator(context);
  final localizations = MaterialLocalizations.of(context);
  return DjlModalSheetRoute<void>(
    builder: (context) => CancellationSheet(
      flow: flow,
      trip: trip,
      gate: gate,
      onConfirm: onConfirm,
      onKeep: onKeep,
      onReview: onReview,
    ),
    capturedThemes: InheritedTheme.capture(
      from: context,
      to: navigator.context,
    ),
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: DjlColor.paper,
    elevation: 0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(DjlRadius.ticket),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    constraints: const BoxConstraints(maxWidth: 640),
    modalBarrierColor: DjlColor.ink.withValues(alpha: .32),
    barrierLabel: trCopy(context, localizations.scrimLabel),
    barrierOnTapHint: localizations.scrimOnTapHint(
      localizations.bottomSheetLabel,
    ),
    sheetAnimationStyle: DjlMotion.reduced(context)
        ? AnimationStyle.noAnimation
        : null,
  );
}

/// What the sheet shows of the [CancellationFlow] in one frame.
@immutable
class _SheetView {
  const _SheetView({
    required this.quote,
    required this.expired,
    required this.confirming,
    required this.requesting,
    required this.reading,
    required this.sheetProblem,
    required this.held,
  });

  _SheetView.of(CancellationFlow flow, RetryGate gate)
    : quote = flow.quote,
      expired = flow.expired,
      confirming = flow.confirming,
      requesting = flow.requesting,
      reading = flow.reading,
      sheetProblem = flow.sheetProblem,
      held = gate.waiting;

  final CancellationQuote? quote;
  final bool expired;
  final bool confirming;
  final bool requesting;
  final bool reading;
  final Object? sheetProblem;
  final bool held;

  bool get busy => requesting || confirming;

  /// This view while its quote was open, for the room the open quote's
  /// actions (Confirm cancellation and Keep booking) took.
  _SheetView get asLive => _SheetView(
    quote: quote,
    expired: false,
    confirming: false,
    requesting: false,
    reading: false,
    sheetProblem: null,
    held: held,
  );

  /// This view once its quote has expired, for the room the expired
  /// actions take.
  _SheetView get asExpired => _SheetView(
    quote: quote,
    expired: true,
    confirming: false,
    requesting: false,
    reading: false,
    sheetProblem: null,
    held: held,
  );
}

/// The quote: its title, a small stub naming the trip, the fee tier (cars),
/// the fee, the refund to the original payment under the double rule, the
/// tier sentence and the quote's expiry stamp (no countdown). The stacked
/// actions, Ink "Confirm cancellation" and outline "Keep booking", stay
/// pinned under the content below 150% text; from 150% they join the end
/// of the sheet's scroll, after the fee and the refund (PM decision 100). An expired quote
/// swaps the actions in place for the expired sentence and "Review
/// cancellation"; Retry-After waits sit under the actions.
///
/// A closing sheet stays frozen as it was when it began to close, until
/// its route is gone (PM decision 120, as checkout under decision 106): a
/// confirmed cancellation leaves with its quote and its busy "Confirm
/// cancellation", never with "Review cancellation" or an empty body, while
/// the receipt under it already shows the cancelled trip.
class CancellationSheet extends StatefulWidget {
  const CancellationSheet({
    required this.flow,
    required this.trip,
    required this.gate,
    required this.onConfirm,
    required this.onKeep,
    required this.onReview,
    super.key,
  });

  final CancellationFlow flow;
  final Trip trip;
  final RetryGate gate;
  final VoidCallback onConfirm;
  final VoidCallback onKeep;
  final VoidCallback onReview;

  @override
  State<CancellationSheet> createState() => _CancellationSheetState();
}

class _CancellationSheetState extends State<CancellationSheet> {
  /// What the sheet showed in its last frame while its route was open.
  _SheetView? _shown;

  /// The last open (unexpired) quote the sheet showed, whose actions' room
  /// an expired quote keeps.
  _SheetView? _live;

  /// The view for this frame: the flow as it stands while the route is
  /// open; once the route is closing (popped or removed, still animating
  /// out), the view it last showed.
  _SheetView _view(BuildContext context) {
    final route = ModalRoute.of(context);
    final closing = route != null && !route.isActive;
    final shown = _shown;
    if (closing && shown != null) return shown;
    return _shown = _SheetView.of(widget.flow, widget.gate);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.flow, widget.gate]),
      builder: (context, _) {
        final view = _view(context);
        if (view.quote != null && !view.expired) _live = view;
        final confirming = view.confirming;
        final quote = view.quote;
        final bottom = MediaQuery.viewPaddingOf(context).bottom;
        final unpinned = djlUnpins(context);
        final actions = Padding(
          padding: EdgeInsets.fromLTRB(
            DjlSpace.gutter,
            DjlSpace.xs,
            DjlSpace.gutter,
            DjlSpace.md + bottom,
          ),
          child: ReserveRoom(
            // Pinned under the content below 150% text or joined to the
            // scroll from 150%, the action area keeps the room of the taller
            // of the open quote's actions (Confirm cancellation and Keep
            // booking) and the expired quote's (its sentence and "Review
            // cancellation"), so the sheet keeps its height when they swap
            // and the title, the trip and the money rows never move (PM
            // decisions 120, 129 (11) and 134 (1)).
            reserve: quote == null
                ? null
                : _Actions(
                    view: view.expired
                        ? (_live ?? view.asLive)
                        : view.asExpired,
                    gate: widget.gate,
                    onConfirm: widget.onConfirm,
                    onKeep: widget.onKeep,
                    onReview: widget.onReview,
                    reserve: true,
                  ),
            child: _Actions(
              view: view,
              gate: widget.gate,
              onConfirm: widget.onConfirm,
              onKeep: widget.onKeep,
              onReview: widget.onReview,
            ),
          ),
        );
        final body = Padding(
          padding: const EdgeInsets.fromLTRB(
            DjlSpace.gutter,
            DjlSpace.xs,
            DjlSpace.gutter,
            DjlSpace.md,
          ),
          child: quote == null
              ? const SizedBox(height: DjlSpace.xl)
              : _QuoteBody(
                  trip: widget.trip,
                  quote: quote,
                  expired: view.expired,
                ),
        );
        final content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Grabber(),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [body, if (unpinned) actions],
                ),
              ),
            ),
            if (!unpinned) actions,
          ],
        );
        // While the confirm is in flight the sheet stays: Back and the scrim
        // are held, and a drag on the sheet is absorbed here before the
        // sheet's own drag can take it.
        return PopScope(
          canPop: !confirming,
          child: GestureDetector(
            excludeFromSemantics: true,
            onVerticalDragStart: confirming ? (_) {} : null,
            onVerticalDragUpdate: confirming ? (_) {} : null,
            onVerticalDragEnd: confirming ? (_) {} : null,
            child: content,
          ),
        );
      },
    );
  }
}

/// The grabber of the sheet: decorative (Keep booking, the scrim and Back
/// are the accessible ways out).
class _Grabber extends StatelessWidget {
  const _Grabber();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Center(
        child: Container(
          width: 36,
          height: 5,
          decoration: BoxDecoration(
            color: djlHighContrast(context)
                ? DjlColor.control
                : DjlColor.ink.withValues(alpha: .18),
            borderRadius: BorderRadius.circular(DjlRadius.pill),
          ),
        ),
      ),
    ),
  );
}

class _QuoteBody extends StatelessWidget {
  const _QuoteBody({
    required this.trip,
    required this.quote,
    required this.expired,
  });

  final Trip trip;
  final CancellationQuote quote;

  /// An expired quote no longer says what cancelling costs: its tier
  /// sentence turns muted in its block's room, so the "Quote expires"
  /// stamp and everything under it stay where they were and only the
  /// actions swap (PM decisions 120 and 129 (11)).
  final bool expired;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final view = offerKindView(trip.kind);
    final tier = view?.cancellationTier(trip, quote);
    final sentence = _tierSentence(view, trip, quote);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          header: true,
          namesRoute: true,
          child: FitText.title(
            trCopy(context, 'Cancellation quote'),
            style: t.title2,
          ),
        ),
        const SizedBox(height: DjlSpace.md),
        _TripLine(trip: trip),
        const SizedBox(height: DjlSpace.sm),
        if (tier != null) LedgerRow.text('Fee tier', tier),
        LedgerRow('Fee', money(quote.feeMinor, quote.currency)),
        LedgerTotal(
          'Refund to original payment',
          money(quote.refundMinor, quote.currency),
        ),
        if (sentence != null) ...[
          const SizedBox(height: DjlSpace.md),
          // The tier block and its muted form keep the room of the taller
          // of the two, so the expiry never resizes it (PM decision 134
          // (1)).
          if (expired)
            ReserveRoom(
              reserve: TierBlock(sentence.$1, tier: sentence.$2),
              child: _MutedTier(sentence.$1, tier: sentence.$2),
            )
          else
            ReserveRoom(
              reserve: _MutedTier(sentence.$1, tier: sentence.$2),
              child: TierBlock(sentence.$1, tier: sentence.$2),
            ),
        ],
        const SizedBox(height: DjlSpace.sm),
        StampRow(
          label: 'Quote expires',
          value: zonedInstantTime(quote.expiresAt, detailsZone(trip.details)),
        ),
      ],
    );
  }

  /// The quote's tier in the receipt's own words ("USD 25.00 fee until
  /// …"), toned as the web tones it; null for a tier this build cannot name.
  static (String, TierTone)? _tierSentence(
    OfferKindView? view,
    Trip trip,
    CancellationQuote quote,
  ) {
    final until = view == null
        ? ''
        : ' until ${view.cancellationDeadline(trip.details, quote.tier, quote.deadlineAt)}';
    final fee = money(quote.feeMinor, quote.currency);
    return switch (quote.tierValue) {
      CancellationTier.free => ('Free$until', TierTone.free),
      CancellationTier.fee => ('$fee fee$until', TierTone.fee),
      CancellationTier.late => ('$fee late fee$until', TierTone.late),
      _ => null,
    };
  }
}

/// The key of an expired quote's muted tier sentence.
const cancellationMutedTierKey = ValueKey('cancellation-quote-muted-tier');

/// An expired quote's tier sentence, muted: the [TierBlock]'s shape and
/// words in Secondary on the Desk tone, so it no longer reads as a price in
/// force. The sheet keeps the tier block's room around it ([ReserveRoom]),
/// so nothing under it moves when the quote expires.
class _MutedTier extends StatelessWidget {
  const _MutedTier(this.text, {required this.tier});

  final String text;
  final TierTone tier;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final color = t.secondary;
    final style = t.geist(15, 540, height: 1.35, color: color);
    final icon = switch (tier) {
      TierTone.free => TravelIcons.included,
      TierTone.fee || TierTone.late || TierTone.ended => TravelIcons.fee,
      TierTone.none => TravelIcons.excluded,
    };
    return Container(
      key: cancellationMutedTierKey,
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 16, 12),
      decoration: BoxDecoration(
        color: DjlColor.desk,
        borderRadius: BorderRadius.circular(DjlRadius.control),
        border: djlHighContrast(context)
            ? Border.all(color: DjlColor.control)
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LineGlyph(
            icon,
            size: 16,
            line: style,
            color: color,
            strokeWidth: 1.8,
          ),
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
      ),
    );
  }
}

/// The small stub naming the trip: its kind glyph, title and dates.
class _TripLine extends StatelessWidget {
  const _TripLine({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final start = parseTripDate(trip.details['startDate'] as String?);
    final end = parseTripDate(trip.details['endDate'] as String?);
    final dates = start == null
        ? null
        : end == null || end == start
        ? monthDay(start)
        : compactRange(start, end);
    final titleStyle = t.geist(16, 650, height: 1.3);
    return MergeSemantics(
      child: DjlStub(
        radius: DjlRadius.control,
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LineGlyph(
              offerKindView(trip.kind)?.icon ?? TravelIcons.receipt,
              size: 20,
              line: titleStyle,
              color: DjlColor.ink,
              strokeWidth: TravelIcons.restStroke,
            ),
            const SizedBox(width: DjlSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The trip's name wraps between words; a word wider than
                  // the stub is set smaller rather than broken (PM
                  // decision 124).
                  FitText(trCopy(context, trip.title), style: titleStyle),
                  if (dates != null)
                    KeptText(
                      trCopy(context, dates),
                      style: t.caption,
                      plainWhenSafe: true,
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

class _Actions extends StatelessWidget {
  const _Actions({
    required this.view,
    required this.gate,
    required this.onConfirm,
    required this.onKeep,
    required this.onReview,
    this.reserve = false,
  });

  final _SheetView view;
  final RetryGate gate;
  final VoidCallback onConfirm;
  final VoidCallback onKeep;
  final VoidCallback onReview;

  /// Laid out for its room only ([ReserveRoom]): never focused, read or
  /// pressed.
  final bool reserve;

  @override
  Widget build(BuildContext context) {
    if (reserve) {
      return ExcludeFocus(
        child: ExcludeSemantics(
          child: _Actions(
            view: view,
            gate: gate,
            onConfirm: onConfirm,
            onKeep: onKeep,
            onReview: onReview,
          ),
        ),
      );
    }
    final held = view.held;
    if (view.expired || view.quote == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (view.expired) ...[
            const InlineNotice(
              cancellationQuoteExpired,
              tone: DjlTone.warning,
              icon: TravelIcons.time,
            ),
            const SizedBox(height: DjlSpace.sm),
          ],
          DjlPill(
            'Review cancellation',
            large: true,
            expand: true,
            busy: view.requesting,
            onPressed: view.busy || view.reading || held ? null : onReview,
          ),
          RetryWait(gate),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (view.sheetProblem case final Object problem) ...[
          FailureNotice(problem),
          const SizedBox(height: DjlSpace.sm),
        ],
        DjlPill(
          'Confirm cancellation',
          large: true,
          expand: true,
          busy: view.confirming,
          onPressed: view.busy || held ? null : onConfirm,
        ),
        const SizedBox(height: DjlSpace.xs),
        DjlPill(
          'Keep booking',
          tone: PillTone.outline,
          large: true,
          expand: true,
          onPressed: view.confirming ? null : onKeep,
        ),
        RetryWait(gate),
      ],
    );
  }
}
