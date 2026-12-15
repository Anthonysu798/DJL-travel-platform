/// The next upcoming trip on My Trips: the screen's one rich moment. A
/// destination photograph (when the app bundles one for the city) or an Ink
/// ticket header, the days to go, the dates, the status and the total. Every
/// fact is the trip's own; the whole card is one button, labelled as a stub is.
library;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';

import '../../../../core/travel_icons.dart';
import '../../../../core/travel_palette.g.dart';
import 'trip_scene.dart';
import 'trip_stub.dart' show tripActionLabel;
import '../../../../core/app_services.dart';
import '../../../home/presentation/widgets/discovery_photo.dart';
import '../../../../shared/offer_kinds/offer_kind_view.dart';
import '../../../../shared/widgets/travel_widgets.dart' show money;
import '../../../../ui/ui.dart';
import '../../../home/data/home_boards.dart' show destinationPhotos;
import '../view_models/trip_labels.dart';
import '../view_models/trip_stub_facts.dart';

/// The photographs the app bundles at full size, by file name.
const _fullSize = {
  'london',
  'new-york',
  'paris',
  'tokyo',
  'toronto',
  'vancouver',
};

class NextTripHero extends StatelessWidget {
  const NextTripHero({
    required this.trip,
    required this.countdown,
    this.onTap,
    super.key,
  });

  final Trip trip;

  /// "Tomorrow", "In 29 days" or "Today".
  final String? countdown;
  final VoidCallback? onTap;

  static const headerHeight = 140.0;

  /// The full-size photograph of a stay's city, or null.
  static String? photoOf(Trip trip) {
    final destination = trip.details['destination'];
    if (trip.kind != 'hotel' || destination is! String) return null;
    final name = destinationPhotos[destination];
    if (name == null) return null;
    return _fullSize.contains(name)
        ? 'assets/images/destinations/$name.webp'
        : 'assets/images/destinations/$name-160.webp';
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final facts = TripStubFacts.of(trip);
    final status = tripStatus(trip);
    final refund = refundLabel(trip);
    final platform = AppScope.maybeOf(context)?.discovery;
    final photo = photoOf(trip);
    final destination = trip.details['destination'];
    final pill = countdown == null
        ? null
        : DecoratedBox(
            decoration: const BoxDecoration(
              color: TravelPalette.travelYellow,
              borderRadius: BorderRadius.all(Radius.circular(DjlRadius.pill)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Text(
                trCopy(context, countdown!),
                style: t.geist(14, 680, height: 1.2, color: DjlColor.ink),
              ),
            ),
          );
    final city = destination is String ? destination : null;
    // Only real matching city photos are used for bookings. The panorama on
    // the landing page is decorative and never represents a booked stay.
    final Widget scenery;
    if (platform != null && city != null && platform.imageFor(city) != null) {
      scenery = DiscoveryPhoto(name: city);
    } else if (photo != null) {
      scenery = Image.asset(
        photo,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        frameBuilder: photoFrame,
        errorBuilder: (_, _, _) => const ColoredBox(color: DjlColor.inkRaised),
      );
    } else if (trip.kind != 'flight') {
      // A missing destination photograph does not make a hotel an
      // airline booking. Use the same stay illustration as My Trips.
      scenery = DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [TravelPalette.sky, TravelPalette.mintSurface],
          ),
        ),
        child: trip.kind == 'hotel'
            ? const Align(
                alignment: Alignment(.43, -.56),
                child: TripMiniature(1, size: 82),
              )
            : null,
      );
    } else {
      scenery = Image.asset(
        'assets/images/home/wing-clouds.webp',
        fit: BoxFit.cover,
        alignment: const Alignment(0, .12),
        excludeFromSemantics: true,
      );
    }
    final header = Stack(
      fit: StackFit.expand,
      children: [
        scenery,
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, .33, 1],
              colors: [
                TravelPalette.tripPhotoTop,
                TravelPalette.tripPhotoMiddle,
                TravelPalette.tripPhotoBase,
              ],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 12,
          child: _TicketHeader(
            from: facts.hasRoute && facts.codes ? facts.from : null,
            to: facts.hasRoute && facts.codes ? facts.to : null,
            title: city,
            kind: trip.kind,
            icon: offerKindView(trip.kind)?.icon ?? TravelIcons.receipt,
          ),
        ),
      ],
    );
    final day = tripDay(trip).line;
    final dates = !facts.hasRoute
        ? null
        : !facts.codes
        ? '${facts.from} to ${facts.to} · ${facts.span}'
        : [if (day.isNotEmpty) day, facts.span!].join(' · ');
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: DjlColor.paper,
        borderRadius: BorderRadius.circular(DjlRadius.card),
        boxShadow: DjlShadow.rest,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(DjlRadius.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: headerHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  header,
                  if (pill != null)
                    PositionedDirectional(
                      top: 12,
                      start: 12,
                      end: 60,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: pill,
                      ),
                    ),
                  const PositionedDirectional(
                    top: 9,
                    end: 10,
                    child: CircleAvatar(
                      backgroundColor: DjlColor.paper,
                      radius: 18,
                      child: TravelIcon(
                        TravelIcons.routeArrow,
                        size: 21,
                        color: DjlColor.ink,
                        strokeWidth: 2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DocumentTitle(
                    trCopy(context, trip.title),
                    style: t.geist(22, 750, height: 1.2, trackingEm: -.02),
                  ),
                  if (dates != null) ...[
                    const SizedBox(height: 4),
                    KeptText(
                      trCopy(context, dates),
                      style: t.geist(16, 520, color: t.secondary),
                    ),
                  ],
                  if (facts.detail != null) ...[
                    const SizedBox(height: 4),
                    KeptText(
                      trCopy(context, facts.detail!),
                      style: t.geist(16, 500, color: t.secondary),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusPill(status, tone: tripStatusTone(trip)),
                      if (refund != null)
                        StatusPill(refund, tone: refundTone(trip)),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 7),
                    child: TripSeam(),
                  ),
                  // A Wrap: at the largest text sizes the total drops under the
                  // meta line instead of overflowing the card.
                  Wrap(
                    alignment: facts.meta != null
                        ? WrapAlignment.spaceBetween
                        : WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      if (facts.meta != null)
                        KeptText(
                          trCopy(context, facts.meta!),
                          style: t.geist(16, 480, color: t.secondary),
                        ),
                      Amount(
                        money(trip.totalMinor, trip.currency),
                        figure: t.figS,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Pressable.card(
      onTap: onTap,
      semanticLabel: tripActionLabel(context, trip, facts),
      borderRadius: BorderRadius.circular(DjlRadius.card),
      child: card,
    );
  }
}

/// Keep both airport codes visible even when the destination has a photo.
class _TicketHeader extends StatelessWidget {
  const _TicketHeader({
    this.from,
    this.to,
    this.title,
    required this.kind,
    required this.icon,
  });
  final String? from, to, title;
  final String kind;
  final TravelIconData icon;
  @override
  Widget build(BuildContext c) {
    final big = DjlType.of(
      c,
    ).geist(33, 780, height: 1.1, trackingEm: -.025, color: DjlColor.paper);
    if (from == null || to == null) {
      return title == null
          ? Align(
              alignment: Alignment.centerLeft,
              child: TravelIcon(icon, size: 30, color: DjlColor.paper),
            )
          : FitText.title(
              trCopy(c, title!),
              style: big,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            );
    }
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(from!, style: big),
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: RouteLine(
              drawIn: true,
              minDashWidth: 50,
              height: 48,
              color: DjlColor.paper,
              endRings: false,
              middle: TripMiniature(kind == 'car' ? 2 : 0, size: 48),
            ),
          ),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(to!, style: big),
            ),
          ),
        ),
      ],
    );
  }
}
