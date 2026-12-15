/// The Material theme under the "Ticket and Ledger" components.
///
/// Stock widgets that screens and tests find by type (FilledButton,
/// OutlinedButton, TextButton, FilterChip, Switch, NavigationBar, TextField)
/// are themed into the DJL world here instead of being replaced, so the
/// finder contract holds while the look changes (mobile.md 8.10 and 11).
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';
import 'type.dart';

/// Status bar and navigation bar styling over the light app (dark glyphs on
/// Paper and the desk).
const djlSystemOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarBrightness: Brightness.light,
  statusBarIconBrightness: Brightness.dark,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemStatusBarContrastEnforced: false,
  systemNavigationBarContrastEnforced: false,
);

// Lemon (tint) is the brand accent, as on the web traveler site: it marks
// selection (navigation indicator, selected chips and segments, text
// selection) and nothing else. Containers, filled fields and tracks sit on
// neutral surfaces, so a lemon area always means "selected".
//
// Material derives these widget defaults from the scheme:
// - secondaryContainer: navigation indicator, selected segment and chip,
//   tonal buttons. This is selection, so it stays lemon.
// - primaryContainer, tertiaryContainer and the Fixed roles: FABs, badges and
//   accent cards. Neutral here; a screen that wants a lemon accent asks for
//   DjlColor.lemon explicitly.
// - surfaceContainer*: filled text fields, filled cards, switch and slider
//   tracks, menus and sheets. Neutral greys from the palette.
const _scheme = ColorScheme(
  brightness: Brightness.light,
  primary: DjlColor.ink,
  onPrimary: DjlColor.paper,
  primaryContainer: DjlColor.desk,
  onPrimaryContainer: DjlColor.ink,
  primaryFixed: DjlColor.desk,
  primaryFixedDim: DjlColor.hairline,
  onPrimaryFixed: DjlColor.ink,
  onPrimaryFixedVariant: DjlColor.secondary,
  secondary: DjlColor.ink,
  onSecondary: DjlColor.paper,
  secondaryContainer: DjlColor.lemon,
  onSecondaryContainer: DjlColor.onLemon,
  secondaryFixed: DjlColor.desk,
  secondaryFixedDim: DjlColor.hairline,
  onSecondaryFixed: DjlColor.ink,
  onSecondaryFixedVariant: DjlColor.secondary,
  tertiary: DjlColor.ink,
  onTertiary: DjlColor.paper,
  tertiaryContainer: DjlColor.desk,
  onTertiaryContainer: DjlColor.ink,
  tertiaryFixed: DjlColor.desk,
  tertiaryFixedDim: DjlColor.hairline,
  onTertiaryFixed: DjlColor.ink,
  onTertiaryFixedVariant: DjlColor.secondary,
  error: DjlColor.error,
  onError: DjlColor.paper,
  errorContainer: DjlColor.errorSurface,
  onErrorContainer: DjlColor.error,
  surface: DjlColor.paper,
  onSurface: DjlColor.ink,
  surfaceDim: DjlColor.desk,
  surfaceBright: DjlColor.paper,
  surfaceContainerLowest: DjlColor.paper,
  surfaceContainerLow: DjlColor.paper,
  surfaceContainer: DjlColor.paper,
  surfaceContainerHigh: DjlColor.desk,
  surfaceContainerHighest: DjlColor.hairline,
  onSurfaceVariant: DjlColor.secondary,
  outline: DjlColor.control,
  outlineVariant: DjlColor.hairline,
  shadow: DjlColor.ink,
  scrim: DjlColor.ink,
  inverseSurface: DjlColor.ink,
  onInverseSurface: DjlColor.onInk,
  inversePrimary: DjlColor.lemon,
  surfaceTint: DjlColor.ink,
);

/// The light DJL theme for [platform] and the reader's [boldText] and
/// [highContrast] settings. There is no dark theme this release (mobile.md
/// 4.9): the app stays light when the system is dark.
ThemeData djlTheme({
  String? assetPackage,
  TargetPlatform? platform,
  bool boldText = false,
  bool highContrast = false,
}) {
  final target = platform ?? defaultTargetPlatform;
  final ios = target == TargetPlatform.iOS || target == TargetPlatform.macOS;
  final t = DjlType.resolve(
    boldText: boldText,
    highContrast: highContrast,
    assetPackage: assetPackage,
  );
  final hairline = highContrast ? DjlColor.control : DjlColor.hairline;
  final secondary = t.secondary;
  const control = BorderRadius.all(Radius.circular(DjlRadius.control));
  const pill = StadiumBorder();
  final minimum = ios ? DjlSpace.targetIos : DjlSpace.targetAndroid;

  BorderSide outline(Set<WidgetState> states) {
    if (states.contains(WidgetState.focused)) {
      return const BorderSide(color: DjlColor.focus, width: 2);
    }
    if (states.contains(WidgetState.disabled)) {
      return BorderSide(color: hairline);
    }
    return BorderSide(color: highContrast ? DjlColor.control : hairline);
  }

  final textTheme = TextTheme(
    displayLarge: t.display,
    displayMedium: t.display,
    displaySmall: t.largeTitle,
    headlineLarge: t.title1,
    headlineMedium: t.title1,
    headlineSmall: t.title2,
    titleLarge: t.section,
    titleMedium: t.headline,
    titleSmall: t.label,
    bodyLarge: t.body,
    bodyMedium: t.callout,
    bodySmall: t.caption,
    labelLarge: t.button,
    labelMedium: t.geist(12, 560, height: 1.2),
    labelSmall: t.geist(11.5, 560, height: 1.2),
  );

  final buttonLabel = WidgetStatePropertyAll(t.button);

  return ThemeData(
    useMaterial3: true,
    colorScheme: _scheme,
    platform: target,
    fontFamily: DjlType.family,
    package: assetPackage,
    fontFamilyFallback: DjlType.fallback,
    textTheme: textTheme,
    primaryTextTheme: textTheme.apply(
      bodyColor: DjlColor.paper,
      displayColor: DjlColor.paper,
    ),
    canvasColor: DjlColor.paper,
    scaffoldBackgroundColor: DjlColor.desk,
    // Opaque neutral overlays: a hovered or focused row turns light grey,
    // never lemon. Keyboard focus is shown by the Ink focus outline.
    focusColor: DjlColor.desk,
    hoverColor: DjlColor.desk,
    highlightColor: Colors.transparent,
    disabledColor: secondary,
    dividerColor: hairline,
    // iOS presses scale instead of rippling; Android keeps its ripple.
    splashFactory: ios ? NoSplash.splashFactory : InkRipple.splashFactory,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    iconTheme: const IconThemeData(color: DjlColor.ink, size: 22),
    appBarTheme: AppBarTheme(
      backgroundColor: DjlColor.desk,
      foregroundColor: DjlColor.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: ios ? t.headline : t.appBarTitle,
      systemOverlayStyle: djlSystemOverlayStyle,
    ),
    cardTheme: CardThemeData(
      color: DjlColor.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(DjlRadius.card)),
        side: BorderSide(color: hairline),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: DjlColor.paper,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(DjlRadius.document)),
      ),
      titleTextStyle: t.title2,
      contentTextStyle: t.body,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: DjlColor.paper,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: DjlColor.paper,
      dragHandleColor: hairline,
      dragHandleSize: const Size(36, 5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(DjlRadius.ticket),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: DjlColor.ink,
      contentTextStyle: t.callout.copyWith(color: DjlColor.onInk),
      actionTextColor: DjlColor.lemon,
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(DjlRadius.control)),
      ),
    ),
    dividerTheme: DividerThemeData(color: hairline, space: 1, thickness: 1),
    listTileTheme: ListTileThemeData(
      iconColor: DjlColor.ink,
      textColor: DjlColor.ink,
      titleTextStyle: t.geist(16, 560, height: 1.3),
      subtitleTextStyle: t.caption,
      minVerticalPadding: 10,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(DjlRadius.row)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 80,
      backgroundColor: DjlColor.paper,
      indicatorColor: DjlColor.lemon,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      indicatorShape: pill,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? DjlColor.onLemon
              : secondary,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? t.geist(12, 700, height: 1.2)
            : t.geist(12, 560, height: 1.2, color: secondary),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: DjlColor.paper,
      indicatorColor: DjlColor.lemon,
      indicatorShape: pill,
      selectedIconTheme: const IconThemeData(color: DjlColor.onLemon),
      unselectedIconTheme: IconThemeData(color: secondary),
      selectedLabelTextStyle: t.geist(12, 700, height: 1.2),
      unselectedLabelTextStyle: t.geist(12, 560, height: 1.2, color: secondary),
    ),
    chipTheme: ChipThemeData(
      color: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return DjlColor.desk;
        if (states.contains(WidgetState.selected)) return DjlColor.lemon;
        return DjlColor.paper;
      }),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.focused)) {
          return const BorderSide(color: DjlColor.focus, width: 2);
        }
        if (states.contains(WidgetState.selected)) {
          return highContrast
              ? const BorderSide(color: DjlColor.ink)
              : const BorderSide(color: Colors.transparent);
        }
        return BorderSide(color: highContrast ? DjlColor.ink : hairline);
      }),
      shape: pill,
      labelStyle: t.label.copyWith(
        color: WidgetStateColor.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? secondary : DjlColor.ink,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      checkmarkColor: DjlColor.onLemon,
      surfaceTintColor: Colors.transparent,
      showCheckmark: true,
      pressElevation: 0,
      elevation: 0,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(minimum, minimum)),
        shape: const WidgetStatePropertyAll(pill),
        textStyle: WidgetStatePropertyAll(t.label),
        side: WidgetStatePropertyAll(BorderSide(color: hairline)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? DjlColor.lemon
              : DjlColor.paper,
        ),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return secondary;
          return states.contains(WidgetState.selected)
              ? DjlColor.onLemon
              : DjlColor.ink;
        }),
      ),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: DjlColor.ink,
      selectionColor: DjlColor.lemon,
      selectionHandleColor: DjlColor.ink,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(pill),
        textStyle: buttonLabel,
        minimumSize: WidgetStatePropertyAll(Size(minimum, 52)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        ),
        elevation: const WidgetStatePropertyAll(0),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        // Disabled: a Hairline capsule, visible on Paper and on the desk
        // grounds of task screens.
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return DjlColor.hairline;
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.pressed)) {
            return DjlColor.inkHover;
          }
          return DjlColor.ink;
        }),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? secondary
              : DjlColor.paper,
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? const BorderSide(color: DjlColor.lemon, width: 2)
              : null,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(pill),
        textStyle: buttonLabel,
        minimumSize: WidgetStatePropertyAll(Size(minimum, minimum)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.pressed) ||
                  states.contains(WidgetState.hovered)
              ? DjlColor.desk
              : DjlColor.paper,
        ),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? secondary : DjlColor.ink,
        ),
        side: WidgetStateProperty.resolveWith(outline),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(minimum, minimum)),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: const WidgetStatePropertyAll(pill),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? secondary : DjlColor.ink,
        ),
        textStyle: WidgetStatePropertyAll(
          t
              .geist(15, 620, height: 1.25)
              .copyWith(
                decoration: TextDecoration.underline,
                decorationColor: DjlColor.ink.withValues(alpha: .28),
                decorationThickness: 1.4,
              ),
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? const BorderSide(color: DjlColor.focus, width: 2)
              : null,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(minimum, minimum)),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? secondary : DjlColor.ink,
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return DjlColor.desk;
        return states.contains(WidgetState.selected)
            ? DjlColor.ink
            : DjlColor.desk;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.transparent
            : DjlColor.control,
      ),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return DjlColor.paper;
        return states.contains(WidgetState.disabled)
            ? DjlColor.hairline
            : DjlColor.control;
      }),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? DjlColor.control
            : DjlColor.ink,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(DjlRadius.check)),
      ),
      checkColor: const WidgetStatePropertyAll(DjlColor.paper),
      // Disabled stays legible: a checked box turns Control Border, an
      // unchecked one keeps a Hairline edge.
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return states.contains(WidgetState.selected)
              ? DjlColor.control
              : DjlColor.paper;
        }
        if (states.contains(WidgetState.selected)) return DjlColor.ink;
        return DjlColor.paper;
      }),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const BorderSide(color: Colors.transparent);
        }
        if (states.contains(WidgetState.disabled)) {
          return const BorderSide(color: DjlColor.hairline, width: 1.5);
        }
        if (states.contains(WidgetState.focused)) {
          return const BorderSide(color: DjlColor.focus, width: 2);
        }
        return const BorderSide(color: DjlColor.control, width: 1.5);
      }),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: DjlColor.ink,
      linearTrackColor: hairline,
      circularTrackColor: Colors.transparent,
      linearMinHeight: 2,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: DjlColor.paper,
      hoverColor: DjlColor.desk,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      labelStyle: t.geist(16, 450, color: secondary),
      floatingLabelStyle: t.geist(15, 600),
      hintStyle: t.geist(16, 450, color: secondary),
      helperStyle: t.caption,
      helperMaxLines: 3,
      errorStyle: t.geist(14, 600, color: DjlColor.error),
      errorMaxLines: 3,
      prefixIconColor: secondary,
      suffixIconColor: secondary,
      border: const OutlineInputBorder(borderRadius: control),
      enabledBorder: const OutlineInputBorder(
        borderRadius: control,
        borderSide: BorderSide(color: DjlColor.control),
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: control,
        borderSide: BorderSide(color: DjlColor.focus, width: 1.5),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: control,
        borderSide: BorderSide(color: hairline),
      ),
      errorBorder: const OutlineInputBorder(
        borderRadius: control,
        borderSide: BorderSide(color: DjlColor.error, width: 1.5),
      ),
      focusedErrorBorder: const OutlineInputBorder(
        borderRadius: control,
        borderSide: BorderSide(color: DjlColor.error, width: 2),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: DjlColor.paper,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: DjlColor.paper,
      headerForegroundColor: DjlColor.ink,
      subHeaderForegroundColor: secondary,
      dayForegroundColor: _calendarForeground,
      dayBackgroundColor: _calendarBackground,
      todayForegroundColor: _calendarForeground,
      todayBackgroundColor: _calendarBackground,
      todayBorder: const BorderSide(color: DjlColor.focus),
      yearForegroundColor: _calendarForeground,
      yearBackgroundColor: _calendarBackground,
      dividerColor: hairline,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(DjlRadius.document)),
      ),
    ),
    cupertinoOverrideTheme: CupertinoThemeData(
      brightness: Brightness.light,
      primaryColor: DjlColor.ink,
      primaryContrastingColor: DjlColor.paper,
      scaffoldBackgroundColor: DjlColor.desk,
      barBackgroundColor: DjlColor.frost,
      textTheme: CupertinoTextThemeData(
        primaryColor: DjlColor.ink,
        textStyle: t.body,
        navTitleTextStyle: t.headline,
        navLargeTitleTextStyle: t.largeTitle,
        dateTimePickerTextStyle: t.geist(21, 450),
        pickerTextStyle: t.geist(21, 450),
      ),
    ),
  );
}

final _calendarForeground = WidgetStateProperty.resolveWith<Color>(
  (states) => states.contains(WidgetState.selected)
      ? DjlColor.paper
      : states.contains(WidgetState.disabled)
      ? DjlColor.control
      : DjlColor.ink,
);

final _calendarBackground = WidgetStateProperty.resolveWith<Color>(
  (states) =>
      states.contains(WidgetState.selected) ? DjlColor.ink : Colors.transparent,
);

/// Applies the reader's Bold Text and Increase Contrast settings to the
/// Material theme below it, so themed stock widgets (buttons, chips, fields,
/// the navigation bar) follow them as the DJL components do. Place it in
/// `MaterialApp.builder`; it keeps the ambient theme's platform.
class DjlReaderSettings extends StatelessWidget {
  const DjlReaderSettings({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bold = MediaQuery.maybeBoldTextOf(context) ?? false;
    final contrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    if (!bold && !contrast) return child;
    return Theme(
      data: djlTheme(
        assetPackage: DjlType.of(context).assetPackage,
        platform: Theme.of(context).platform,
        boldText: bold,
        highContrast: contrast,
      ),
      child: child,
    );
  }
}
