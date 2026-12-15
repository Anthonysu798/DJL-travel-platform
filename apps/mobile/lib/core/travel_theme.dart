import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/theme.dart';
import 'travel_palette.g.dart';

/// The app's Material theme and the palette roles screens still read by
/// name. The theme itself is "Ticket and Ledger" (lib/ui/theme.dart, spec
/// docs/design/mobile.md); its colours come from travel_palette.g.dart,
/// generated from packages/design-tokens/tokens.json.
abstract final class TravelTheme {
  static const ink = TravelPalette.ink;
  static const paper = TravelPalette.paper;
  static const muted = TravelPalette.secondaryText;
  static const border = TravelPalette.border;
  static const accent = TravelPalette.accent;
  static const accentText = TravelPalette.accentText;
  static const error = TravelPalette.error;
  static const focus = TravelPalette.focus;

  static const SystemUiOverlayStyle systemOverlayStyle = djlSystemOverlayStyle;

  /// The light theme. [platform] picks the platform conventions (iOS
  /// presses scale instead of rippling, title styles); it defaults to the
  /// device's. [boldText] and [highContrast] follow the reader's settings;
  /// [DjlReaderSettings] applies them from the ambient MediaQuery.
  static ThemeData light({
    String? assetPackage,
    TargetPlatform? platform,
    bool boldText = false,
    bool highContrast = false,
  }) => djlTheme(
    assetPackage: assetPackage,
    platform: platform,
    boldText: boldText,
    highContrast: highContrast,
  );
}
