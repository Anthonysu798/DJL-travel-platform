import 'package:flutter/widgets.dart';

/// The outermost navigator that belongs to Travel. Screens such as checkout
/// must never push to the shop's navigator or remove shop routes on sign-out.
class TravelNavigation extends InheritedWidget {
  const TravelNavigation({
    required this.navigator,
    required super.child,
    super.key,
  });
  final GlobalKey<NavigatorState> navigator;

  @override
  bool updateShouldNotify(TravelNavigation oldWidget) =>
      navigator != oldWidget.navigator;
}

NavigatorState travelNavigator(BuildContext context) {
  final scope = context.getInheritedWidgetOfExactType<TravelNavigation>();
  if (scope == null) return Navigator.of(context, rootNavigator: true);
  // Never fall through to the host if a module has already detached.
  final navigator = scope.navigator.currentState;
  if (navigator == null) throw StateError('Travel navigator is not mounted');
  return navigator;
}
