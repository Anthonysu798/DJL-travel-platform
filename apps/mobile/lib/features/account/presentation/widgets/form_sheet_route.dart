/// How a self-contained account form rises over the current screen (sign in
/// and create account, the saved-details editor): docs/design/mobile.md 3.2,
/// 6.2 and 6.14.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../ui/shell/shell.dart';
import '../../../../ui/tokens.dart';

/// A form presented over the current screen, never as a gate.
///
/// * iOS: the platform's large-detent sheet. The screen under it steps back,
///   the sheet keeps a sliver of it visible at the top, and a downward drag
///   dismisses it (Flutter's [CupertinoSheetRoute]). Its top corners use the
///   ticket radius (32).
/// * Android: a full-screen dialog that rises from the bottom, with the
///   platform's predictive Back transition and a Close control.
///
/// The presentation is chosen from the app's platform (its theme) when the
/// route is installed, so a route built by the router, which has no context,
/// still follows the screen it opens over. Popping with a value completes
/// the route's future with it, as any route does.
class DjlFormSheetRoute<T> extends CupertinoSheetRoute<T>
    with DjlSheetCloseGuard<T> {
  DjlFormSheetRoute({required super.builder, super.settings});

  bool? _cupertino;

  /// Whether this route is drawn as the iOS sheet (decided at install).
  bool get presentsSheet => _cupertino ?? false;

  @override
  void install() {
    _cupertino = djlCupertino(navigator!.context);
    super.install();
  }

  // The Android page transition the theme gives this platform (predictive
  // Back), as MaterialPageRoute reads it.
  PageTransitionsBuilder? get _platformTransition {
    final navigator = this.navigator;
    if (navigator == null) return null;
    final theme = Theme.of(navigator.context);
    return theme.pageTransitionsTheme.builders[theme.platform];
  }

  static const _fallbackDuration = Duration(milliseconds: 300);

  /// A full-screen dialog on Android; the sheet keeps the screen under it.
  @override
  bool get fullscreenDialog => !presentsSheet;

  @override
  bool get opaque => !presentsSheet;

  /// The sheet keeps the platform's own treatment of the screen under it;
  /// the full-screen dialog has no barrier.
  @override
  Color? get barrierColor => presentsSheet ? super.barrierColor : null;

  @override
  Duration get transitionDuration => presentsSheet
      ? super.transitionDuration
      : _platformTransition?.transitionDuration ?? _fallbackDuration;

  @override
  Duration get reverseTransitionDuration => presentsSheet
      ? super.reverseTransitionDuration
      : _platformTransition?.reverseTransitionDuration ?? _fallbackDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      presentsSheet ? super.delegatedTransition : null;

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) => presentsSheet
      ? super.canTransitionTo(nextRoute)
      : nextRoute is PageRoute && !nextRoute.fullscreenDialog;

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) =>
      presentsSheet && super.canTransitionFrom(previousRoute);

  @override
  Widget buildContent(BuildContext context) {
    final Widget content = presentsSheet
        ? ClipRSuperellipse(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(DjlRadius.ticket),
            ),
            child: super.buildContent(context),
          )
        : builder(context);
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: content,
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (presentsSheet) {
      return super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    return Theme.of(context).pageTransitionsTheme.buildTransitions<T>(
      this,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
