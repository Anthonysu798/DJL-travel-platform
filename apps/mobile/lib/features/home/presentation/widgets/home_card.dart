import 'package:djl_travel/core/travel_palette.g.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../ui/ui.dart';

/// Shared Home geometry and feedback. Complete the release even when the
/// pointer goes up before Pressable can render its first pressed frame.
class HomeCard extends StatefulWidget {
  const HomeCard({
    required this.child,
    required this.onTap,
    this.semanticLabel,
    this.photo = false,
    super.key,
  });
  final Widget child;
  final VoidCallback onTap;
  final String? semanticLabel;
  final bool photo;
  static const radius = 18.0;
  static const gap = 14.0;
  static const inset = 14.0;
  static const imageWidth = 104.0;
  static const imageHeight = 70.0;

  @override
  State<HomeCard> createState() => _HomeCardState();
}

class _HomeCardState extends State<HomeCard>
    with SingleTickerProviderStateMixin {
  late final feedback = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );
  @override
  void dispose() {
    feedback.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(HomeCard.radius);
    return Pressable.card(
      semanticLabel: widget.semanticLabel,
      borderRadius: corners,
      onTap: () {
        if (!DjlMotion.reduced(context)) feedback.forward(from: 0);
        widget.onTap();
      },
      child: AnimatedBuilder(
        animation: feedback,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: widget.photo ? null : TravelPalette.surface,
            borderRadius: corners,
            boxShadow: widget.photo
                ? null
                : const [
                    BoxShadow(
                      color: TravelPalette.sheetShadow,
                      blurRadius: 13,
                      offset: Offset(0, 4),
                    ),
                  ],
          ),
          child: widget.child,
        ),
        builder: (context, child) {
          final t = feedback.value;
          final pulse = t < .25
              ? Curves.easeOut.transform(t * 4)
              : 1 - Curves.easeOut.transform((t - .25) / .75);
          return Transform.scale(
            scale: 1 - .035 * pulse,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: corners,
                color: TravelPalette.travelYellow.withValues(alpha: .09 * pulse),
                border: Border.all(
                  color: TravelPalette.cardPulse.withValues(alpha: math.min(1, pulse * 1.35)),
                  width: 1.6,
                ),
              ),
              child: child,
            ),
          );
        },
      ),
    );
  }
}
