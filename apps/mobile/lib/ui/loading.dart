import 'package:flutter/material.dart';
import 'notices.dart';
import 'compact_search.dart';
import '../core/i18n.dart';
import '../core/travel_icons.dart';
import 'tokens.dart';

/// Reveal decoded photos in the image's own box. No extra network fetch or timer.
Widget photoFrame(BuildContext c, Widget child, int? frame, bool sync) {
  if (sync) return child;
  if (frame == null) {
    return const Skeleton(
      child: SkeletonBlock(
        height: double.infinity,
        width: double.infinity,
        radius: 0,
      ),
    );
  }
  return TweenAnimationBuilder<double>(
    duration: DjlMotion.of(c, DjlMotion.state),
    curve: DjlMotion.ease,
    tween: Tween(begin: DjlMotion.reduced(c) ? 1 : 0, end: 1),
    builder: (_, opacity, photo) => Opacity(opacity: opacity, child: photo),
    child: child,
  );
}

/// Shares the editable ticket's constraints, divider count, date stacking
/// and submit area. No destination or personal data is needed to lay it out.
class HomeSearchLoading extends StatelessWidget {
  const HomeSearchLoading({super.key});

  @override
  Widget build(BuildContext c) {
    final small = MediaQuery.sizeOf(c).width < 360;
    final stacked = djlStacks(c);
    Widget field(String? caption, {bool end = false}) {
      final icon = !end || stacked;
      return Stack(
        alignment: Alignment.centerLeft,
        children: [
          // Use the same font metrics and touch targets as the populated field.
          Opacity(
            opacity: 0,
            child: CompactField(
              caption == null
                  ? "2 ${trCopy(c, 'adults')} • ${trCopy(c, '1 room')}"
                  : '—',
              caption: caption,
              icon: icon ? TravelIcons.calendar : null,
              inset: end,
              onTap: null,
            ),
          ),
          Row(
            children: [
              if (icon)
                SizedBox(
                  width: small ? 35 : 50,
                  child: const Center(
                    child: SkeletonBlock(width: 20, height: 20, radius: 6),
                  ),
                )
              else
                SizedBox(width: small ? 12 : 32),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (caption != null) ...[
                      const FractionallySizedBox(
                        widthFactor: .32,
                        child: SkeletonBlock(height: 8),
                      ),
                      const SizedBox(height: 6),
                    ],
                    FractionallySizedBox(
                      widthFactor: caption == null ? .49 : .61,
                      child: const SkeletonBlock(height: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    }

    return ExcludeFocus(
      child: Skeleton(
        label: 'Loading destinations',
        child: CompactSearch.placeholder(
          location: field('Destination'),
          dates: CompactSearch.pair(
            c,
            field('Check-in'),
            field('Check-out', end: true),
          ),
          party: field(null),
          label: 'Search hotels',
        ),
      ),
    );
  }
}

class InboxLoading extends StatelessWidget {
  const InboxLoading({super.key});
  @override
  Widget build(BuildContext c) => Skeleton(
    label: 'Loading notifications',
    child: Column(
      children: [
        for (int i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              children: [
                const SkeletonBlock(width: 56, height: 56, radius: 16),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FractionallySizedBox(
                        widthFactor: i.isEven ? .72 : .58,
                        child: const SkeletonBlock(height: 17),
                      ),
                      const SizedBox(height: 10),
                      const SkeletonBlock(height: 13),
                      const SizedBox(height: 6),
                      const FractionallySizedBox(
                        widthFactor: .48,
                        child: SkeletonBlock(height: 11),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                const SkeletonBlock(width: 9, height: 9),
              ],
            ),
          ),
      ],
    ),
  );
}
