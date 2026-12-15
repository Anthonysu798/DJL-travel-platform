/// Motion helpers that keep reduced motion safe (mobile.md 4.6).
library;

import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// A slot whose height (or width) follows its child: it eases to the new
/// size in [duration], and under reduced motion takes it at once.
///
/// Use it instead of [AnimatedSize] with `DjlMotion.of`: an [AnimatedSize]
/// given a zero duration finishes inside its own layout when its child
/// changes size and fails Flutter's layout assertions, so under reduced
/// motion this lays the child out directly instead.
class SizeMotion extends StatelessWidget {
  const SizeMotion({
    required this.child,
    this.duration = DjlMotion.status,
    this.alignment = Alignment.center,
    super.key,
  });

  final Widget child;
  final Duration duration;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    if (DjlMotion.reduced(context)) return child;
    return AnimatedSize(
      duration: duration,
      curve: DjlMotion.ease,
      alignment: alignment,
      child: child,
    );
  }
}

/// Keeps the app's reduce-motion reading live (PM decision 104): iOS Reduce
/// Motion reaches Flutter only as a platform accessibility feature, which
/// `MediaQuery` does not carry, so a change made while the app runs would
/// reach no widget. Placed over the app's navigator, this folds the
/// platform's flag into `MediaQuery.disableAnimations` and rebuilds when it
/// changes, so every [DjlMotion.reduced] reading, and every widget that
/// depends on it, follows the setting at once.
class DjlMotionScope extends StatefulWidget {
  const DjlMotionScope({required this.child, super.key});

  final Widget child;

  @override
  State<DjlMotionScope> createState() => _DjlMotionScopeState();
}

class _DjlMotionScopeState extends State<DjlMotionScope>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAccessibilityFeatures() => setState(() {});

  @override
  Widget build(BuildContext context) {
    // Always the same widget over the child, so a change never rebuilds
    // the app's state from scratch.
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: DjlMotion.reduced(context)),
      child: widget.child,
    );
  }
}

/// A loading placeholder handing over to what replaces it (PM decision 132
/// (15)): the outgoing [child] (a results page's skeletons) stays where it
/// was and fades out over [duration] while the new content rises in under
/// it, so no frame between the last skeleton and the first card is empty.
/// It takes no touches and says nothing; [onDone] runs once it has gone.
class HandOffFade extends StatefulWidget {
  const HandOffFade({
    required this.child,
    required this.onDone,
    this.duration = DjlMotion.enter,
    super.key,
  });

  final Widget child;
  final VoidCallback onDone;
  final Duration duration;

  @override
  State<HandOffFade> createState() => _HandOffFadeState();
}

class _HandOffFadeState extends State<HandOffFade>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  // Slow to start, so the cards under it are well in before it thins.
  late final _opacity = ReverseAnimation(
    CurvedAnimation(parent: _controller, curve: DjlMotion.exitEase),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward().whenCompleteOrCancel(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: FadeTransition(opacity: _opacity, child: widget.child),
    ),
  );
}
