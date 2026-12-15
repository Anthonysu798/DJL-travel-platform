import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/ui/theme.dart';
import 'package:djl_travel/ui/tokens.dart';
import 'package:djl_travel/ui/type.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color foreground, Color background) {
  // A translucent foreground is measured as painted over its background.
  final painted = Color.alphaBlend(foreground, background);
  final a = painted.computeLuminance();
  final b = background.computeLuminance();
  final lighter = a > b ? a : b;
  final darker = a < b ? a : b;
  return (lighter + .05) / (darker + .05);
}

/// The darkest pixel of the Explore cove (assets/images/home/hero-cove.webp,
/// measured over every pixel of the packaged 2400 x 1029 image, unblurred):
/// the worst-case ground under the frosted vertical switch, whatever the
/// crop. Not drawn, so it is kept here rather than in the app's palette
/// (packages/design-tokens/verify.py allows no local colour in lib).
const _coveDarkest = Color(0xFF05110B);

/// The 90% frost as painted over the cove's darkest pixel.
final _frostOverCove = Color.alphaBlend(DjlColor.frost, _coveDarkest);

void main() {
  test('brand foregrounds retain WCAG contrast on their intended surfaces', () {
    const p = <(String, Color, Color, double)>[
      ('body on paper', TravelPalette.ink, TravelPalette.paper, 4.5),
      ('input label', TravelPalette.secondaryText, TravelPalette.surface, 4.5),
      ('disabled label', TravelPalette.secondaryText, TravelPalette.muted, 4.5),
      ('primary action', TravelPalette.accentText, TravelPalette.accent, 4.5),
      (
        'pressed action',
        TravelPalette.accentText,
        TravelPalette.accentHover,
        4.5,
      ),
      ('selected content', TravelPalette.onTint, TravelPalette.tint, 4.5),
      ('neutral container text', TravelPalette.ink, TravelPalette.muted, 4.5),
      ('text on deep container', TravelPalette.ink, TravelPalette.border, 4.5),
      ('error text', TravelPalette.error, TravelPalette.errorSurface, 4.5),
      ('inline field error', TravelPalette.error, TravelPalette.surface, 4.5),
      ('inline error on page', TravelPalette.error, TravelPalette.paper, 4.5),
      ('error outline', TravelPalette.error, TravelPalette.surface, 3),
      ('route text', TravelPalette.onHarbor, TravelPalette.harbor, 4.5),
      ('route icon', TravelPalette.seafoam, TravelPalette.harbor, 3),
      ('input boundary', TravelPalette.controlBorder, TravelPalette.surface, 3),
      ('focus ring', TravelPalette.focus, TravelPalette.paper, 3),
    ];

    for (final (label, foreground, background, minimum) in p) {
      final foregroundLuminance = foreground.computeLuminance();
      final backgroundLuminance = background.computeLuminance();
      final lighter = foregroundLuminance > backgroundLuminance
          ? foregroundLuminance
          : backgroundLuminance;
      final darker = foregroundLuminance < backgroundLuminance
          ? foregroundLuminance
          : backgroundLuminance;
      expect(
        (lighter + .05) / (darker + .05),
        greaterThanOrEqualTo(minimum),
        reason: label,
      );
    }
  });

  testWidgets(
    'rendered choice and filter chip labels match their surface roles',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: TravelTheme.light(),
          home: Scaffold(
            body: Wrap(
              children: [
                ChoiceChip(
                  label: const Text('One way'),
                  selected: true,
                  onSelected: (_) {},
                ),
                ChoiceChip(
                  label: const Text('Round trip'),
                  selected: false,
                  onSelected: (_) {},
                ),
                FilterChip(
                  label: const Text('Nonstop'),
                  selected: true,
                  onSelected: (_) {},
                ),
              ],
            ),
          ),
        ),
      );

      Color? foreground(String label) =>
          DefaultTextStyle.of(tester.element(find.text(label))).style.color;
      // Selected chips read On Lemon on Lemon; chips at rest read Ink on
      // Paper (Ticket and Ledger: chip labels are 14 / 600 Ink).
      expect(foreground('One way'), TravelPalette.onTint);
      expect(foreground('Round trip'), TravelPalette.ink);
      expect(foreground('Nonstop'), TravelPalette.onTint);
    },
  );

  test('Material and Cupertino selections use brand palette roles', () {
    final theme = TravelTheme.light();
    const selected = {WidgetState.selected};
    const disabled = {WidgetState.disabled};
    const pressed = {WidgetState.pressed};

    expect(theme.colorScheme.primary, TravelPalette.accent);
    expect(theme.colorScheme.onPrimary, TravelPalette.accentText);
    expect(theme.cupertinoOverrideTheme?.primaryColor, TravelPalette.accent);
    expect(theme.navigationBarTheme.indicatorColor, TravelPalette.tint);
    expect(
      theme.datePickerTheme.subHeaderForegroundColor,
      TravelPalette.secondaryText,
    );
    expect(
      theme.navigationBarTheme.iconTheme?.resolve(selected)?.color,
      TravelPalette.onTint,
    );
    expect(theme.chipTheme.color?.resolve(selected), TravelPalette.tint);
    expect(theme.chipTheme.color?.resolve(disabled), TravelPalette.muted);
    expect(
      theme.datePickerTheme.dayBackgroundColor?.resolve(selected),
      TravelPalette.accent,
    );
    expect(
      theme.datePickerTheme.dayForegroundColor?.resolve(selected),
      TravelPalette.accentText,
    );
    expect(
      theme.filledButtonTheme.style?.backgroundColor?.resolve(pressed),
      TravelPalette.accentHover,
    );
    // A disabled Ink action is a Hairline capsule, so it stays visible on
    // the desk of task screens as well as on Paper.
    expect(
      theme.filledButtonTheme.style?.backgroundColor?.resolve(disabled),
      TravelPalette.border,
    );
    expect(
      theme.filledButtonTheme.style?.foregroundColor?.resolve(disabled),
      TravelPalette.secondaryText,
    );
    expect(theme.textSelectionTheme.selectionHandleColor, TravelPalette.accent);
    expect(
      theme.appBarTheme.systemOverlayStyle?.statusBarIconBrightness,
      Brightness.dark,
    );
    final segmented = theme.segmentedButtonTheme.style!;
    expect(segmented.backgroundColor?.resolve(selected), TravelPalette.tint);
    expect(segmented.foregroundColor?.resolve(selected), TravelPalette.onTint);
    expect(
      segmented.foregroundColor?.resolve(disabled),
      TravelPalette.secondaryText,
    );
    expect(theme.inputDecorationTheme.errorStyle?.color, TravelPalette.error);
  });

  test('containers and filled fields are neutral; lemon marks selection', () {
    final theme = TravelTheme.light();
    final scheme = theme.colorScheme;
    // Paper and surface share a value today; listing them as roles keeps
    // the check right if either changes.
    final neutral = [
      TravelPalette.surface,
      TravelPalette.paper,
      TravelPalette.muted,
      TravelPalette.border,
    ];
    for (final (role, color) in [
      ('primaryContainer', scheme.primaryContainer),
      ('tertiaryContainer', scheme.tertiaryContainer),
      ('primaryFixed', scheme.primaryFixed),
      ('secondaryFixed', scheme.secondaryFixed),
      ('tertiaryFixed', scheme.tertiaryFixed),
      ('surface', scheme.surface),
      ('surfaceContainerLowest', scheme.surfaceContainerLowest),
      ('surfaceContainerLow', scheme.surfaceContainerLow),
      ('surfaceContainer', scheme.surfaceContainer),
      ('surfaceContainerHigh', scheme.surfaceContainerHigh),
      ('surfaceContainerHighest', scheme.surfaceContainerHighest),
      ('input fill', theme.inputDecorationTheme.fillColor!),
      ('input hover', theme.inputDecorationTheme.hoverColor!),
      ('hover overlay', theme.hoverColor),
      ('focus overlay', theme.focusColor),
      ('progress track', theme.progressIndicatorTheme.linearTrackColor!),
      ('date header', theme.datePickerTheme.headerBackgroundColor!),
    ]) {
      expect(neutral, contains(color), reason: role);
    }
    // Text on the neutral containers stays ink, not lemon-paired.
    expect(scheme.onPrimaryContainer, TravelPalette.ink);
    expect(scheme.onTertiaryContainer, TravelPalette.ink);
    expect(theme.datePickerTheme.headerForegroundColor, TravelPalette.ink);

    // Selection keeps the accent.
    expect(scheme.secondaryContainer, TravelPalette.tint);
    expect(scheme.onSecondaryContainer, TravelPalette.onTint);
    expect(theme.textSelectionTheme.selectionColor, TravelPalette.tint);
  });

  testWidgets('rendered filled fields and filled cards are not lemon', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: TravelTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              TextField(decoration: InputDecoration(labelText: 'Destination')),
              Card.filled(child: SizedBox(width: 40, height: 40)),
            ],
          ),
        ),
      ),
    );
    final decorators = tester
        .widgetList<InputDecorator>(find.byType(InputDecorator))
        .toList();
    expect(decorators, hasLength(1));
    for (final decorator in decorators) {
      final resolved = decorator.decoration.applyDefaults(
        Theme.of(tester.element(find.byWidget(decorator))).inputDecorationTheme,
      );
      expect(resolved.filled, isTrue);
      expect(resolved.fillColor, isNot(TravelPalette.tint));
      expect(resolved.hoverColor, isNot(TravelPalette.tint));
    }
    final card = tester.widget<Material>(
      find
          .descendant(of: find.byType(Card), matching: find.byType(Material))
          .first,
    );
    expect(card.color, isNot(TravelPalette.tint));
    expect(card.color, TravelPalette.surface);
  });

  test('native token pairs from mobile.md 4.1 keep their contrast', () {
    final pairs = <(String, Color, Color, double)>[
      ('ink on paper', DjlColor.ink, DjlColor.paper, 4.5),
      ('ink on desk', DjlColor.ink, DjlColor.desk, 4.5),
      ('ink on stub', DjlColor.ink, DjlColor.stub, 4.5),
      ('ink on lemon', DjlColor.onLemon, DjlColor.lemon, 4.5),
      ('secondary on paper', DjlColor.secondary, DjlColor.paper, 4.5),
      ('secondary on desk', DjlColor.secondary, DjlColor.desk, 4.5),
      ('secondary on stub', DjlColor.secondary, DjlColor.stub, 4.5),
      (
        'secondary on hairline pill',
        DjlColor.secondary,
        DjlColor.hairline,
        4.5,
      ),
      (
        'success on its surface',
        DjlColor.success,
        DjlColor.successSurface,
        4.5,
      ),
      ('success on paper', DjlColor.success, DjlColor.paper, 4.5),
      (
        'warning on its surface',
        DjlColor.warning,
        DjlColor.warningSurface,
        4.5,
      ),
      ('warning on paper', DjlColor.warning, DjlColor.paper, 4.5),
      ('warning on stub', DjlColor.warning, DjlColor.stub, 4.5),
      ('error on its surface', DjlColor.error, DjlColor.errorSurface, 4.5),
      ('white on Ink', DjlColor.onInk, DjlColor.ink, 4.5),
      ('74% white on Ink', DjlColor.onInkQuiet, DjlColor.ink, 4.5),
      (
        'quiet text on Ink Raised',
        DjlColor.onInkQuiet,
        DjlColor.inkRaised,
        4.5,
      ),
      ('Lemon action edge on Ink', DjlColor.lemon, DjlColor.ink, 3),
      ('control border on paper', DjlColor.control, DjlColor.paper, 3),
      ('control border on stub', DjlColor.control, DjlColor.stub, 3),
      // The frost is translucent: it is measured as painted over the
      // cove's darkest pixel, the worst ground the switch can sit on (PM
      // decision 132 (21)), not as the frost colour alone.
      ('ink on 90% frost over the cove', DjlColor.ink, _frostOverCove, 4.5),
      (
        'secondary on 90% frost over the cove',
        DjlColor.secondary,
        _frostOverCove,
        4.5,
      ),
    ];
    for (final (label, foreground, background, minimum) in pairs) {
      expect(
        _contrast(foreground, background),
        greaterThanOrEqualTo(minimum),
        reason: label,
      );
    }
    // The measured values the spec records.
    expect(_contrast(DjlColor.onInkQuiet, DjlColor.ink), closeTo(10.7, .1));
    expect(_contrast(DjlColor.secondary, DjlColor.stub), closeTo(6.0, .1));
    // The disabled Ink pill's text (lib/ui/actions.dart says 5.27:1).
    expect(
      _contrast(DjlColor.secondary, DjlColor.hairline),
      closeTo(5.27, .005),
    );
    // The frost over the cove's worst case (_coveDarkest above).
    expect(_frostOverCove.toARGB32(), 0xFFE6E7E7);
    expect(_contrast(DjlColor.ink, _frostOverCove), closeTo(15.6, .05));
    expect(_contrast(DjlColor.secondary, _frostOverCove), closeTo(5.2, .05));
    // Translucent roles are what the spec names.
    expect(DjlColor.onInkQuiet.a, closeTo(.74, .005));
    expect(DjlColor.onInkRule.a, closeTo(.22, .005));
    expect(DjlColor.photoOutline.a, closeTo(.08, .005));
    expect(DjlColor.frost.a, greaterThanOrEqualTo(.9));
  });

  test('every theme style is Geist on the wght axis, tabular', () {
    final theme = TravelTheme.light();
    final styles = [
      theme.textTheme.displayLarge,
      theme.textTheme.displaySmall,
      theme.textTheme.headlineSmall,
      theme.textTheme.titleLarge,
      theme.textTheme.titleMedium,
      theme.textTheme.bodyLarge,
      theme.textTheme.bodyMedium,
      theme.textTheme.bodySmall,
      theme.textTheme.labelLarge,
    ];
    for (final style in styles) {
      expect(style?.fontFamily, 'Geist');
      expect(style?.fontFamilyFallback, ['GeistExt']);
      expect(style?.fontVariations?.single.axis, 'wght');
      expect(style?.fontFeatures, contains(const FontFeature.tabularFigures()));
    }
    expect(theme.textTheme.displaySmall?.fontSize, DjlType.compactSize(34));
    expect(theme.textTheme.bodyLarge?.fontSize, DjlType.compactSize(16));
    expect(theme.scaffoldBackgroundColor, TravelPalette.muted);
    expect(theme.cardTheme.color, TravelPalette.surface);
  });

  test('Bold Text adds 150 to every weight, capped at 900', () {
    final regular = DjlType.resolve();
    final bold = DjlType.resolve(boldText: true);
    double wght(TextStyle style) =>
        style.fontVariations!.firstWhere((v) => v.axis == 'wght').value;
    expect(wght(regular.body), 400);
    expect(wght(bold.body), 550);
    expect(bold.body.fontWeight, FontWeight.w600);
    expect(wght(regular.label), 600);
    expect(wght(bold.label), 750);
    // Display is designed at 800, drawn at the compact 720, plus 150.
    expect(wght(bold.display), DjlType.compactWeight(800) + 150);
    expect(bold.display.fontWeight, FontWeight.w900);
    expect(
      wght(DjlType.resolve(boldText: true).geist(20, 900)),
      900,
      reason: 'Bold Text stays capped at 900',
    );
    expect(DjlType.nearestWeight(780), FontWeight.w800);
    expect(DjlType.nearestWeight(40), FontWeight.w100);
    final theme = TravelTheme.light(boldText: true);
    expect(wght(theme.textTheme.bodyLarge!), 550);
    expect(theme.textTheme.bodyLarge!.fontVariations, const [
      FontVariation('wght', 550),
    ]);
  });

  test('Increase Contrast steps secondary text and hairlines up', () {
    final contrast = DjlType.resolve(highContrast: true);
    expect(contrast.caption.color, TravelPalette.ink);
    expect(DjlType.regular.caption.color, TravelPalette.secondaryText);
    final theme = TravelTheme.light(highContrast: true);
    expect(theme.dividerTheme.color, TravelPalette.controlBorder);
    expect(theme.textTheme.bodySmall?.color, TravelPalette.ink);
  });

  test('platform conventions: titles and presses', () {
    final ios = TravelTheme.light(platform: TargetPlatform.iOS);
    final android = TravelTheme.light(platform: TargetPlatform.android);
    expect(ios.appBarTheme.titleTextStyle?.fontSize, DjlType.compactSize(17));
    expect(
      android.appBarTheme.titleTextStyle?.fontSize,
      DjlType.compactSize(20),
    );
    expect(ios.splashFactory, NoSplash.splashFactory);
    expect(android.splashFactory, InkRipple.splashFactory);
    // 44 pt targets on iOS, 48 dp on Android.
    expect(
      ios.outlinedButtonTheme.style?.minimumSize?.resolve({}),
      const Size(44, 44),
    );
    expect(
      android.outlinedButtonTheme.style?.minimumSize?.resolve({}),
      const Size(48, 48),
    );
  });

  testWidgets('DjlReaderSettings rebuilds the theme for Bold Text', (
    tester,
  ) async {
    late ThemeData seen;
    Future<void> pump({required bool bold}) => tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(boldText: bold),
        child: Theme(
          data: TravelTheme.light(platform: TargetPlatform.iOS),
          child: DjlReaderSettings(
            child: Builder(
              builder: (context) {
                seen = Theme.of(context);
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    await pump(bold: false);
    expect(seen.textTheme.bodyLarge!.fontVariations, const [
      FontVariation('wght', 400),
    ]);
    await pump(bold: true);
    expect(seen.textTheme.bodyLarge!.fontVariations, const [
      FontVariation('wght', 550),
    ]);
    expect(seen.platform, TargetPlatform.iOS);
  });
}
