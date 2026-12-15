/// One trip on My Trips: the design system's date gutter and trip stub card
/// filled from the trip (docs/design/mobile.md 6.12).
library;

import 'package:djl_travel/core/i18n.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/travel_icons.dart';
import '../../../../shared/offer_kinds/offer_kind_view.dart';
import '../../../../shared/widgets/travel_widgets.dart' show money;
import '../../../../ui/ui.dart';
import '../view_models/trip_labels.dart';
import '../view_models/trip_stub_facts.dart';

/// Announce the translated booking state, preserving the supplier's name
/// (which may itself contain punctuation) and the two route anchors.
String tripActionLabel(BuildContext context, Trip trip, TripStubFacts facts) {
  final refund = refundLabel(trip);
  return [
    trCopy(context, 'View trip: {0}').replaceFirst('{0}', trip.title),
    trCopy(context, tripStatus(trip)),
    if (refund != null) trCopy(context, refund),
    if (facts.hasRoute)
      trCopy(context, '{0} to {1}')
          .replaceFirst('{0}', trCopy(context, facts.from!))
          .replaceFirst('{1}', trCopy(context, facts.to!)),
  ].join(', ');
}

/// A trip stub: its date (the Lemon disc when it is the [next] trip; none
/// for a trip without dates), the kind glyph and title, the route row, the
/// status in words with the refund state beside it, and the money stub.
/// Cancelled and declined trips read in secondary ink with struck anchors.
/// The whole card is one button named "View trip: title, status, from to
/// to" (mobile.md 6.12).
class TripStub extends StatelessWidget {
  const TripStub({
    required this.trip,
    this.next = false,
    this.onTap,
    super.key,
  });

  final Trip trip;
  final bool next;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final facts = TripStubFacts.of(trip);
    final day = tripDay(trip);
    final closed = closedTripStatuses.contains(trip.status);
    final status = tripStatus(trip);
    final refund = refundLabel(trip);
    // A trip without dates ("Other bookings") has no gutter and no dated
    // line: its stub keeps the dated stubs' column, and from 175% text no
    // empty line sits above it.
    final dated = day.day.isNotEmpty;
    return TripStubCard(
      gutter: dated
          ? DateGutter(
              month: day.month,
              day: day.day,
              weekday: day.weekday,
              next: next,
              struck: closed,
            )
          : null,
      datedLine: dated ? day.line : null,
      icon: offerKindView(trip.kind)?.icon ?? TravelIcons.receipt,
      title: trip.title,
      route: facts.hasRoute
          ? TripRoute(
              from: facts.from!,
              to: facts.to!,
              span: facts.span!,
              codes: facts.codes,
              struck: closed,
            )
          : null,
      detail: facts.detail,
      status: Wrap(
        spacing: DjlSpace.xs - 2,
        runSpacing: DjlSpace.xs - 2,
        children: [
          StatusPill(status, tone: tripStatusTone(trip)),
          if (refund != null) StatusPill(refund, tone: refundTone(trip)),
        ],
      ),
      meta: facts.meta,
      total: money(trip.totalMinor, trip.currency),
      cancelled: closed,
      semanticLabel: tripActionLabel(context, trip, facts),
      onTap: onTap,
    );
  }
}
