/// My Trips before and without trips (docs/design/mobile.md 6.12 and 6.15):
/// the first load's skeleton stubs and the empty ledger.
library;

import '../../../../core/feedback.dart';
import '../../../../core/travel_icons.dart';

import 'package:djl_travel/core/i18n.dart';

import 'package:flutter/material.dart';

import '../../../../ui/ui.dart';
import 'next_trip_hero.dart';

/// Reserve the organizer, first group heading, full-width lead photo and
/// subsequent ledger rows. Announce just one loading status for this region.
class TripsSkeleton extends StatelessWidget {
  const TripsSkeleton({super.key});
  @override
  Widget build(BuildContext c) {
    return Semantics(
      container: true,
      liveRegion: true,
      label: trCopy(c, 'Loading trips'),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: DjlSpace.document),
            child: Skeleton(
              ground: DjlColor.desk,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        const Flexible(
                          child: SkeletonBlock(width: 138, height: 19),
                        ),
                        const Spacer(),
                        for (int i = 0; i < 3; i++)
                          const SizedBox(
                            width: 48,
                            child: Center(
                              child: SkeletonBlock(
                                width: 20,
                                height: 20,
                                radius: 6,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: const Row(
                      children: [
                        SkeletonBlock(width: 46, height: 36, radius: 20),
                        SizedBox(width: 8),
                        Expanded(child: SkeletonBlock(height: 36, radius: 20)),
                        SizedBox(width: 8),
                        Expanded(child: SkeletonBlock(height: 36, radius: 20)),
                        SizedBox(width: 8),
                        SkeletonBlock(width: 55, height: 36, radius: 20),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      4,
                      DjlSpace.md,
                      0,
                      DjlSpace.sm,
                    ),
                    child: SizedBox(
                      height:
                          MediaQuery.textScalerOf(
                            c,
                          ).scale(DjlType.compactSize(20)) *
                          1.25,
                      child: const Align(
                        alignment: Alignment.centerLeft,
                        child: SkeletonBlock(width: 93, height: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: DjlSpace.document),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: DjlColor.paper,
                borderRadius: BorderRadius.circular(DjlRadius.card),
              ),
              child: const Skeleton(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(DjlRadius.card),
                      ),
                      child: SkeletonBlock(
                        key: ValueKey('trip-hero-loading'),
                        height: NextTripHero.headerHeight,
                        radius: 0,
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FractionallySizedBox(
                            widthFactor: .64,
                            child: SkeletonBlock(height: 19),
                          ),
                          SizedBox(height: 8),
                          SkeletonBlock(width: 138, height: 13),
                          SizedBox(height: 12),
                          SkeletonBlock(width: 120, height: 26, radius: 14),
                          SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(child: SkeletonBlock()),
                              SizedBox(width: 26),
                              SkeletonBlock(width: 82, height: 18),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          for (int i = 0; i < 2; i++)
            const Padding(
              padding: EdgeInsets.fromLTRB(10, 14, 16, 0),
              child: _SkeletonRow(),
            ),
        ],
      ),
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow();

  @override
  Widget build(BuildContext context) {
    Widget mark(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: djlHairline(context),
        borderRadius: BorderRadius.circular(height / 2),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 56,
          child: Column(
            children: [
              const SizedBox(height: 4),
              mark(24, 10),
              const SizedBox(height: 10),
              mark(36, 36),
              const SizedBox(height: 10),
              mark(22, 10),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: DjlDocument(
            radius: DjlRadius.card,
            padding: const EdgeInsets.all(8),
            child: Skeleton(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(10, 12, 10, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            SkeletonBlock(width: 20, height: 20, radius: 6),
                            SizedBox(width: 10),
                            Flexible(
                              child: SkeletonBlock(
                                width: 150,
                                height: 16,
                                radius: 8,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 16),
                        Row(
                          children: [
                            SkeletonBlock(width: 56, height: 20, radius: 8),
                            SizedBox(width: 4),
                            Expanded(
                              child: SkeletonBlock(height: 22, radius: 11),
                            ),
                            SizedBox(width: 4),
                            SkeletonBlock(width: 56, height: 20, radius: 8),
                          ],
                        ),
                        SizedBox(height: 16),
                        SkeletonBlock(width: 128, height: 26, radius: 13),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: DjlColor.stub,
                      borderRadius: BorderRadius.circular(DjlRadius.card - 8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The empty ledger: a quiet solid card, the exact sentence, and one Ink pill to Explore ("Start a search",
/// the web's own words) when the shell offers the way there.
class TripsEmpty extends StatelessWidget {
  const TripsEmpty({this.onExplore, super.key});

  final VoidCallback? onExplore;

  static const sentence =
      'No bookings yet. Search Hotels, Flights or Cars to plan a trip.';

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: TravelPass(
      lead: sentence,
      asset: 'passport',
      actions: onExplore == null
          ? null
          : DjlPill(
              'Start a search',
              expand: true,
              trailingIcon: TravelIcons.routeArrow,
              onPressed: () {
                TravelFeedback.lightImpact();
                onExplore!();
              },
            ),
    ),
  );
}
