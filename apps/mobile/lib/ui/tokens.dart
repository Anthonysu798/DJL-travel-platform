/// "Ticket and Ledger": the native design tokens of the DJL traveler app.
/// Spec: docs/design/mobile.md section 4; brand: DESIGN.md, "Native traveler
/// app".
///
/// Every colour comes from packages/design-tokens/tokens.json through the
/// generated [TravelPalette]; translucent steps are taken from those roles
/// with `withValues(alpha:)`, never typed in.
library;

import 'package:flutter/material.dart';

import '../core/travel_palette.g.dart';

/// Colour roles (mobile.md 4.1). Lemon marks what is selected or next and is
/// never text; a price is always Ink; tiers use the success and warning
/// pairs as on the web.
abstract final class DjlColor {
  static const ink = TravelPalette.ink;

  /// Pressed or hovered Ink pill.
  static const inkHover = TravelPalette.accentHover;
  static const paper = TravelPalette.paper;

  /// The ground under task documents (DESIGN.md Muted).
  static const desk = TravelPalette.muted;

  /// Money stubs and stamp rows inside a white document: one step off white,
  /// so the stub reads as part of the same sheet, not the desk showing
  /// through.
  static const stub = TravelPalette.stub;
  static const hairline = TravelPalette.border;
  static const control = TravelPalette.controlBorder;
  static const secondary = TravelPalette.secondaryText;
  static const lemon = TravelPalette.tint;
  static const onLemon = TravelPalette.onTint;
  static const focus = TravelPalette.focus;

  static const success = TravelPalette.success;
  static const successSurface = TravelPalette.successSurface;
  static const warning = TravelPalette.warning;
  static const warningSurface = TravelPalette.warningSurface;
  static const error = TravelPalette.error;
  static const errorSurface = TravelPalette.errorSurface;
  static const errorBorder = TravelPalette.errorBorder;

  /// Text on Ink (the price stub, the refund tracker, toasts).
  static const onInk = TravelPalette.onInk;

  /// Quiet text on Ink: 74% white, 10.7:1 on Ink.
  static const onInkQuiet = TravelPalette.onInkQuiet;

  /// Perforations and hairlines on Ink: 22% white.
  static const onInkRule = TravelPalette.onInkRule;

  /// A disabled Lemon action on Ink: a raised Ink step.
  static const inkRaised = TravelPalette.inkRaised;

  /// The 1 px inset outline every photograph carries (pure black at 8%).
  static const photoOutline = TravelPalette.photoOutline;

  /// Frosted chrome (tab capsule, glass circles, the vertical switch over the
  /// cove). Flutter does not expose Reduce Transparency, so every frosted
  /// fill is at least 90% opaque and reads without its blur (mobile.md 4.9).
  /// Over the cove's worst case (its darkest pixel, documented in
  /// test/brand_theme_test.dart) it composites to #E6E7E7: Ink on it 15.6:1,
  /// Secondary 5.2:1.
  static final frost = paper.withValues(alpha: .9);
}

/// Spacing on the 4 pt rhythm (mobile.md 4.3).
abstract final class DjlSpace {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const section = 44.0;

  /// The page gutter on phones (20 pt iOS, 20 dp Android).
  static const gutter = 20.0;

  /// Documents sit 16 from the edge so their shadow ring aligns with text at
  /// 20.
  static const document = 16.0;

  /// Minimum touch targets.
  static const targetIos = 44.0;
  static const targetAndroid = 48.0;

  /// The target size for the ambient platform: 44 pt on iOS, 48 dp
  /// elsewhere.
  static double target(BuildContext context) =>
      switch (Theme.of(context).platform) {
        TargetPlatform.iOS || TargetPlatform.macOS => targetIos,
        _ => targetAndroid,
      };
}

/// Radii, concentric by construction: inner = outer minus the inset between
/// them (mobile.md 4.4).
abstract final class DjlRadius {
  static const check = 6.0;
  static const row = 12.0;
  static const control = 14.0;
  static const inner = 20.0;
  static const card = 24.0;
  static const document = 28.0;
  static const ticket = 32.0;

  /// The price stub: a 76 pt capsule holding a 52 pt pill at a 12 inset.
  static const priceStub = 38.0;
  static const pill = 999.0;
}

/// Ink-tinted layered shadows, always offset and blurred; the first layer is
/// a 1 px ring that stands in for a border (mobile.md 4.5).
abstract final class DjlShadow {
  static Color _ink(double alpha) => DjlColor.ink.withValues(alpha: alpha);

  /// A 1 px ring: chips at rest, outline pills.
  static List<BoxShadow> ring([double alpha = .08]) => [
    BoxShadow(color: _ink(alpha), spreadRadius: 1),
  ];

  /// Documents, result cards and trip stubs resting on the desk.
  static final rest = <BoxShadow>[
    BoxShadow(color: _ink(.05), spreadRadius: 1),
    BoxShadow(color: _ink(.04), offset: const Offset(0, 1), blurRadius: 2),
    BoxShadow(
      color: _ink(.10),
      offset: const Offset(0, 10),
      blurRadius: 24,
      spreadRadius: -14,
    ),
  ];

  /// The search ticket only (Raised Means Actionable).
  static final raised = <BoxShadow>[
    BoxShadow(color: _ink(.05), spreadRadius: 1),
    BoxShadow(color: _ink(.05), offset: const Offset(0, 1), blurRadius: 2),
    BoxShadow(
      color: _ink(.20),
      offset: const Offset(0, 22),
      blurRadius: 44,
      spreadRadius: -20,
    ),
  ];

  /// Floating chrome: the tab capsule, glass circles and the price stub. Its
  /// ring layer is the same 1 px ring as every other shadow (mobile.md 4.5).
  static final float = <BoxShadow>[
    BoxShadow(color: _ink(.06), spreadRadius: 1),
    BoxShadow(
      color: _ink(.16),
      offset: const Offset(0, 12),
      blurRadius: 32,
      spreadRadius: -10,
    ),
  ];

  /// The soft lift under an enabled Ink pill.
  static final pill = <BoxShadow>[
    BoxShadow(
      color: _ink(.24),
      offset: const Offset(0, 6),
      blurRadius: 14,
      spreadRadius: -8,
    ),
  ];
}

/// Motion (mobile.md 4.6). Implicit, interruptible animations only; every
/// duration collapses under reduced motion.
abstract final class DjlMotion {
  static const press = Duration(milliseconds: 160);
  static const fast = Duration(milliseconds: 150);
  static const status = Duration(milliseconds: 200);
  static const state = Duration(milliseconds: 220);
  static const fill = Duration(milliseconds: 240);
  static const enter = Duration(milliseconds: 320);
  static const exit = Duration(milliseconds: 140);
  static const errorIn = Duration(milliseconds: 200);
  static const errorOut = Duration(milliseconds: 120);
  static const stagger = Duration(milliseconds: 50);
  static const routeDraw = Duration(milliseconds: 600);

  /// cubic-bezier(.16, 1, .3, 1), the web's state curve.
  static const ease = Cubic(.16, 1, .3, 1);

  /// Exits are softer and quicker.
  static const exitEase = Cubic(.4, 0, 1, 1);

  static const pressScale = .96;
  static const cardPressScale = .98;
  static const staggerMax = 6;

  /// The enter rise and the exit drift, in points.
  static const rise = 8.0;

  /// The one reduce-motion reading (PM decision 104): whether the reader
  /// asks for reduced motion, through `MediaQuery.disableAnimations` (Android
  /// Remove animations, or a test) or the platform's accessibility features
  /// (iOS Reduce Motion, which never sets `disableAnimations`). Every motion
  /// token is read through it ([of]); [DjlMotionScope] rebuilds the app when
  /// the setting changes while it runs.
  static bool reduced(BuildContext context) =>
      (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
      (View.maybeOf(
            context,
          )?.platformDispatcher.accessibilityFeatures.reduceMotion ??
          false);

  /// [duration], or zero under reduced motion.
  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}

/// The reader's text size as a factor of the base size (1.0 is 100%), read
/// at 12 pt, where every platform still scales linearly: Android 14's
/// nonlinear font scaling leaves 100 sp unscaled at 200%, so a factor read
/// there would never reach a large-text layout (PM decision 109).
double djlTextScale(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(12) / 12;

/// From about 130% text, side-by-side layouts stack (anchors, stubs, ledger
/// values).
bool djlStacks(BuildContext context) => djlTextScale(context) >= 1.25;

/// From about 150% text, the price stub and other floating chrome unpin into
/// the page.
bool djlUnpins(BuildContext context) => djlTextScale(context) >= 1.45;

/// Increase Contrast (iOS): hairlines step up to Control Border, Secondary
/// text to Ink, frosted surfaces become opaque (mobile.md 4.9).
bool djlHighContrast(BuildContext context) =>
    MediaQuery.maybeHighContrastOf(context) ?? false;

/// The hairline for the reader's contrast setting.
Color djlHairline(BuildContext context) =>
    djlHighContrast(context) ? DjlColor.control : DjlColor.hairline;

/// Secondary text for the reader's contrast setting.
Color djlSecondary(BuildContext context) =>
    djlHighContrast(context) ? DjlColor.ink : DjlColor.secondary;
