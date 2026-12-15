import 'package:flutter/foundation.dart';

/// No free-form arguments, credentials or IDs cross the Shop route boundary.
enum TravelDestination {
  home('/travel/home'),
  explore('/travel/explore'),
  trips('/travel/trips'),
  profile('/travel/profile');

  const TravelDestination(this.path);
  final String path;

  static TravelDestination? parse(Uri uri) {
    if (uri.hasScheme || uri.hasAuthority || uri.hasQuery || uri.hasFragment) {
      return null;
    }
    if (uri.path == '/travel') return home;
    return values.where((d) => d.path == uri.path).firstOrNull;
  }
}

/// An embedded host owns one controller per mounted view. Bind a callback
/// only while the Travel shell is visible. A notification cannot dismiss a
/// booking, open a privileged screen or navigate the parent app.
final class TravelRoutes {
  TravelRoutes({this.onNavigate, this.analytics});
  final ValueChanged<Uri>? onNavigate;
  final ValueChanged<TravelEvent>? analytics;
  bool Function(TravelDestination)? select;

  bool open(Uri uri) {
    final destination = TravelDestination.parse(uri);
    if (destination == null) return false;
    return select?.call(destination) ?? false;
  }

  void changed(TravelDestination destination) {
    onNavigate?.call(Uri(path: destination.path));
    analytics?.call(TravelEvent(destination));
  }
}

/// Deliberately excludes identifiers, request parameters, itinerary and fares.
final class TravelEvent {
  const TravelEvent(this.destination);
  final TravelDestination destination;
}
