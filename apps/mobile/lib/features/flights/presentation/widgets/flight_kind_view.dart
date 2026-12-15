import 'package:djl_travel/core/i18n.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/offer_kind.dart';
import '../../../../core/travel_format.dart' show durationText, shortDay;
import '../../../../shared/offer_kinds/offer_kind_view.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/travel_widgets.dart';
import '../../../../ui/ui.dart'
    show
        CancellationTimeline,
        DatedRoute,
        DjlColor,
        DjlRadius,
        DjlSpace,
        DjlType,
        Hairline,
        KeptText,
        PhraseText,
        LedgerRow,
        RouteAnchor,
        TierTone,
        TimelineStep;
import 'fare_view.dart';

class FlightKindView extends OfferKindView {
  const FlightKindView();

  @override
  OfferKind get kind => OfferKind.flight;
  @override
  TravelIconData get icon => TravelIcons.flight;
  @override
  String get detailsTitle => 'Fare details';
  @override
  String get unitPriceLabel => 'Per passenger, per segment';
  @override
  String get totalLabel => 'Trip total';
  @override
  String get chooseAnotherLabel => 'Back to flight search';
  @override
  String get pendingStatusLabel => 'Ticket issuance pending';
  @override
  bool get hasPayAtProperty => false;

  /// "Round trip · 1 passenger" under the trip total (PM decision 92), as
  /// the price stub reads it.
  @override
  String? totalCaption(Offer offer) => fareStubCaption(offer);

  /// Fare detail (docs/design/mobile.md 6.8): the route panel (the fare
  /// name and party over the read-only route head), a stop timeline per
  /// leg, and "Your fare" (Cabin, Baggage, Passengers). The page around it
  /// adds the carrier, the price details, the cancellation terms and the
  /// price stub.
  @override
  List<Widget> offerSections(BuildContext context, Offer offer) {
    final details = offer.details;
    final segments = offerSegments(details).toList();
    final cabin = details['cabin'];
    final baggage = details['baggage'];
    return [
      FareRoutePanel(offer: offer),
      for (final (index, segment) in segments.indexed) ...[
        const SizedBox(height: DjlSpace.xxl),
        FareTimeline(index: index, segment: segment),
      ],
      const SizedBox(height: DjlSpace.xxl),
      const Heading('Your fare'),
      const SizedBox(height: DjlSpace.xxs),
      if (cabin is String) LedgerRow.text('Cabin', cabin),
      if (baggage is String) LedgerRow.text('Baggage', baggage),
      LedgerRow.text('Passengers', '${details['passengers'] ?? 1}'),
    ];
  }

  /// The fare detail's "Cancellation" section (mobile.md 6.8), which then
  /// sits before "Price details": the timeline of the steps this fare
  /// carries, as the stay detail draws its own (6.7):
  ///
  /// - "When you book": the trip total, paid online.
  /// - "Cancelling now": the tier in force, worded and toned exactly as the
  ///   price details tier ([cancellationSummary]) on the Lemon dot with an
  ///   Ink ring; a late tier's "Free cancellation has ended." reads above
  ///   the timeline, where the generic terms (hidden for it) would be. Once
  ///   the deadline has passed on the open page the step reads the exact
  ///   ended sentence, in place, and no tier is marked as in force.
  /// - "Departure": the outbound departure in its airport's wall time and
  ///   place, the end every flight tier runs to; left out for tier none,
  ///   which has no deadline.
  ///
  /// The section is the one live region (OfferDetails), so the timeline is
  /// built with `live: false`. Without a tier this build can read there is
  /// no section: the generic terms stand alone under the price, and no
  /// dated promise is made.
  @override
  Widget? offerCancellationTimeline(
    BuildContext context,
    Offer offer,
    DateTime now,
  ) {
    final summary = cancellationSummary(
      offer.details,
      cancellationStatusOf(offer.details),
      offer.currency,
      now,
      refundable: offer.capabilities.contains('cancel'),
    );
    if (summary == null) return null;
    final ended = summary.tone == TierTone.ended;
    final departure = summary.tone == TierTone.none
        ? null
        : departureWhen(offerSegments(offer.details).firstOrNull);
    return FareCancellation(
      note: summary.note,
      steps: [
        TimelineStep(
          when: whenYouBookLabel,
          what: paidOnline(money(offer.totalMinor, offer.currency)),
        ),
        TimelineStep(
          when: cancellingNowLabel,
          what: summary.sentence,
          tier: summary.tone,
          current: !ended,
        ),
        if (departure != null)
          TimelineStep(when: departureLabel, what: departure),
      ],
    );
  }

  /// The timeline's step labels, as the stay detail's (mobile.md 6.7).
  static const whenYouBookLabel = 'When you book';
  static const cancellingNowLabel = 'Cancelling now';
  static const departureLabel = 'Departure';

  /// "USD 481.50 paid online": what "When you book" costs.
  static String paidOnline(String amount) => '$amount paid online';

  /// "Sun, Feb 7, 2027 · 09:30 (Toronto time)": [segment]'s departure in its
  /// airport's wall time and place, or null without a departure time. An
  /// absolute instant (ending in Z) has no place of its own and reads in
  /// the device's zone, unlabelled, as a deadline does ([deadlineText]).
  static String? departureWhen(Map<String, dynamic>? segment) {
    final local = segment?['departureLocal'];
    if (local is! String || wallTime(local) == null) return null;
    if (local.endsWith('Z') || local.endsWith('z')) {
      return formatLocalTime(local);
    }
    final zone = segment!['departureTimeZone'];
    return '${formatLocalTime(local)} '
        '(${zonePlace(zone is String ? zone : null)})';
  }

  @override
  List<Widget> tripSections(BuildContext context, Trip trip) =>
      tripSectionsFor(context, trip, TripSectionsState.live);

  /// The receipt's booking details (mobile.md 6.11): each leg under its
  /// label ("Outbound · YYZ to BZE") as the receipt's dated route
  /// ([FlightTripLegs]), then Passengers and Baggage. A cancelled trip's
  /// routes are struck and muted ([DatedRoute.struck], 6.11 and 6.13); a
  /// live or pending one is drawn as booked.
  @override
  List<Widget> tripSectionsFor(
    BuildContext context,
    Trip trip,
    TripSectionsState state,
  ) => [
    FlightTripLegs(details: trip.details, struck: state.cancelled),
    BookingLine('Passengers', '${trip.details['passengers'] ?? 1}'),
    if (trip.details['baggage'] case final String baggage)
      BookingLine('Baggage', baggage),
  ];
}

Iterable<Map<String, dynamic>> offerSegments(Map<String, dynamic> details) {
  final segments = details['segments'];
  return segments is List
      ? segments.whereType<Map<String, dynamic>>()
      : const [];
}

/// The fare detail's cancellation timeline
/// ([FlightKindView.offerCancellationTimeline]): a late tier's [note] in the
/// place of the generic terms, then the [steps] as one [CancellationTimeline]
/// that is not its own live region (the section around it is).
class FareCancellation extends StatelessWidget {
  const FareCancellation({required this.steps, this.note, super.key});

  final List<TimelineStep> steps;

  /// "Free cancellation has ended." under a late tier.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final note = this.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (note != null) ...[
          Text(trCopy(context, note), style: t.geist(15, 450, height: 1.45)),
          const SizedBox(height: 14),
        ],
        CancellationTimeline(live: false, steps: steps),
      ],
    );
  }
}

/// A flight trip's legs on the receipt: per leg its label ("Outbound · YYZ
/// to BZE", exact), the [DatedRoute] from the departure to the arrival (the
/// airport code over the local time, the day under it, and the flight time
/// on the line, as checkout's face draws a leg), then its stops ("Nonstop")
/// or its layover ("Layover in MIA · 1 h 35 min") and the places its times
/// are shown in ("Times shown in Toronto time and Belize time"). Legs sit
/// apart under a hairline. A segment without local times keeps its label
/// and its lines, with no invented route.
///
/// The days leave out the year, as the ticket's anchors do, so a long flight
/// time still fits on the line between the two ends at 100% text.
///
/// [struck] is a cancelled trip: the routes struck and muted, the labels in
/// Secondary ink.
class FlightTripLegs extends StatelessWidget {
  const FlightTripLegs({required this.details, this.struck = false, super.key});

  final Map<String, dynamic> details;
  final bool struck;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final segments = offerSegments(details).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, segment) in segments.indexed) ...[
          if (index > 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: DjlSpace.md),
              child: Hairline(),
            )
          else
            const SizedBox(height: DjlSpace.sm),
          Semantics(
            header: true,
            child: Text(
              trCopy(context, legLabel(index, segment)),
              style: t.headline.copyWith(
                color: struck ? t.secondary : DjlColor.ink,
              ),
            ),
          ),
          const SizedBox(height: DjlSpace.sm),
          if (_route(segment) case final route?) ...[
            route,
            const SizedBox(height: DjlSpace.xs),
          ],
          // The layover's duration and each zone keep their units together
          // (PM decision 132 (7)).
          KeptText(
            trCopy(context, _stops(segment)),
            style: t.caption,
            plainWhenSafe: true,
          ),
          if (_zones(segment) case final zones?)
            PhraseText(zones, style: t.caption, phrases: [PhraseText.zones]),
        ],
        const SizedBox(height: DjlSpace.sm),
      ],
    );
  }

  DatedRoute? _route(Map<String, dynamic> segment) {
    final depart = wallTime(segment['departureLocal']);
    final arrive = wallTime(segment['arrivalLocal']);
    if (depart == null || arrive == null) return null;
    final minutes = segment['durationMinutes'];
    return DatedRoute(
      from: RouteAnchor(
        label: '${segment['origin'] ?? ''}',
        value: depart.clock,
        detail: shortDay(depart.day),
      ),
      to: RouteAnchor(
        label: '${segment['destination'] ?? ''}',
        value: arrive.clock,
        detail: shortDay(arrive.day),
      ),
      span: minutes is int && minutes > 0
          ? durationText(minutes)
          : stopsSentence(segment),
      struck: struck,
    );
  }

  /// "Times shown in Toronto time and Belize time" (one place when both
  /// ends share it), or null when the segment names no zone. Each place
  /// stays whole on its line ([PhraseText.zones]).
  static String? _zones(Map<String, dynamic> segment) {
    final places = <String>{
      for (final key in const ['departureTimeZone', 'arrivalTimeZone'])
        if (segment[key] case final String zone when zone.isNotEmpty)
          zonePlace(zone),
    };
    if (places.isEmpty) return null;
    return 'Times shown in ${places.join(' and ')}';
  }

  /// "Nonstop", "1 stop · MIA", or the layover as fare detail words it.
  static String _stops(Map<String, dynamic> segment) {
    final layover = stopCodes(segment);
    final minutes = segment['layoverMinutes'];
    if (layover.isEmpty) return stopsSentence(segment);
    return minutes is int
        ? 'Layover in ${layover.first} · ${durationText(minutes)}'
        : 'Layover in ${layover.first}';
  }
}

/// The route panel at the head of fare detail (Desk, 24 radius, as the stay
/// route panel): the fare name with the flight glyph and the party, then
/// the route head read-only.
class FareRoutePanel extends StatelessWidget {
  const FareRoutePanel({required this.offer, super.key});

  final Offer offer;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final details = offer.details;
    final first = offerSegments(details).firstOrNull ?? const {};
    String? text(Object? value) =>
        value is String && value.isNotEmpty ? value : null;
    final count = details['passengers'];
    final party = count is int && count > 1
        ? '$count passengers'
        : '1 passenger';
    final cabin = text(details['cabin']);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: DjlColor.desk,
        borderRadius: BorderRadius.circular(DjlRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                if (cabin != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const TravelIcon(
                        TravelIcons.flight,
                        size: 18,
                        color: DjlColor.ink,
                        strokeWidth: 1.7,
                        scaleWithText: true,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          trCopy(context, cabin),
                          style: t.geist(16, 650),
                        ),
                      ),
                    ],
                  ),
                Text(
                  trCopy(context, party),
                  style: t.geist(14, 520, color: t.secondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          RouteBoard(
            origin: '${first['origin'] ?? details['origin'] ?? ''}',
            destination:
                '${first['destination'] ?? details['destination'] ?? ''}',
            originName: text(first['originLabel']),
            destinationName: text(first['destinationLabel']),
          ),
        ],
      ),
    );
  }
}
