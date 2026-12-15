import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:hugeicons/hugeicons.dart';

/// Icon data from the Hugeicons set: SVG path data, not a font [IconData].
typedef TravelIconData = List<List<dynamic>>;

/// One icon family for the traveler app: Hugeicons, free Stroke Rounded,
/// under stable local names so screens never reach into the icon set
/// directly. The glyphs match the web traveler site (apps/web
/// src/components/icons.tsx), so the same idea uses the same drawing on
/// every client.
abstract final class TravelIcons {
  // Destination, account, and preference controls.
  static const TravelIconData open = HugeIcons.strokeRoundedArrowUpRight01;
  static const TravelIconData camper = HugeIcons.strokeRoundedCamper;
  static const TravelIconData city = HugeIcons.strokeRoundedCity02;
  static const TravelIconData favourite = HugeIcons.strokeRoundedFavourite;
  static const TravelIconData filters = HugeIcons.strokeRoundedFilterHorizontal;
  static const TravelIconData surprise = HugeIcons.strokeRoundedHotAirBalloon;
  static const TravelIconData coast = HugeIcons.strokeRoundedIsland;
  static const TravelIconData night = HugeIcons.strokeRoundedMoon02;
  static const TravelIconData mountains = HugeIcons.strokeRoundedMountainSnow;
  static const TravelIconData alerts = HugeIcons.strokeRoundedNotification02;
  static const TravelIconData sort = HugeIcons.strokeRoundedSorting01;
  static const TravelIconData document = HugeIcons.strokeRoundedFile01;
  static const TravelIconData identity = HugeIcons.strokeRoundedIdentityCard;
  static const TravelIconData appearance = HugeIcons.strokeRoundedContrast;
  static const TravelIconData delete = HugeIcons.strokeRoundedDelete02;
  static const TravelIconData compass = HugeIcons.strokeRoundedCompass01;
  static const TravelIconData biometrics = HugeIcons.strokeRoundedFingerPrint;
  static const TravelIconData support = HugeIcons.strokeRoundedCustomerSupport;
  static const TravelIconData history = HugeIcons.strokeRoundedHistory;
  static const TravelIconData day = HugeIcons.strokeRoundedSun01;
  static const TravelIconData noHaptics = HugeIcons.strokeRoundedVibrateOff;
  static const TravelIconData more = HugeIcons.strokeRoundedMoreHorizontal;
  static const TravelIconData device = HugeIcons.strokeRoundedSmartPhone01;
  static const TravelIconData camera = HugeIcons.strokeRoundedCamera01;
  static const TravelIconData gallery = HugeIcons.strokeRoundedImage02;
  static const TravelIconData privacy = HugeIcons.strokeRoundedSecurityLock;
  static const TravelIconData sandbox = HugeIcons.strokeRoundedTestTube01;
  static const TravelIconData protection = HugeIcons.strokeRoundedSecurityCheck;
  static const TravelIconData lightTouch =
      HugeIcons.strokeRoundedTouchInteraction01;
  static const TravelIconData translate = HugeIcons.strokeRoundedTranslation;
  static const TravelIconData verified =
      HugeIcons.strokeRoundedCheckmarkBadge01;
  static const TravelIconData haptics = HugeIcons.strokeRoundedVibrate;

  // Selected state keeps its fill when the reader changes the accent color.
  static const TravelIconData saved = [
    [
      'path',
      <String, dynamic>{
        'd':
            'M12 21C9.6 19.5 2 14 2 8.4C2 5.2 4.3 3 7.3 3C9.3 3 11 4 12 5.7C13 4 14.7 3 16.7 3C19.7 3 22 5.2 22 8.4C22 14 14.4 19.5 12 21Z',
        'fill': 'currentColor',
        'stroke': 'currentColor',
        'strokeLinejoin': 'round',
        'strokeWidth': '1.5',
      },
    ],
  ];

  // Products. Every [OfferKind] maps to one of these in its kind view.
  static const TravelIconData language = HugeIcons.strokeRoundedGlobe02;
  static const TravelIconData hotel = HugeIcons.strokeRoundedBedDouble;
  static const TravelIconData flight = HugeIcons.strokeRoundedAirplane01;
  static const TravelIconData car = HugeIcons.strokeRoundedCar01;

  // Navigation. The tabs are Explore (where search lives, so its glyph is
  // the search glass), My Trips and Account (DESIGN.md, mobile.md 3.1).
  static const TravelIconData explore = HugeIcons.strokeRoundedSearch01;
  static const TravelIconData trips = HugeIcons.strokeRoundedLuggage01;
  static const TravelIconData account = HugeIcons.strokeRoundedUser;
  static const TravelIconData next = HugeIcons.strokeRoundedArrowRight01;

  /// The iOS back chevron (glass circle) and the Material back arrow.
  static const TravelIconData back = HugeIcons.strokeRoundedArrowLeft01;
  static const TravelIconData backArrow = HugeIcons.strokeRoundedArrowLeft02;
  static const TravelIconData close = HugeIcons.strokeRoundedCancel01;

  /// The price stub's facts chevron: up while the price details sheet is
  /// closed, down while it is open.
  static const TravelIconData chevronUp = HugeIcons.strokeRoundedArrowUp01;
  static const TravelIconData chevronDown = HugeIcons.strokeRoundedArrowDown01;

  // Search and fields.
  static const TravelIconData search = HugeIcons.strokeRoundedSearch01;
  static const TravelIconData location = HugeIcons.strokeRoundedLocation01;
  static const TravelIconData guests = HugeIcons.strokeRoundedUserGroup;
  static const TravelIconData takeoff =
      HugeIcons.strokeRoundedAirplaneTakeOff01;

  /// The results header's search stub edits the search (never a filter
  /// glyph: hotels and flights have no filter sheet).
  static const TravelIconData edit = HugeIcons.strokeRoundedPencilEdit02;
  static const TravelIconData calendar = HugeIcons.strokeRoundedCalendar03;

  /// The route arrow between two codes or two times ("YYZ → BZE"), drawn
  /// inline by `RouteText` (PM decision 107).
  static const TravelIconData routeArrow = HugeIcons.strokeRoundedArrowRight02;
  static const TravelIconData swap =
      HugeIcons.strokeRoundedArrowDataTransferHorizontal;
  static const TravelIconData plus = HugeIcons.strokeRoundedPlusSign;
  static const TravelIconData minus = HugeIcons.strokeRoundedMinusSign;
  static const TravelIconData check = HugeIcons.strokeRoundedTick02;
  static const TravelIconData showPassword = HugeIcons.strokeRoundedView;
  static const TravelIconData hidePassword =
      HugeIcons.strokeRoundedViewOffSlash;

  // Rental car facts and pickup.
  static const TravelIconData seats = HugeIcons.strokeRoundedSeatSelector;
  static const TravelIconData bags = HugeIcons.strokeRoundedBriefcase01;
  static const TravelIconData doors = HugeIcons.strokeRoundedDoor01;
  static const TravelIconData transmission = HugeIcons.strokeRoundedSteering;
  static const TravelIconData fuel = HugeIcons.strokeRoundedFuelStation;
  static const TravelIconData airConditioning =
      HugeIcons.strokeRoundedSnowflake;
  static const TravelIconData mileage = HugeIcons.strokeRoundedRoad01;
  static const TravelIconData time = HugeIcons.strokeRoundedClock01;
  static const TravelIconData deposit = HugeIcons.strokeRoundedWallet01;
  static const TravelIconData included =
      HugeIcons.strokeRoundedCheckmarkCircle02;
  static const TravelIconData excluded = HugeIcons.strokeRoundedCancelCircle;

  // Status and actions.
  static const TravelIconData refresh = HugeIcons.strokeRoundedRefresh;
  static const TravelIconData receipt = HugeIcons.strokeRoundedInvoice01;
  static const TravelIconData property = HugeIcons.strokeRoundedBuilding03;
  static const TravelIconData error = HugeIcons.strokeRoundedAlertCircle;
  static const TravelIconData warning = HugeIcons.strokeRoundedAlert02;
  static const TravelIconData info = HugeIcons.strokeRoundedInformationCircle;
  static const TravelIconData offline =
      HugeIcons.strokeRoundedWifiDisconnected02;
  static const TravelIconData photoMissing =
      HugeIcons.strokeRoundedImageNotFound01;

  // Amenities with a glyph (mobile.md 4.8): only these three; any other
  // amenity reads as text alone.
  static const TravelIconData wifi = HugeIcons.strokeRoundedWifi01;
  static const TravelIconData airVent = HugeIcons.strokeRoundedAirVent;
  static const TravelIconData pool = HugeIcons.strokeRoundedSwimming;

  /// Copying a booking reference ("Copy booking reference").
  static const TravelIconData copy = HugeIcons.strokeRoundedCopy01;

  /// Booking help and Travel support.
  static const TravelIconData help = HugeIcons.strokeRoundedHelpCircle;

  /// The coins of a fee, late or ended cancellation tier (the web's
  /// `.cancel-tier` glyph); free uses [included], none uses [excluded].
  static const TravelIconData fee = HugeIcons.strokeRoundedCoins01;

  /// Stroke at rest (mobile.md 4.8).
  static const double restStroke = 1.6;

  /// Stroke for the selected state of a navigation or product icon. Stroke
  /// Rounded has no filled variant, so selection thickens the line instead
  /// (the web "bold" weight).
  static const double selectedStroke = 2.1;

  /// How far a glyph that sits inline with text may grow with the reader's
  /// text size: 1.5x its base size (PM decision 66).
  static const double maxGlyphScale = 1.5;

  /// The size to draw an inline glyph of [base] size at: it follows the
  /// reader's text scaler (iOS Dynamic Type, Android font size), capped at
  /// [maxGlyphScale] times [base]. Glyphs beside text in pills, ticket cells,
  /// notices, chips, list, stamp and spec rows use it; fixed chrome (the tab
  /// bar, 44 pt circles, the navigation bar) keeps its size.
  static double glyphSize(BuildContext context, double base) => math.min(
    MediaQuery.maybeTextScalerOf(context)?.scale(base) ?? base,
    base * maxGlyphScale,
  );
}

/// Renders a [TravelIcons] glyph. Like Flutter's `Icon`, size and color come
/// from the ambient [IconTheme] unless given, so navigation bars, chips and
/// buttons tint it for their states. Icons are decorative by default; pass
/// [semanticLabel] only for an icon that carries meaning on its own.
///
/// A glyph that sits inline with text passes [scaleWithText]: it then grows
/// with the reader's text size, capped at 1.5x ([TravelIcons.glyphSize]).
/// Fixed chrome leaves it off.
class TravelIcon extends StatelessWidget {
  const TravelIcon(
    this.icon, {
    this.size,
    this.color,
    this.strokeWidth,
    this.semanticLabel,
    this.scaleWithText = false,
    super.key,
  });

  final TravelIconData icon;

  /// The size at 100% text; the drawn size when [scaleWithText] is off.
  final double? size;
  final Color? color;
  final double? strokeWidth;
  final String? semanticLabel;

  /// Whether the glyph follows the reader's text size (capped at 1.5x).
  final bool scaleWithText;

  @override
  Widget build(BuildContext context) {
    final glyph = HugeIcon(
      icon: icon,
      size: scaleWithText
          ? TravelIcons.glyphSize(
              context,
              size ?? IconTheme.of(context).size ?? 24,
            )
          : size,
      color: color,
      strokeWidth: strokeWidth,
    );
    final label = semanticLabel;
    if (label == null) return ExcludeSemantics(child: glyph);
    return Semantics(
      label: trCopy(context, label),
      image: true,
      excludeSemantics: true,
      child: glyph,
    );
  }
}
