// RB-01 (decision 136 (6), MA-AND-2, FAB-R11-2): a results filter chip
// turned on while it holds keyboard focus (Enter, Space, or a keyboard
// Retry that gives focus back to it) keeps its Lemon fill with the 2 pt
// focus ring stroked inside its outline, around the fill; its label and
// check stay readable in every state. Denied on the R11 base: the chip
// paints a solid Ink pill (the focus highlight built for the off chip's
// Desk keeps its alpha when its colour turns clear).
//
// The ring sits inside the pill's edge (the reading that moves no layout
// and paints nothing beyond the chip's bounds): the fill shows whole
// inside it.
//
// Every case is on TargetPlatform.iOS and TargetPlatform.android at 100%,
// 150%, 175% and 200% (and AX5, 312%, on iOS), animations on and off; the
// keyboard Retry cases at 100% and 200%, and 100% with animations off.

import 'dart:ui' as ui;

import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import 'r6_text_scan_test.dart' show scanServices;

class _Device {
  const _Device(this.name, this.size, this.top, this.bottom, this.platform);

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;

  bool get ios => platform == TargetPlatform.iOS;
}

const _iPhone = _Device('iOS', Size(402, 874), 62, 34, TargetPlatform.iOS);
const _android = _Device(
  'Android',
  Size(411, 914),
  36,
  24,
  TargetPlatform.android,
);
const _devices = [_iPhone, _android];

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => 'animations ${reduced ? 'off' : 'on'}';

DateTime _now() => DateTime(2027, 1, 7, 9);

const _busy = TravelFailure('service_busy', status: 503);

void _view(
  WidgetTester tester,
  _Device device,
  double scale, {
  double? height,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(
    device.size.width,
    height ?? device.size.height,
  );
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// The app's screenshot, read pixel by pixel.
Future<Color Function(Offset at)> _shot(WidgetTester tester) async {
  final image = (await tester.runAsync(
    () => captureImage(find.byType(MaterialApp).evaluate().single),
  ))!;
  final bytes = (await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  ))!;
  final width = image.width;
  image.dispose();
  return (at) {
    final i = (at.dy.round() * width + at.dx.round()) * 4;
    return Color.fromARGB(
      bytes.getUint8(i + 3),
      bytes.getUint8(i),
      bytes.getUint8(i + 1),
      bytes.getUint8(i + 2),
    );
  };
}

/// The pill the chip draws (its [Material]), inside the tap target.
Finder _pill(Finder chip) =>
    find.descendant(of: chip, matching: find.byType(Material)).first;

/// The side the chip's shape draws.
BorderSide _drawnSide(WidgetTester tester, Finder chip) =>
    (tester.widget<Material>(_pill(chip)).shape! as OutlinedBorder).side;

/// Three points of the fill, inside the 2 pt ring and clear of the label
/// and the check: the start and end padding on the centre line, and the
/// top padding at the centre.
List<Offset> _fillPoints(WidgetTester tester, Finder chip) {
  final box = tester.getRect(_pill(chip));
  return [
    Offset(box.left + 5, box.center.dy),
    Offset(box.right - 5, box.center.dy),
    Offset(box.center.dx, box.top + 4),
  ];
}

Future<List<Color>> _fill(WidgetTester tester, Finder chip) async {
  final read = await _shot(tester);
  return [for (final point in _fillPoints(tester, chip)) read(point)];
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (la > lb ? la + .05 : lb + .05) / (la > lb ? lb + .05 : la + .05);
}

/// No fill darker than this in any frame: 0.7 of the darker of Lemon and
/// Desk.
final _floor =
    .7 *
    (DjlColor.lemon.computeLuminance() < DjlColor.desk.computeLuminance()
        ? DjlColor.lemon.computeLuminance()
        : DjlColor.desk.computeLuminance());

/// The label's drawn colour and, when on, the check's.
void _expectReadable(WidgetTester tester, Finder chip, Color fill) {
  final label = tester.widget<RichText>(
    find.descendant(of: chip, matching: find.byType(RichText)).first,
  );
  final ink = label.text.style!.color!;
  expect(_contrast(ink, fill), greaterThanOrEqualTo(4.5));
  if (tester.widget<FilterChip>(chip).selected) {
    final check = tester.widget<TravelIcon>(
      find.descendant(of: chip, matching: find.byType(TravelIcon)),
    );
    expect(_contrast(check.color!, fill), greaterThanOrEqualTo(4.5));
  }
}

/// Whether [element] sits inside the chip labelled [label].
bool _inChip(BuildContext? element, String label) {
  final chip = element?.findAncestorWidgetOfExactType<FilterChip>();
  if (chip == null) return false;
  var found = false;
  void visit(Element e) {
    final widget = e.widget;
    if (widget is Text && widget.data == label) found = true;
    e.visitChildren(visit);
  }

  (element! as Element).visitAncestorElements((ancestor) {
    if (ancestor.widget is FilterChip) {
      visit(ancestor);
      return false;
    }
    return true;
  });
  return found;
}

bool _inRetry(BuildContext? element) {
  final button = element?.findAncestorWidgetOfExactType<TextButton>();
  if (button == null) return false;
  final child = button.child;
  return child is Text && child.data == 'Retry';
}

/// Tabs forward until [here] holds for the focused element.
Future<void> _tabTo(
  WidgetTester tester,
  bool Function(BuildContext? focused) here,
) async {
  for (var i = 0; i < 80; i++) {
    if (here(FocusManager.instance.primaryFocus?.context)) return;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
  }
  fail('Tab never reached the target');
}

class _ChipHost extends StatefulWidget {
  const _ChipHost({required this.focusNode});

  final FocusNode focusNode;

  @override
  State<_ChipHost> createState() => _ChipHostState();
}

class _ChipHostState extends State<_ChipHost> {
  bool _selected = false;

  @override
  Widget build(BuildContext context) => DjlChip(
    label: 'Lowest total',
    selected: _selected,
    onSelected: (value) => setState(() => _selected = value),
    focusNode: widget.focusNode,
  );
}

/// The results pages whose server re-search chip a keyboard Retry gives
/// focus back to: the chip's label, the route with a search whose second
/// call fails with a 503, and the toggle's name.
final _pages =
    <
      String,
      (
        String,
        Future<(AppRoute<Object?>, ChangeNotifier, AppServices)> Function(),
      )
    >{
      'hotel results, Refundable only': (
        'Refundable only',
        () async {
          var calls = 0;
          final services = await scanServices();
          final hotels = FakeHotelsRepository((request) async {
            if (calls++ == 1) throw _busy;
            return services.hotels.search(request);
          });
          final search = HotelSearchController(repository: hotels, clock: _now)
            ..setDestination('Toronto')
            ..chooseRange(
              checkIn: DateTime(2027, 1, 9),
              checkOut: DateTime(2027, 1, 11),
            );
          await search.search();
          return (
            HotelResultsRoute(search),
            search as ChangeNotifier,
            services,
          );
        },
      ),
      'flight results, Refundable only': (
        'Refundable only',
        () async {
          var calls = 0;
          final services = await scanServices();
          final flights = FakeFlightsRepository((request) async {
            if (calls++ == 1) throw _busy;
            return services.flights.search(request);
          });
          final search = FlightSearchController(
            repository: flights,
            clock: _now,
          )..chooseDates(depart: DateTime(2027, 1, 10));
          await search.search();
          return (
            FlightResultsRoute(search),
            search as ChangeNotifier,
            services,
          );
        },
      ),
      'car results, Free cancellation only': (
        'Free cancellation only',
        () async {
          var calls = 0;
          final services = await scanServices();
          final cars = FakeCarsRepository(null, (request, cursor) async {
            if (calls++ == 1) throw _busy;
            return services.cars.search(request, cursor: cursor);
          });
          final search = CarSearchController(repository: cars, clock: _now)
            ..chooseDate(pickup: true, selection: DateTime(2027, 1, 9))
            ..chooseDate(pickup: false, selection: DateTime(2027, 1, 12));
          await search.search();
          return (CarResultsRoute(search), search as ChangeNotifier, services);
        },
      ),
    };

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('RB-01: a chip turned on by key while focused keeps its Lemon fill '
      'inside the ring', () {
    for (final device in _devices) {
      for (final scale in [1.0, 1.5, 1.75, 2.0, if (device.ios) 3.12]) {
        for (final reduced in [false, true]) {
          for (final key in [
            LogicalKeyboardKey.enter,
            LogicalKeyboardKey.space,
          ]) {
            testWidgets(
              '${device.name} at ${_pct(scale)}, ${_motion(reduced)}: '
              '${key.keyLabel.trim().isEmpty ? 'Space' : key.keyLabel}',
              (tester) async {
                await tester.runAsync(loadBrandFonts);
                _view(tester, device, scale);
                final node = FocusNode();
                addTearDown(node.dispose);
                await tester.pumpWidget(
                  MaterialApp(
                    theme: travelAppTheme(platform: device.platform),
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(
                        context,
                      ).copyWith(disableAnimations: reduced),
                      child: child!,
                    ),
                    home: Scaffold(
                      body: SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: _ChipHost(focusNode: node),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
                final chip = find.widgetWithText(FilterChip, 'Lowest total');
                // A key press turns focus highlights on; the off chip is
                // focused: Desk fill and the ring.
                await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
                node.requestFocus();
                await tester.pumpAndSettle();
                expect(
                  FocusManager.instance.highlightMode,
                  FocusHighlightMode.traditional,
                );
                final rect = tester.getRect(_pill(chip));

                Future<void> expectState({required bool on}) async {
                  expect(tester.widget<FilterChip>(chip).selected, on);
                  expect(node.hasPrimaryFocus, isTrue);
                  final fill = await _fill(tester, chip);
                  expect(
                    fill,
                    everyElement(on ? DjlColor.lemon : DjlColor.desk),
                  );
                  expect(_drawnSide(tester, chip).color, DjlColor.focus);
                  expect(_drawnSide(tester, chip).width, 2);
                  _expectReadable(tester, chip, fill.first);
                  // The chip never moves or changes size.
                  expect(tester.getRect(_pill(chip)), rect);
                }

                Future<void> press() async {
                  await tester.sendKeyEvent(key);
                  // Frame by frame through the state change: the fill is
                  // never dark.
                  for (var ms = 0; ms < 300; ms += 16) {
                    await tester.pump(const Duration(milliseconds: 16));
                    for (final color in await _fill(tester, chip)) {
                      expect(
                        color.computeLuminance(),
                        greaterThanOrEqualTo(_floor),
                        reason: 'fill $color at $ms ms',
                      );
                    }
                  }
                  await tester.pumpAndSettle();
                }

                await expectState(on: false);
                await press();
                await expectState(on: true);
                await press();
                await expectState(on: false);
                await press();
                await expectState(on: true);
              },
              variant: TargetPlatformVariant.only(device.platform),
            );
          }
        }
      }
    }
  });

  group('RB-01: a keyboard Retry gives focus back to the selected chip, '
      'Lemon inside the ring', () {
    for (final MapEntry(key: name, value: (label, make)) in _pages.entries) {
      for (final device in _devices) {
        for (final (scale, reduced) in [
          (1.0, false),
          (2.0, false),
          (1.0, true),
        ]) {
          testWidgets(
            '$name: ${device.name} at ${_pct(scale)}, ${_motion(reduced)}',
            (tester) async {
              await tester.runAsync(loadBrandFonts);
              // Tall enough that the chip row and the notice show together.
              _view(tester, device, scale, height: 2400);
              final (route, search, services) = await make();
              await tester.pumpWidget(
                AppScope(
                  services: services,
                  child: MaterialApp(
                    theme: travelAppTheme(platform: device.platform),
                    onGenerateRoute: AppRouter.onGenerateRoute,
                    onUnknownRoute: AppRouter.onUnknownRoute,
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        supportsAnnounce: true,
                        disableAnimations: reduced,
                      ),
                      child: child!,
                    ),
                    home: const Scaffold(
                      body: Center(child: Text('Under the page')),
                    ),
                  ),
                ),
              );
              AppNavigator.push(
                tester.element(find.text('Under the page')),
                route,
              );
              await tester.pumpAndSettle();
              final chip = find.widgetWithText(FilterChip, label);
              await _tabTo(tester, (focused) => _inChip(focused, label));
              expect(tester.widget<FilterChip>(chip).selected, isFalse);
              // Enter turns it on; the re-search fails with a 503.
              await tester.sendKeyEvent(LogicalKeyboardKey.enter);
              await tester.pumpAndSettle();
              expect(find.widgetWithText(TextButton, 'Retry'), findsOneWidget);
              await _tabTo(tester, _inRetry);
              await tester.sendKeyEvent(LogicalKeyboardKey.enter);
              await tester.pumpAndSettle();
              expect(
                _inChip(FocusManager.instance.primaryFocus?.context, label),
                isTrue,
              );
              expect(tester.widget<FilterChip>(chip).selected, isTrue);
              // FAB-R13-1 (release-blocking, decision 133): Tab to Retry
              // scrolled the chip row past this chip, and Retry gave focus
              // back without bringing it into view, so the focused control
              // sat off screen at larger text. It must be fully on screen
              // the moment focus returns, before anything else scrolls.
              final screen =
                  tester.view.physicalSize / tester.view.devicePixelRatio;
              final shown = tester.getRect(chip);
              expect(shown.left, greaterThanOrEqualTo(-0.5));
              expect(shown.right, lessThanOrEqualTo(screen.width + 0.5));
              expect(shown.top, greaterThanOrEqualTo(-0.5));
              expect(shown.bottom, lessThanOrEqualTo(screen.height + 0.5));
              await tester.ensureVisible(chip);
              await tester.pumpAndSettle();
              final fill = await _fill(tester, chip);
              expect(fill, everyElement(DjlColor.lemon));
              expect(_drawnSide(tester, chip).color, DjlColor.focus);
              expect(_drawnSide(tester, chip).width, 2);
              _expectReadable(tester, chip, fill.first);
              await tester.pumpWidget(const SizedBox.shrink());
              search.dispose();
            },
            variant: TargetPlatformVariant.only(device.platform),
          );
        }
      }
    }
  });

  group('RB-01 guards', () {
    for (final device in _devices) {
      testWidgets('${device.name}: Tab onto a selected chip: Lemon inside '
          'the ring', (tester) async {
        await tester.runAsync(loadBrandFonts);
        _view(tester, device, 1);
        final node = FocusNode();
        addTearDown(node.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: travelAppTheme(platform: device.platform),
            home: Scaffold(
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: DjlChip(
                      label: 'Lowest total',
                      selected: true,
                      onSelected: (_) {},
                      focusNode: node,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final chip = find.widgetWithText(FilterChip, 'Lowest total');
        await _tabTo(tester, (_) => node.hasPrimaryFocus);
        expect(_drawnSide(tester, chip).color, DjlColor.focus);
        expect(await _fill(tester, chip), everyElement(DjlColor.lemon));
      }, variant: TargetPlatformVariant.only(device.platform));

      testWidgets('${device.name}: a touch turns a chip on with no ring and '
          'the Lemon fill', (tester) async {
        await tester.runAsync(loadBrandFonts);
        _view(tester, device, 1);
        final node = FocusNode();
        addTearDown(node.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: travelAppTheme(platform: device.platform),
            home: Scaffold(
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: _ChipHost(focusNode: node),
                  ),
                ),
              ),
            ),
          ),
        );
        final chip = find.widgetWithText(FilterChip, 'Lowest total');
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(tester.widget<FilterChip>(chip).selected, isTrue);
        expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
        expect(_drawnSide(tester, chip).color, isNot(DjlColor.focus));
        expect(await _fill(tester, chip), everyElement(DjlColor.lemon));
      }, variant: TargetPlatformVariant.only(device.platform));
    }
  });
}
