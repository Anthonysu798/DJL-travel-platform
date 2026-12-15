/// The scroll-edge effect under floating chrome (docs/design/mobile.md 4.5).
library;

import 'package:flutter/material.dart';

import '../tokens.dart';

/// A gradient from the page ground at 0% to 94% behind floating chrome (the
/// iOS tab capsule, the price stub), so content that scrolls under it
/// dissolves into the page instead of reading half hidden beside it.
///
/// It is decoration: it takes no touches and says nothing to assistive
/// technology. [towardTop] flips it for chrome along the top edge. Under
/// Increase Contrast the fade is shorter and fully opaque at its edge, so text
/// never sits on a half-transparent veil.
class ScrollEdgeFade extends StatelessWidget {
  const ScrollEdgeFade({
    required this.ground,
    this.towardTop = false,
    super.key,
  });

  /// The page ground the content fades into.
  final Color ground;

  /// Fades toward the top edge instead of the bottom.
  final bool towardTop;

  @override
  Widget build(BuildContext context) {
    final contrast = djlHighContrast(context);
    final edge = contrast ? 1.0 : .94;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: towardTop ? Alignment.bottomCenter : Alignment.topCenter,
              end: towardTop ? Alignment.topCenter : Alignment.bottomCenter,
              colors: [
                ground.withValues(alpha: 0),
                ground.withValues(alpha: edge * .76),
                ground.withValues(alpha: edge),
              ],
              stops: contrast ? const [0, .25, .5] : const [0, .45, 1],
            ),
          ),
        ),
      ),
    );
  }
}

/// The status bar's scroll-edge treatment on a root page whose content runs
/// under the status bar (Explore): once the page has scrolled ([visible]),
/// the page [ground] covers the status bar solidly and then fades out over
/// the 16 pt below it, so content never sits under the clock and battery
/// glyphs in any state, including after the page scrolls itself to a
/// notice (PM decision 97). Under Increase Contrast the fade is half as
/// long. It eases in and out in 150 ms (at once under reduced motion),
/// takes no touches and says nothing to assistive technology.
class StatusBarEdge extends StatelessWidget {
  const StatusBarEdge({
    required this.visible,
    this.ground = DjlColor.paper,
    super.key,
  });

  final bool visible;
  final Color ground;

  /// How far the band reaches below the status bar.
  static const reach = 16.0;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final height = top + reach;
    // Solid to the foot of the status bar, then the fade.
    final solid = height == 0 ? 0.0 : top / height;
    final fadeEnd = djlHighContrast(context) ? solid + (1 - solid) / 2 : 1.0;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: DjlMotion.of(context, DjlMotion.fast),
          curve: DjlMotion.ease,
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [ground, ground, ground.withValues(alpha: 0)],
                  stops: [0, solid, fadeEnd],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
