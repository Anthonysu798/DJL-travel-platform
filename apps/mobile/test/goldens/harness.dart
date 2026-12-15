// The golden harness for "Ticket and Ledger" (docs/design/mobile.md 9):
// renders real widgets at real device sizes with Geist loaded through
// FontLoader, real blurred shadows, and the reader's text size, Bold Text,
// Increase Contrast and reduced motion settings. No simulator or emulator is
// involved; P1 to P6 add their screen goldens through the same helpers.
//
//   flutter test test/goldens --update-goldens   # write the PNGs
//   flutter test test/goldens                    # compare
import 'dart:io';

import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_art.dart'
    show homeAtlasImage;
import 'package:djl_travel/ui/theme.dart';
import 'package:djl_travel/ui/tokens.dart';
import 'package:djl_travel/ui/type.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'reference_mask.dart';

/// A device the goldens render on: its physical pixels, pixel ratio, safe
/// areas (logical) and platform.
class Device {
  const Device(
    this.name,
    this.physical,
    this.ratio,
    this.top,
    this.bottom,
    this.platform,
  );

  final String name;
  final Size physical;
  final double ratio;
  final double top;
  final double bottom;
  final TargetPlatform platform;

  Size get logical => physical / ratio;
  bool get ios => platform == TargetPlatform.iOS;
}

/// iPhone 17 Pro: 1206 x 2622 px at 3x (402 x 874 pt), Dynamic Island and
/// home indicator.
const iPhone17Pro = Device(
  'ios',
  Size(1206, 2622),
  3,
  62,
  34,
  TargetPlatform.iOS,
);

/// An Android phone: 1080 x 2400 px at 2.625 (411 x 914 dp), gesture
/// navigation.
const androidPhone = Device(
  'android',
  Size(1080, 2400),
  2.625,
  36,
  24,
  TargetPlatform.android,
);

const devices = [iPhone17Pro, androidPhone];

/// The reader's settings for one render.
class Reader {
  const Reader({
    this.textScale = 1,
    this.boldText = false,
    this.highContrast = false,
    this.reduceMotion = false,
  });

  final double textScale;
  final bool boldText;
  final bool highContrast;
  final bool reduceMotion;

  /// "100", "130", … or "bold" for the file name.
  String get tag => boldText
      ? 'bold'
      : highContrast
      ? 'contrast'
      : '${(textScale * 100).round()}';
}

/// The text sizes every component golden is rendered at.
const textScales = [1.0, 1.3, 1.5, 2.0];

bool _fontsLoaded = false;

/// Loads the bundled Geist files under their pubspec family names, and
/// Material's icon font (the Flutter SDK's material_fonts copy, which the
/// test asset bundle carries because the app uses Material design), so a
/// glyph a stock Material control draws from that font shows instead of a
/// box.
///
/// PM decision 86 asks for a fallback font with U+2192 ("YYZ → BZE"): the
/// bundled Geist latin subsets, the SDK's material_fonts and every other
/// font in the repository lack it, and nothing is downloaded, so goldens
/// still draw that arrow as a box until a font with it is approved for the
/// repository. Devices draw it through the platform font fallback.
Future<void> loadBrandFonts() async {
  if (_fontsLoaded) return;
  final geist = FontLoader(DjlType.family)
    ..addFont(_bytes('assets/fonts/Geist-Latin.ttf'));
  final ext = FontLoader(DjlType.fallback.single)
    ..addFont(_bytes('assets/fonts/Geist-LatinExt.ttf'));
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await geist.load();
  await ext.load();
  await icons.load();
  _fontsLoaded = true;
}

Future<ByteData> _bytes(String path) async {
  final data = File(path).readAsBytesSync();
  return ByteData.view(Uint8List.fromList(data).buffer);
}

/// Lets entrances, sweeps and slides finish: a fixed 2.4 s of frames rather
/// than `pumpAndSettle`, because a busy pill's progress ring never settles.
/// The frame is deterministic (fake time).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 24; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (i == 2) {
      // Asset decoding runs on the engine clock. Fake-time pumps alone
      // can capture the first frame before the avatar or cover arrives.
      // Include each visible resize variant. Never load a remote image.
      final assets = <ImageProvider>{
        if (find.byKey(const ValueKey('home-ticket')).evaluate().isNotEmpty)
          homeAtlasImage,
        for (final image in tester.widgetList<Image>(find.byType(Image)))
          if (_bundled(image.image)) image.image,
      };
      await precache(tester, assets.toList());
    }
  }
}

bool _bundled(ImageProvider image) =>
    image is AssetBundleImageProvider ||
    (image is ResizeImage && _bundled(image.imageProvider));

/// Applies [reader] and [device] to the test view; undone at tear-down.
void applyDevice(WidgetTester tester, Device device, Reader reader) {
  final dispatcher = tester.platformDispatcher;
  dispatcher.textScaleFactorTestValue = reader.textScale;
  dispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
    boldText: reader.boldText,
    highContrast: reader.highContrast,
    disableAnimations: reader.reduceMotion,
  );
  addTearDown(dispatcher.clearTextScaleFactorTestValue);
  addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
  tester.view.devicePixelRatio = device.ratio;
  final padding = FakeViewPadding(
    top: device.top * device.ratio,
    bottom: device.bottom * device.ratio,
  );
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
}

/// The app's own theme for [device] ([travelAppTheme]: the DJL theme with
/// the platform page transitions and the Hugeicons glyphs on Material's back
/// and close buttons, PM decision 89), with the reader's settings applied
/// the way the app applies them ([DjlReaderSettings]).
///
/// A [DeviceChrome] passed as [home] is lifted above the navigator (through
/// [MaterialApp.builder]), as the real status bar and home indicator sit
/// above every app window: pushed routes, sheets and their scrims then show
/// them too, and the root screen renders exactly as before.
Widget themed(Device device, Widget home, {Color? ground}) {
  final chrome = home is DeviceChrome ? home : null;
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: travelAppTheme(platform: device.platform),
    builder: (context, child) => DjlReaderSettings(
      child: chrome == null
          ? child!
          : DeviceChrome(
              device: chrome.device,
              light: chrome.light,
              child: child!,
            ),
    ),
    home: Material(
      color: ground ?? DjlColor.desk,
      child: chrome?.child ?? home,
    ),
  );
}

/// Precaches [images] so photographs are in the golden.
Future<void> precache(WidgetTester tester, List<ImageProvider> images) async {
  if (images.isEmpty) return;
  await tester.runAsync(() async {
    final context = tester.element(find.byType(Material).first);
    for (final image in images) {
      await precacheImage(image, context);
    }
  });
}

/// Renders [sheet] at [device]'s width and its own natural height, and
/// compares it with `components/<device>/<name>_<reader>.png`.
///
/// Component sheets are captured at half the device's pixel ratio (603 px
/// wide on the iPhone, 540 on Android) to keep 130-odd goldens small; screen
/// goldens ([shootScreen]) use the full ratio. Shadows are drawn blurred
/// (flutter_test draws them flat by default).
Future<void> shootSheet(
  WidgetTester tester, {
  required String name,
  required Device device,
  required Reader reader,
  required Widget sheet,
  List<ImageProvider> images = const [],
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  final ratio = device.ratio / 2;
  tester.view.devicePixelRatio = ratio;
  tester.view.padding = FakeViewPadding.zero;
  tester.view.viewPadding = FakeViewPadding.zero;
  final width = device.logical.width;
  final key = GlobalKey();
  Widget frame() => themed(
    device,
    Align(
      alignment: Alignment.topCenter,
      child: SizedBox(key: key, width: width, child: sheet),
    ),
  );
  // Measure on a tall canvas, then shrink the view to the sheet.
  tester.view.physicalSize = Size(width * ratio, 9000 * ratio);
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(frame());
    await precache(tester, images);
    await settle(tester);
    final height = tester.getSize(find.byKey(key)).height.ceilToDouble();
    tester.view.physicalSize = Size(width * ratio, height * ratio);
    await settle(tester);
    // No booking reference shows (PM decision 128 (2)).
    await maskBookingReferences(tester);
    // The root view is captured at the device's physical pixels.
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('components/${device.name}/${name}_${reader.tag}.png'),
    );
  } finally {
    debugDisableShadows = true;
  }
}

/// A labelled specimen inside a component sheet: the component's name and
/// state in a caption, then the component.
class Specimen extends StatelessWidget {
  const Specimen(this.label, this.child, {this.onInk = false, super.key});

  final String label;
  final Widget child;

  /// Shows the component on an Ink panel (the price stub, Lemon pills).
  final bool onInk;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Text(
              label,
              style: t.geist(11.5, 560, color: DjlColor.secondary),
            ),
          ),
          const SizedBox(height: 6),
          if (onInk)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DjlColor.ink,
                borderRadius: BorderRadius.circular(DjlRadius.card),
              ),
              child: child,
            )
          else
            child,
        ],
      ),
    );
  }
}

/// A component sheet: a titled column of [Specimen]s on the desk.
class Sheet extends StatelessWidget {
  const Sheet(this.title, this.children, {super.key});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      DjlSpace.gutter,
      DjlSpace.md,
      DjlSpace.gutter,
      DjlSpace.md,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: DjlType.of(context).title2),
        const SizedBox(height: DjlSpace.md),
        ...children,
      ],
    ),
  );
}

/// Draws the platform status bar (time, signal, wifi, battery) and the iOS
/// Dynamic Island and home indicator over a full-screen golden, so a PNG
/// reads as the phone it is designed for.
///
/// As the device does, it reads the status bar style the screen annotates
/// under the status bar ([SystemUiOverlayStyle] through [AnnotatedRegion]):
/// white glyphs over the detail's photograph and over the dark backdrop an
/// iOS sheet leaves above the page it steps back, dark ones elsewhere.
/// [light] forces white glyphs. Behind the app sits the window's Ink, which
/// shows only where a route is not opaque (around a stepped-back page).
class DeviceChrome extends StatefulWidget {
  const DeviceChrome({
    required this.device,
    required this.child,
    this.light = false,
    super.key,
  });

  final Device device;
  final Widget child;
  final bool light;

  @override
  State<DeviceChrome> createState() => _DeviceChromeState();
}

class _DeviceChromeState extends State<DeviceChrome> {
  /// Whether the screen asks for light status glyphs.
  bool _annotatedLight = false;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  /// After every frame, reads the style annotated under the status bar, as
  /// the platform does after each frame.
  void _watch() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final light = _readAnnotation();
      if (light != _annotatedLight) setState(() => _annotatedLight = light);
      _watch();
    });
  }

  bool _readAnnotation() {
    final view = View.of(context);
    for (final render in RendererBinding.instance.renderViews) {
      if (!identical(render.flutterView, view)) continue;
      final layer = render.debugLayer;
      if (layer == null) return false;
      final at = Offset(view.physicalSize.width / 2, view.padding.top / 2);
      final style = layer.find<SystemUiOverlayStyle>(at);
      return style?.statusBarIconBrightness == Brightness.light;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    final child = widget.child;
    final light = widget.light || _annotatedLight;
    final color = light ? DjlColor.onInk : DjlColor.ink;
    // The home indicator follows the surface at the bottom, which the top's
    // annotation does not describe: white only when asked for.
    final indicator = widget.light ? DjlColor.onInk : DjlColor.ink;
    final t = DjlType.of(context);
    // The chrome is not part of the app: it reads nothing to a screen
    // reader, and it sets its text on the theme's body style whether it sits
    // in a Material page or above the navigator.
    final chrome = <Widget>[
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: device.ios ? 54 : device.top,
        child: IgnorePointer(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              device.ios ? 44 : 22,
              device.ios ? 20 : 8,
              device.ios ? 32 : 18,
              0,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '9:41',
                  textScaler: TextScaler.noScaling,
                  style: t.geist(
                    device.ios ? 17 : 14,
                    device.ios ? 640 : 520,
                    color: color,
                  ),
                ),
                const Spacer(),
                CustomPaint(
                  size: const Size(78, 14),
                  painter: _StatusGlyphs(color),
                ),
              ],
            ),
          ),
        ),
      ),
      if (device.ios)
        Positioned(
          top: 11,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(
              child: Container(
                width: 124,
                height: 36,
                decoration: BoxDecoration(
                  color: DjlColor.ink,
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
        ),
      Positioned(
        left: 0,
        right: 0,
        bottom: device.ios ? 8 : 9,
        child: IgnorePointer(
          child: Center(
            child: Container(
              width: device.ios ? 140 : 108,
              height: device.ios ? 5 : 4,
              decoration: BoxDecoration(
                color: indicator.withValues(alpha: device.ios ? 1 : .7),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ),
    ];
    return Stack(
      children: [
        // The window behind the app (black on the device).
        const Positioned.fill(child: ColoredBox(color: DjlColor.ink)),
        Positioned.fill(child: child),
        Positioned.fill(
          child: ExcludeSemantics(
            child: DefaultTextStyle(
              style: Theme.of(context).textTheme.bodyMedium!,
              child: Stack(children: chrome),
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusGlyphs extends CustomPainter {
  _StatusGlyphs(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final fill = Paint()..color = color;
    for (var i = 0; i < 4; i++) {
      final h = 4.0 + i * 2.6;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * 4.6, s.height - h - 1, 3, h),
          const Radius.circular(1),
        ),
        fill,
      );
    }
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round;
    final center = Offset(31, s.height - 1.5);
    for (var i = 1; i <= 3; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: i * 3.6),
        -2.36,
        1.57,
        false,
        arc,
      );
    }
    const x = 46.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(x, 1.5, 25, 12),
        const Radius.circular(3.5),
      ),
      Paint()
        ..color = color.withValues(alpha: .45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(x + 2, 3.5, 19, 8),
        const Radius.circular(2),
      ),
      fill,
    );
  }

  @override
  bool shouldRepaint(_StatusGlyphs old) => old.color != color;
}

/// Renders a full screen on [device] (status bar, safe areas, home
/// indicator), lets [prepare] move it to the state under test, and compares
/// it with `<path>.png`; for the screen packages. Without [compare] it
/// stops right before the comparison, leaving the screen exactly as the
/// golden would capture it, for a test to read.
Future<void> shootScreen(
  WidgetTester tester, {
  required String path,
  required Device device,
  required Widget screen,
  Reader reader = const Reader(),
  bool lightStatus = false,
  double? heightPt,
  List<ImageProvider> images = const [],
  Future<void> Function(WidgetTester tester)? prepare,
  bool compare = true,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  final height = heightPt ?? device.logical.height;
  tester.view.physicalSize = Size(device.physical.width, height * device.ratio);
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(
      themed(
        device,
        DeviceChrome(device: device, light: lightStatus, child: screen),
      ),
    );
    await precache(tester, images);
    await settle(tester);
    if (prepare != null) {
      await prepare(tester);
      await settle(tester);
    }
    // No booking reference shows (PM decision 128 (2)).
    await maskBookingReferences(tester);
    if (!compare) return;
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
  } finally {
    debugDisableShadows = true;
  }
}
