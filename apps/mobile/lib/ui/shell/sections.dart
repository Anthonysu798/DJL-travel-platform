/// Traveler navigation destinations, shared by the bottom bar and tablet rail.
library;

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/travel_icons.dart';

/// Dedicated navigation artwork in a 24-unit view box. The home outline
/// includes the door so the same shape can be filled while selected.
enum DjlSection {
  home(
    'Home',
    'M3 10.6 Q3 9.6 3.9 8.9 L10.9 3.7 Q12 2.9 13.1 3.7 L20.1 8.9 Q21 9.6 21 10.6 V19 Q21 21 19 21 H15 V16 Q15 15 14 15 H10 Q9 15 9 16 V21 H5 Q3 21 3 19 Z',
  ),
  explore(
    'Explore',
    'M22 12 A10 10 0 1 1 2 12 A10 10 0 1 1 22 12 Z M16.8 7.2 L14 14 L7.2 16.8 L10 10 Z M10 10 L14 14',
  ),
  trips(
    'My Trips',
    'M8 6 V4 Q8 2 10 2 H14 Q16 2 16 4 V6 M4 6 H20 Q22 6 22 8 V19 Q22 21 20 21 H4 Q2 21 2 19 V8 Q2 6 4 6 Z',
  ),
  account(
    'Profile',
    'M16.6 6.7 A4.6 4.6 0 1 1 7.4 6.7 A4.6 4.6 0 1 1 16.6 6.7 Z M3.5 21 V19.5 C3.5 12.2 20.5 12.2 20.5 19.5 V21 Z',
  );

  const DjlSection(this.label, this._path);
  final String label;
  final String _path;

  TravelIconData get icon => [
    [
      'path',
      <String, dynamic>{
        'd': _path,
        'stroke': 'currentColor',
        'strokeWidth': '1.7',
        'strokeLinecap': 'round',
        'strokeLinejoin': 'round',
      },
    ],
  ];

  TravelIconData get selectedIcon => this == home
      ? [
          [
            'path',
            <String, dynamic>{
              'd': _path,
              'fill': 'currentColor',
              'stroke': 'currentColor',
              'strokeLinejoin': 'round',
              'strokeWidth': '1',
            },
          ],
        ]
      : icon;
}

/// From this width Android shows a navigation rail instead of the bottom bar
/// (Material 3 medium width: Android tablets, unfolded foldables).
const djlRailBreakpoint = 600.0;

/// Legacy layout constant retained for existing consumers.
const djlCapsuleMaxWidth = 420.0;

/// Whether the ambient platform draws iOS chrome (glass circles, centred
/// titles, the iOS tab label and the classic bar before iOS 26).
bool djlCupertino(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.iOS || TargetPlatform.macOS => true,
  _ => false,
};

/// Whether the shell shows the navigation rail here: Material platforms at
/// [djlRailBreakpoint] and wider. iOS keeps the bottom bar on iPad.
bool djlUsesRail(BuildContext context) =>
    !djlCupertino(context) &&
    MediaQuery.sizeOf(context).width >= djlRailBreakpoint;

/// How the iOS tab bar is drawn.
enum DjlTabBarStyle {
  /// The iOS 26 floating translucent capsule above the home indicator.
  floating,

  /// The full-width translucent bar of iOS 18 and earlier, with the same
  /// Lemon capsule behind the selected section.
  classic,
}

/// The tab bar style for an iOS whose version string is [osVersion]
/// (`Platform.operatingSystemVersion`, for example "Version 18.2 (Build
/// 22C150)"). Anything that does not name a major version below 26 gets the
/// current floating capsule.
DjlTabBarStyle djlTabBarStyleFor(String osVersion) {
  final major = RegExp(r'\d+').firstMatch(osVersion)?.group(0);
  final version = major == null ? null : int.tryParse(major);
  return version != null && version < 26
      ? DjlTabBarStyle.classic
      : DjlTabBarStyle.floating;
}

/// The tab bar style for the device the app runs on. Off iOS (tests,
/// goldens, macOS) it is the current floating capsule.
DjlTabBarStyle djlDeviceTabBarStyle() {
  if (kIsWeb || !Platform.isIOS) return DjlTabBarStyle.floating;
  return djlTabBarStyleFor(Platform.operatingSystemVersion);
}
