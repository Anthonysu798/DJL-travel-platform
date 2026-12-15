/// Platform page transitions (docs/design/mobile.md 3.2 and 4.6).
library;

import 'package:flutter/material.dart';

import '../tokens.dart';

/// iOS pushes slide with the edge swipe always live; Android uses the
/// predictive Back transition. Both are held only while a route's [PopScope]
/// refuses to pop (a purchase or a cancellation being confirmed, PM decision
/// 20): the swipe and the system Back then do nothing.
///
/// Under reduced motion (PM decision 104, read by [DjlMotion.reduced] from
/// either Android's Remove animations or iOS Reduce Motion) an Android push
/// or pop cuts instantly, and an iOS push fades in place with no slide: the
/// edge swipe stays live and fades the page with the finger.
const djlPageTransitions = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: DjlReducedMotionTransitions(
      PredictiveBackPageTransitionsBuilder(),
    ),
    TargetPlatform.fuchsia: DjlReducedMotionTransitions(
      FadeForwardsPageTransitionsBuilder(),
    ),
    TargetPlatform.linux: DjlReducedMotionTransitions(
      FadeForwardsPageTransitionsBuilder(),
    ),
    TargetPlatform.windows: DjlReducedMotionTransitions(
      FadeForwardsPageTransitionsBuilder(),
    ),
    TargetPlatform.iOS: DjlReducedMotionTransitions.fade(
      CupertinoPageTransitionsBuilder(),
    ),
    TargetPlatform.macOS: DjlReducedMotionTransitions.fade(
      CupertinoPageTransitionsBuilder(),
    ),
  },
);

/// Runs [platform]'s transition, or its reduced form when the reader asks
/// for reduced motion ([DjlMotion.reduced]): no transition at all (an
/// instant cut, Android's Remove animations), or with [fade] the platform's
/// own transition held still under a fade, so the page appears in place and
/// the platform's gestures (the iOS edge swipe) keep working.
class DjlReducedMotionTransitions extends PageTransitionsBuilder {
  const DjlReducedMotionTransitions(this.platform) : fade = false;

  /// Reduced motion fades the page in place instead of cutting (iOS).
  const DjlReducedMotionTransitions.fade(this.platform) : fade = true;

  final PageTransitionsBuilder platform;

  /// Whether reduced motion fades the page in place rather than cutting.
  final bool fade;

  @override
  Duration get transitionDuration => platform.transitionDuration;

  @override
  Duration get reverseTransitionDuration => platform.reverseTransitionDuration;

  /// The platform's transition for the route under a different kind of
  /// route; with [fade] it holds that route still under reduced motion.
  @override
  DelegatedTransitionBuilder? get delegatedTransition {
    final delegated = platform.delegatedTransition;
    if (!fade || delegated == null) return delegated;
    return (context, animation, secondaryAnimation, allowSnapshotting, child) =>
        DjlMotion.reduced(context)
        ? child
        : delegated(
            context,
            animation,
            secondaryAnimation,
            allowSnapshotting,
            child,
          );
  }

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!DjlMotion.reduced(context)) {
      return platform.buildTransitions(
        route,
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    if (!fade) return child;
    // The platform's transition, held at rest (no slide in, no parallax for
    // the page under it), keeps its gestures; the page fades with the
    // route's own animation, linearly while a finger drives it.
    return platform.buildTransitions(
      route,
      context,
      kAlwaysCompleteAnimation,
      kAlwaysDismissedAnimation,
      _ReducedFade(
        animation: animation,
        linear: route.popGestureInProgress,
        child: child,
      ),
    );
  }
}

/// The page's fade under reduced motion: the state curve on a push and its
/// mirror on a pop, linear while a gesture drives it.
class _ReducedFade extends StatefulWidget {
  const _ReducedFade({
    required this.animation,
    required this.linear,
    required this.child,
  });

  final Animation<double> animation;
  final bool linear;
  final Widget child;

  @override
  State<_ReducedFade> createState() => _ReducedFadeState();
}

class _ReducedFadeState extends State<_ReducedFade> {
  CurvedAnimation? _curve;

  Animation<double> get _opacity => _curve ?? widget.animation;

  void _setUp() {
    _curve?.dispose();
    _curve = widget.linear
        ? null
        : CurvedAnimation(
            parent: widget.animation,
            curve: DjlMotion.ease,
            reverseCurve: DjlMotion.ease.flipped,
          );
  }

  @override
  void initState() {
    super.initState();
    _setUp();
  }

  @override
  void didUpdateWidget(_ReducedFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation ||
        oldWidget.linear != widget.linear) {
      _setUp();
    }
  }

  @override
  void dispose() {
    _curve?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);
}
