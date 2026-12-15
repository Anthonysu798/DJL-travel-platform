// Round R10, lane S: PM decision 134 (1).
//
// FAB-2 and FAM-4: when a Retry-After countdown ends, its line keeps its room,
// empty and not announced, until the notice (or held action) it sits under
// leaves; no new sentence takes its place. The results notices, the Explore
// tickets' held Search, the filter re-search notice, checkout's price stub,
// the receipt's docked notice and the cancellation sheet keep their size, and
// nothing on the page moves as Retry comes back.
//
// FAM-3 and MA-1: an expiring cancellation quote keeps the sheet's height.
// The action area reserves the taller of (Confirm cancellation and Keep
// booking) and (the expired sentence with Review cancellation), the tier
// block keeps its room with muted text, and the title, the trip, Fee and
// Refund keep their y at every text size.
//
// FAB-3: after a touch Retry the focus returns to the page (the chip does not
// keep keyboard focus), and a selected chip in focus-highlight mode draws its
// ring around its Lemon fill, never instead of it.
//
// Every test is on TargetPlatform.iOS and TargetPlatform.android at 100%,
// 150% and 200% (and AX5, 312%, on iOS), with animations on and off where
// anything moves. Denied on the base build: the countdown line collapses at
// its end, the expiring sheet grows on expiry at 200%, Retry leaves the chip
// focused, and a focused selected chip is filled with the Desk focus colour.

import 'dart:ui' as ui;

import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/retry_gate.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/features/trips/presentation/widgets/cancellation_sheet.dart';
import 'package:djl_travel/shared/widgets/retry_wait.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import 'checkout/checkout_fixtures.dart';
import 'r6_text_scan_test.dart' show scanServices;
import 'trips/trip_fixtures.dart';

/// A golden device's screen: logical size, safe areas and platform.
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

/// 100%, 150% and 200% on both platforms, and AX5 (312%) on the iPhone.
List<double> _scales(_Device device) => [1, 1.5, 2, if (device.ios) 3.12];

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => 'animations ${reduced ? 'off' : 'on'}';

DateTime _now() => DateTime(2027, 1, 7, 9);

/// A 429 with Retry-After of [seconds].
TravelFailure _limited(int seconds) => TravelFailure.fromResponse(429, {
  'error': {'code': 'RATE_LIMITED', 'message': 'x'},
}, retryAfter: '$seconds');

/// A failure Retry can repeat at once: no Retry-After.
const _busy = TravelFailure('service_busy', status: 503);

/// The app as these tests drive it: the production router, the app's own
/// theme and the reader's motion setting.
class _App extends StatelessWidget {
  const _App({
    required this.services,
    required this.home,
    required this.platform,
    required this.reduced,
    super.key,
  });

  final AppServices services;
  final Widget home;
  final TargetPlatform platform;
  final bool reduced;

  @override
  Widget build(BuildContext context) => AppScope(
    services: services,
    child: MaterialApp(
      theme: travelAppTheme(platform: platform),
      onGenerateRoute: AppRouter.onGenerateRoute,
      onUnknownRoute: AppRouter.onUnknownRoute,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(supportsAnnounce: true, disableAnimations: reduced),
        child: child!,
      ),
      home: home,
    ),
  );
}

/// Sets the view to [device] at [scale] text (and [height] when given),
/// undone at tear-down.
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

Future<void> _pumpApp(
  WidgetTester tester,
  _Device device,
  AppServices services,
  Widget home, {
  required bool reduced,
}) async {
  await tester.pumpWidget(
    _App(
      key: UniqueKey(),
      services: services,
      platform: device.platform,
      reduced: reduced,
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _push(
  WidgetTester tester,
  _Device device,
  AppServices services,
  AppRoute<Object?> route, {
  required bool reduced,
}) async {
  await _pumpApp(
    tester,
    device,
    services,
    const Scaffold(body: Center(child: Text('Under the page'))),
    reduced: reduced,
  );
  AppNavigator.push(tester.element(find.text('Under the page')), route);
  await tester.pumpAndSettle();
}

Finder _downScroll() => find
    .byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    )
    .hitTestable()
    .first;

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: _downScroll());
  }
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first, warnIfMissed: false);
  await tester.pumpAndSettle();
}

HotelSearchController _hotelSearch(AppServices services) =>
    HotelSearchController(repository: services.hotels, clock: _now)
      ..setDestination('Toronto')
      ..chooseRange(
        checkIn: DateTime(2027, 1, 9),
        checkOut: DateTime(2027, 1, 11),
      );

FlightSearchController _flightSearch(AppServices services) =>
    FlightSearchController(repository: services.flights, clock: _now)
      ..chooseDates(depart: DateTime(2027, 1, 10));

CarSearchController _carSearch(AppServices services) =>
    CarSearchController(repository: services.cars, clock: _now)
      ..chooseDate(pickup: true, selection: DateTime(2027, 1, 9))
      ..chooseDate(pickup: false, selection: DateTime(2027, 1, 12));

/// Opens a surface with a Retry-After wait of [seconds] running; returns what
/// to dispose once the screen is gone.
typedef _Open =
    Future<List<ChangeNotifier>> Function(
      WidgetTester tester,
      _Device device,
      int seconds,
      bool reduced,
    );

Widget _page(Widget child) => Scaffold(body: SafeArea(child: child));

final _surfaces = <String, _Open>{
  'Explore, the hotel ticket\'s held Search':
      (tester, device, seconds, reduced) async {
        final services = testServices(
          await testSession(),
          hotels: FakeHotelsRepository((_) async => throw _limited(seconds)),
        );
        final search = _hotelSearch(services);
        await search.search();
        await _pumpApp(
          tester,
          device,
          services,
          _page(
            HotelsPage(
              repository: services.hotels,
              clock: _now,
              controller: search,
            ),
          ),
          reduced: reduced,
        );
        return [search];
      },
  'Explore, the flight ticket\'s held Search':
      (tester, device, seconds, reduced) async {
        final services = testServices(
          await testSession(),
          flights: FakeFlightsRepository((_) async => throw _limited(seconds)),
        );
        final search = _flightSearch(services);
        await search.search();
        await _pumpApp(
          tester,
          device,
          services,
          _page(
            FlightsPage(
              repository: services.flights,
              clock: _now,
              controller: search,
            ),
          ),
          reduced: reduced,
        );
        return [search];
      },
  'Explore, the car ticket\'s held Search':
      (tester, device, seconds, reduced) async {
        final services = testServices(
          await testSession(),
          cars: FakeCarsRepository((_) async => throw _limited(seconds)),
        );
        final search = _carSearch(services);
        await search.search();
        await _pumpApp(
          tester,
          device,
          services,
          _page(
            CarsPage(
              repository: services.cars,
              clock: _now,
              controller: search,
            ),
          ),
          reduced: reduced,
        );
        return [search];
      },
  'hotel results, the failure notice':
      (tester, device, seconds, reduced) async {
        final services = testServices(
          await testSession(),
          hotels: FakeHotelsRepository((_) async => throw _limited(seconds)),
        );
        final search = _hotelSearch(services);
        await search.search();
        await _push(
          tester,
          device,
          services,
          HotelResultsRoute(search),
          reduced: reduced,
        );
        return [search];
      },
  'flight results, the failure notice':
      (tester, device, seconds, reduced) async {
        final services = testServices(
          await testSession(),
          flights: FakeFlightsRepository((_) async => throw _limited(seconds)),
        );
        final search = _flightSearch(services);
        await search.search();
        await _push(
          tester,
          device,
          services,
          FlightResultsRoute(search),
          reduced: reduced,
        );
        return [search];
      },
  'car results, the failure notice': (tester, device, seconds, reduced) async {
    final services = testServices(
      await testSession(),
      cars: FakeCarsRepository((_) async => throw _limited(seconds)),
    );
    final search = _carSearch(services);
    await search.search();
    await _push(
      tester,
      device,
      services,
      CarResultsRoute(search),
      reduced: reduced,
    );
    return [search];
  },
  'hotel results, the filter re-search notice over the list':
      (tester, device, seconds, reduced) async {
        var calls = 0;
        final services = await scanServices();
        final hotels = FakeHotelsRepository((request) async {
          if (calls++ == 0) return services.hotels.search(request);
          throw _limited(seconds);
        });
        final search = HotelSearchController(repository: hotels, clock: _now)
          ..setDestination('Toronto')
          ..chooseRange(
            checkIn: DateTime(2027, 1, 9),
            checkOut: DateTime(2027, 1, 11),
          );
        await search.search();
        await _push(
          tester,
          device,
          services,
          HotelResultsRoute(search),
          reduced: reduced,
        );
        search.toggleRefundable(true);
        await tester.pumpAndSettle();
        expect(search.filterFailure, isNotNull);
        return [search];
      },
  'checkout, the price stub under the held Pay':
      (tester, device, seconds, reduced) async {
        final transport = FakeTransport()
          ..on('POST', '/v1/bookings', (_) => throw _limited(seconds));
        final services = await scanServices(
          transport: transport,
          today: compNow,
        );
        await _push(
          tester,
          device,
          services,
          CheckoutRoute(compStay()),
          reduced: reduced,
        );
        await _tapVisible(
          tester,
          find.byKey(const ValueKey('checkout-consent')),
        );
        await _tapVisible(tester, find.textContaining(RegExp(r'^Pay USD')));
        return [];
      },
  'the receipt, the docked refresh notice':
      (tester, device, seconds, reduced) async {
        final services = testServices(
          await testSession(signedInAs: 'traveler_A'),
          trips: FakeTripsRepository(
            onGet: (_) async => throw _limited(seconds),
          ),
        );
        await _push(
          tester,
          device,
          services,
          ReceiptRoute(stayTrip()),
          reduced: reduced,
        );
        return [];
      },
  'the cancellation quote sheet, Confirm held':
      (tester, device, seconds, reduced) async {
        final services = testServices(
          await testSession(signedInAs: 'traveler_A'),
          trips: FakeTripsRepository(
            onGet: (_) async => stayTrip(),
            onCancellationQuote: (_) async => stayQuote(),
            onCancel: (_, _) async => throw TravelFailure(
              'service_busy',
              status: 503,
              uncertain: true,
              retryAfter: Duration(seconds: seconds),
            ),
          ),
        );
        await _push(
          tester,
          device,
          services,
          ReceiptRoute(stayTrip()),
          reduced: reduced,
        );
        await _tapVisible(tester, find.text('Review cancellation'));
        await _tapVisible(tester, find.text('Confirm cancellation'));
        return [];
      },
};

/// Where everything on screen sits: every notice, stub, ticket and sheet
/// (its rect), and every line of text outside the countdown line (its words
/// and top left), top to bottom. Equal before and after the countdown ends
/// means nothing on the page moved and no holder changed size.
List<String> _layout(WidgetTester tester) {
  final placed = <String>[];
  String rect(RenderBox box) {
    final at = box.localToGlobal(Offset.zero);
    return '(${at.dx.toStringAsFixed(2)}, ${at.dy.toStringAsFixed(2)}) '
        '${box.size.width.toStringAsFixed(2)} x '
        '${box.size.height.toStringAsFixed(2)}';
  }

  for (final type in const [
    InlineNotice,
    DockedNotice,
    PriceStub,
    SearchTicket,
    CancellationSheet,
  ]) {
    for (final element in find.byType(type).evaluate()) {
      final box = element.renderObject;
      if (box is RenderBox && box.attached && box.hasSize) {
        placed.add('$type ${rect(box)}');
      }
    }
  }
  for (final element in find.byType(RichText).evaluate()) {
    if (element.findAncestorWidgetOfExactType<WaitLine>() != null) continue;
    final box = element.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) continue;
    final at = box.localToGlobal(Offset.zero);
    placed.add(
      '"${(element.widget as RichText).text.toPlainText()}" at '
      '(${at.dx.toStringAsFixed(2)}, ${at.dy.toStringAsFixed(2)})',
    );
  }
  return placed;
}

/// Scrolls the countdown into view where the page builds it lazily.
Future<void> _reveal(WidgetTester tester) async {
  final line = find.byType(WaitLine);
  if (line.evaluate().isEmpty) {
    await tester.scrollUntilVisible(line, 100, scrollable: _downScroll());
  }
  await tester.pump();
}

Future<void> _close(WidgetTester tester, List<ChangeNotifier> owned) async {
  await tester.pumpWidget(const SizedBox.shrink());
  for (final notifier in owned) {
    notifier.dispose();
  }
  await tester.pump(const Duration(minutes: 3));
}

/// Whether [element] sits inside a chip.
bool _inChip(BuildContext? element) =>
    element != null &&
    element.findAncestorWidgetOfExactType<FilterChip>() != null;

/// The colour drawn at [at] in the app's screenshot.
Future<Color> _pixel(WidgetTester tester, Offset at) async {
  final image = (await tester.runAsync(
    () => captureImage(find.byType(MaterialApp).evaluate().single),
  ))!;
  final bytes = (await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  ))!;
  final i = (at.dy.round() * image.width + at.dx.round()) * 4;
  final color = Color.fromARGB(
    bytes.getUint8(i + 3),
    bytes.getUint8(i),
    bytes.getUint8(i + 1),
    bytes.getUint8(i + 2),
  );
  image.dispose();
  return color;
}

/// The side the chip's shape draws.
BorderSide _drawnSide(WidgetTester tester, Finder chip) {
  final material = tester.widget<Material>(
    find.descendant(of: chip, matching: find.byType(Material)).first,
  );
  return (material.shape! as OutlinedBorder).side;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  // -------------------------------------------------------------------------
  // FAB-2 and FAM-4: the countdown's room outlives the countdown.
  // -------------------------------------------------------------------------
  group('134 (1) FAB-2/FAM-4: an ended countdown keeps its room, empty and '
      'silent, and nothing moves', () {
    for (final MapEntry(key: name, value: open) in _surfaces.entries) {
      for (final device in _devices) {
        for (final scale in _scales(device)) {
          testWidgets('$name: ${device.name} at ${_pct(scale)}, animations on '
              'and off', (tester) async {
            await tester.runAsync(loadBrandFonts);
            _view(tester, device, scale);
            final semantics = tester.ensureSemantics();
            for (final reduced in const [false, true]) {
              final case_ = _motion(reduced);
              final owned = await open(tester, device, 12, reduced);
              await _reveal(tester);
              final counting = find.byWidgetPredicate(
                (widget) => widget is WaitLine && !widget.ended,
              );
              expect(counting, findsWidgets, reason: case_);
              final before = _layout(tester);
              final line = tester.getSize(find.byType(WaitLine).first);
              for (var second = 0; second < 13; second++) {
                await tester.pump(const Duration(seconds: 1));
              }
              await tester.pump(const Duration(milliseconds: 600));
              // Denied: the notice, stub, ticket or sheet shrinks and what
              // is under it moves up.
              expect(_layout(tester), before, reason: case_);
              // The wait is over: no countdown, no new sentence, nothing
              // announced or read, and the line's room is still there.
              expect(counting, findsNothing, reason: case_);
              expect(
                find.textContaining(
                  RegExp(r'Try again|\d+.(seconds?|minutes?)\b'),
                ),
                findsNothing,
                reason: case_,
              );
              expect(
                find.bySemanticsLabel(retryPausedLabel),
                findsNothing,
                reason: case_,
              );
              expect(
                find.byWidgetPredicate((w) => w is WaitLine && w.ended),
                findsWidgets,
                reason: case_,
              );
              expect(
                tester.getSize(find.byType(WaitLine).first),
                line,
                reason: case_,
              );
              expect(tester.takeException(), isNull, reason: case_);
              await _close(tester, owned);
            }
            semantics.dispose();
          }, variant: TargetPlatformVariant.only(device.platform));
        }
      }
    }
  });

  group('134 (1) FAB-2/FAM-4: the room goes with its notice', () {
    for (final device in _devices) {
      testWidgets('${device.name}: a notice that leaves takes the room; a '
          'line built after the wait shows nothing', (tester) async {
        await tester.runAsync(loadBrandFonts);
        _view(tester, device, 2);
        final gate = RetryGate()..hold(const Duration(seconds: 3));
        var shown = true;
        late StateSetter set;
        await tester.pumpWidget(
          MaterialApp(
            theme: travelAppTheme(platform: device.platform),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  set = setState;
                  return Column(
                    children: [
                      if (shown)
                        InlineNotice(
                          'Too many attempts.',
                          retryHeld: true,
                          footer: RetryWait(gate),
                        ),
                      const Text('Under the notice'),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        final under = tester.getTopLeft(find.text('Under the notice'));
        await tester.pump(const Duration(seconds: 4));
        expect(gate.waiting, isFalse);
        expect(gate.ended, isTrue);
        expect(find.byKey(const ValueKey('retry-wait-ended')), findsOneWidget);
        expect(tester.getTopLeft(find.text('Under the notice')), under);
        // The notice leaves: so does the room.
        set(() => shown = false);
        await tester.pump();
        expect(find.byType(WaitLine), findsNothing);
        // A notice built after the wait ended has no countdown and no room.
        set(() => shown = true);
        await tester.pump();
        expect(find.byType(WaitLine), findsNothing);
        expect(
          find.descendant(
            of: find.byType(RetryWait),
            matching: find.byType(SizedBox),
          ),
          findsOneWidget,
        );
        expect(tester.getSize(find.byType(RetryWait)).height, 0);
        gate.dispose();
      }, variant: TargetPlatformVariant.only(device.platform));
    }

    testWidgets('the gate: ended after the countdown, released by the next '
        'failure or release()', (tester) async {
      final gate = RetryGate()..hold(const Duration(seconds: 2));
      expect(gate.ended, isFalse);
      expect(gate.endedFrom, isNull);
      await tester.pump(const Duration(seconds: 3));
      expect(gate.waiting, isFalse);
      expect(gate.ended, isTrue);
      expect(gate.endedFrom, retryWaitText(2));
      var notified = 0;
      void count() => notified++;
      gate.addListener(count);
      // A new failure without Retry-After is a new notice.
      expect(gate.holdFor(_busy), isFalse);
      expect(gate.ended, isFalse);
      expect(notified, 1);
      // Nothing to release: no notification.
      gate.release();
      expect(notified, 1);
      gate
        ..removeListener(count)
        ..hold(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      expect(gate.ended, isTrue);
      gate.release();
      expect(gate.ended, isFalse);
      expect(gate.endedFrom, isNull);
      // A new wait clears the ended state at once.
      gate.hold(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      expect(gate.ended, isTrue);
      gate.hold(const Duration(seconds: 5));
      expect(gate.ended, isFalse);
      gate.dispose();
    });
  });

  // -------------------------------------------------------------------------
  // FAM-3 and MA-1: an expiring quote keeps the sheet's height.
  // -------------------------------------------------------------------------
  group('134 (1) FAM-3/MA-1: the cancellation sheet keeps its height and its '
      'rows when the quote expires', () {
    for (final device in _devices) {
      for (final scale in _scales(device)) {
        testWidgets('${device.name} at ${_pct(scale)}: expiring against '
            'expired, screen heights from 700 to 1500, animations on and '
            'off', (tester) async {
          await tester.runAsync(loadBrandFonts);
          for (final reduced in const [false, true]) {
            for (final height in [
              700.0,
              device.size.height,
              1000.0,
              1100.0,
              1200.0,
              1300.0,
              1500.0,
            ]) {
              final case_ = '${height.round()} pt, ${_motion(reduced)}';
              _view(tester, device, scale, height: height);
              final services = testServices(
                await testSession(signedInAs: 'traveler_A'),
                trips: FakeTripsRepository(
                  onGet: (_) async => stayTrip(),
                  onCancellationQuote: (_) async =>
                      stayQuote(expiresAt: '2027-01-07T14:10:00.000Z'),
                ),
              );
              await _push(
                tester,
                device,
                services,
                ReceiptRoute(stayTrip()),
                reduced: reduced,
              );
              await _tapVisible(tester, find.text('Review cancellation'));
              final sheet = find.byType(CancellationSheet);
              Finder inSheet(Finder finder) =>
                  find.descendant(of: sheet, matching: finder);
              expect(
                inSheet(find.text('Confirm cancellation')),
                findsOneWidget,
                reason: case_,
              );
              final rows = <String, Finder>{
                'title': inSheet(find.text('Cancellation quote')),
                'trip': inSheet(find.text(stayTrip().title)),
                'Fee': inSheet(find.text('Fee')),
                'Refund': inSheet(find.text('Refund to original payment')),
              };
              final ys = {
                for (final MapEntry(:key, :value) in rows.entries)
                  key: tester.getTopLeft(value).dy,
              };
              final sheetRect = tester.getRect(sheet);
              final tier = tester.getRect(inSheet(find.byType(TierBlock)));
              await tester.pump(const Duration(minutes: 15));
              await tester.pumpAndSettle();
              expect(
                inSheet(find.textContaining('This cancellation quote expired')),
                findsOneWidget,
                reason: case_,
              );
              expect(
                inSheet(find.text('Confirm cancellation')),
                findsNothing,
                reason: case_,
              );
              // The tier block keeps its room, muted.
              final muted = inSheet(find.byKey(cancellationMutedTierKey));
              expect(muted, findsOneWidget, reason: case_);
              expect(tester.getRect(muted).top, tier.top, reason: case_);
              // Denied: the sheet grows and the rows rise.
              expect(tester.getRect(sheet), sheetRect, reason: case_);
              for (final MapEntry(:key, :value) in rows.entries) {
                expect(
                  tester.getTopLeft(value).dy,
                  ys[key],
                  reason: '$key, $case_',
                );
              }
              expect(tester.takeException(), isNull, reason: case_);
              await tester.pumpWidget(const SizedBox.shrink());
              await tester.pump(const Duration(minutes: 1));
            }
          }
        }, variant: TargetPlatformVariant.only(device.platform));
      }
    }
  });

  // -------------------------------------------------------------------------
  // FAB-3: a touch Retry gives focus back to the page; a focused selected
  // chip keeps its Lemon fill.
  // -------------------------------------------------------------------------
  group('134 (1) FAB-3: after a touch Retry the chip does not keep focus', () {
    final pages =
        <
          String,
          (
            String,
            Future<(AppRoute<Object?>, ChangeNotifier, AppServices)> Function(),
            void Function(ChangeNotifier),
          )
        >{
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
              return (
                CarResultsRoute(search),
                search as ChangeNotifier,
                services,
              );
            },
            (search) => (search as CarSearchController).toggleFreeOnly(true),
          ),
          'hotel results, Refundable only': (
            'Refundable only',
            () async {
              var calls = 0;
              final services = await scanServices();
              final hotels = FakeHotelsRepository((request) async {
                if (calls++ == 1) throw _busy;
                return services.hotels.search(request);
              });
              final search =
                  HotelSearchController(repository: hotels, clock: _now)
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
            (search) =>
                (search as HotelSearchController).toggleRefundable(true),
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
            (search) =>
                (search as FlightSearchController).toggleRefundable(true),
          ),
        };
    for (final MapEntry(key: name, value: (label, make, filter))
        in pages.entries) {
      for (final device in _devices) {
        for (final scale in [1.0, 1.5, 2.0]) {
          testWidgets('$name: ${device.name} at ${_pct(scale)}: a touch Retry '
              'leaves no focus on the chip; a hardware key after it lights '
              'no ring and the chip stays Lemon', (tester) async {
            await tester.runAsync(loadBrandFonts);
            // Tall enough that the chip row and the notice show together.
            _view(tester, device, scale, height: 2400);
            final (route, search, services) = await make();
            await _push(tester, device, services, route, reduced: false);
            filter(search);
            await tester.pumpAndSettle();
            final retry = find.widgetWithText(TextButton, 'Retry');
            // The notice and the chip row show together; a touch on Retry.
            expect(retry.hitTestable(), findsOneWidget);
            await tester.tap(retry);
            await tester.pumpAndSettle();
            expect(
              FocusManager.instance.highlightMode,
              FocusHighlightMode.touch,
            );
            final chip = find.widgetWithText(FilterChip, label);
            expect(tester.widget<FilterChip>(chip).selected, isTrue);
            // Denied: the retry left keyboard focus on the chip.
            expect(
              _inChip(FocusManager.instance.primaryFocus?.context),
              isFalse,
            );
            // The hardware key (Android's Back, a keyboard) turns on focus
            // highlights: no ring, the Lemon fill.
            await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
            await tester.pumpAndSettle();
            expect(
              FocusManager.instance.highlightMode,
              FocusHighlightMode.traditional,
            );
            expect(_drawnSide(tester, chip).color, isNot(DjlColor.focus));
            await tester.ensureVisible(chip);
            await tester.pumpAndSettle();
            final box = tester.getRect(chip);
            // Inside the chip, clear of its edge, its check and its label.
            final fill = await _pixel(
              tester,
              Offset(box.left + 14, box.top + box.height / 2 - 10),
            );
            expect(fill, DjlColor.lemon);
            await tester.pumpWidget(const SizedBox.shrink());
            search.dispose();
          }, variant: TargetPlatformVariant.only(device.platform));
        }
      }
    }

    for (final device in _devices) {
      testWidgets('${device.name}: a keyboard Retry still gives the chip its '
          'focus (decision 46)', (tester) async {
        await tester.runAsync(loadBrandFonts);
        _view(tester, device, 1);
        final (route, search, services) = await pages.values.first.$2();
        await _push(tester, device, services, route, reduced: false);
        pages.values.first.$3(search);
        await tester.pumpAndSettle();
        final retry = find.widgetWithText(TextButton, 'Retry');
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTraditional;
        addTearDown(
          () => FocusManager.instance.highlightStrategy =
              FocusHighlightStrategy.automatic,
        );
        tester.widget<TextButton>(retry).onPressed!();
        await tester.pumpAndSettle();
        expect(_inChip(FocusManager.instance.primaryFocus?.context), isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
        search.dispose();
      }, variant: TargetPlatformVariant.only(device.platform));

      testWidgets('${device.name}: a touch Retry leaves a text field\'s focus '
          'alone', (tester) async {
        final field = FocusNode();
        addTearDown(field.dispose);
        var retried = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: travelAppTheme(platform: device.platform),
            home: Scaffold(
              body: Column(
                children: [
                  TextField(focusNode: field),
                  InlineNotice(
                    'We could not sign you in.',
                    onRetry: () => retried++,
                  ),
                ],
              ),
            ),
          ),
        );
        field.requestFocus();
        await tester.pump();
        await tester.tap(find.widgetWithText(TextButton, 'Retry'));
        await tester.pumpAndSettle();
        expect(retried, 1);
        expect(field.hasFocus, isTrue);
      }, variant: TargetPlatformVariant.only(device.platform));
    }
  });

  group('134 (1) FAB-3: a focused selected chip draws its ring around its '
      'Lemon fill', () {
    for (final device in _devices) {
      for (final scale in [1.0, 1.5, 2.0, if (device.ios) 3.12]) {
        testWidgets(
          '${device.name} at ${_pct(scale)}: the ring around the Lemon fill',
          (tester) async {
            await tester.runAsync(loadBrandFonts);
            _view(tester, device, scale);
            final on = FocusNode();
            final off = FocusNode();
            addTearDown(on.dispose);
            addTearDown(off.dispose);
            await tester.pumpWidget(
              MaterialApp(
                theme: travelAppTheme(platform: device.platform),
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DjlChip(
                          label: 'Refundable only',
                          selected: true,
                          onSelected: (_) {},
                          focusNode: on,
                        ),
                        DjlChip(
                          label: 'Free cancellation only',
                          selected: false,
                          onSelected: (_) {},
                          focusNode: off,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            final chip = find.widgetWithText(FilterChip, 'Refundable only');
            Future<Color> fill() async {
              final box = tester.getRect(chip);
              return _pixel(
                tester,
                Offset(box.left + 14, box.top + box.height / 2 - 10),
              );
            }

            expect(await fill(), DjlColor.lemon);
            // Focus highlights on (a key press), the chip focused.
            await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
            on.requestFocus();
            await tester.pumpAndSettle();
            expect(
              FocusManager.instance.highlightMode,
              FocusHighlightMode.traditional,
            );
            // The ring is drawn...
            expect(_drawnSide(tester, chip).color, DjlColor.focus);
            expect(_drawnSide(tester, chip).width, 2);
            // ...around the Lemon fill, never instead of it (denied: Desk).
            expect(await fill(), DjlColor.lemon);
            // An off chip keeps its focus highlight.
            off.requestFocus();
            await tester.pumpAndSettle();
            final offChip = find.widgetWithText(
              FilterChip,
              'Free cancellation only',
            );
            expect(_drawnSide(tester, offChip).color, DjlColor.focus);
            expect(await fill(), DjlColor.lemon);
          },
          variant: TargetPlatformVariant.only(device.platform),
        );
      }
    }
  });
}
