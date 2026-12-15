// Round R9, lane N, PM decision 132 (6): a Retry-After countdown keeps one
// height through the whole countdown at every text size. At Android 200%
// "Try again in / 19 seconds." took two lines and "4 seconds" one, so the
// results list jumped about 100 px mid-countdown. The room of the starting
// count is kept by the shared WaitLine, so every countdown surface gets it:
// the Explore held action by Search, results failure notices (hotels,
// flights, cars), the filter re-search notice, saved details, the sign-in
// sheet, the checkout price stub's footnote, the receipt's docked notice and
// the cancellation quote sheet.
//
// The harness (the golden devices' screens, the production router and the
// surfaces) is round R8a's (r8_test.dart), repeated here because its
// helpers are private to that file.
//
// Each surface starts a 20 second wait and is read at every second from 20
// to 1, on iOS at 100%, 200% and AX5 (312%) and on Android at 100% and
// 200%, with animations on and off: the countdown line and the notice it
// sits in keep one height. Denied: on the base build the line at 200% is
// two lines at 19 seconds and one line at 4 seconds.

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/retry_gate.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart'
    show CarCancellationTimeline;
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/shared/widgets/retry_wait.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart'
    show Reader, androidPhone, applyDevice, iPhone17Pro, loadBrandFonts, themed;
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import 'account/account_driver.dart' show confirmNative;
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
}

const _iPhone = _Device('iOS', Size(402, 874), 62, 34, TargetPlatform.iOS);
const _android = _Device(
  'Android',
  Size(411, 914),
  36,
  24,
  TargetPlatform.android,
);

/// 100% and 200% on both platforms, and AX5 (312%) on the iPhone.
const _sizes = <(_Device, double)>[
  (_iPhone, 1),
  (_iPhone, 2),
  (_iPhone, 3.12),
  (_android, 1),
  (_android, 2),
];

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => 'animations ${reduced ? 'off' : 'on'}';

DateTime _now() => DateTime(2027, 1, 7, 9);

/// A 429 with Retry-After of [seconds].
TravelFailure _limited(int seconds) => TravelFailure.fromResponse(429, {
  'error': {'code': 'RATE_LIMITED', 'message': 'x'},
}, retryAfter: '$seconds');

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

/// Sets the view to [device] at [scale] text, undone at tear-down.
void _view(WidgetTester tester, _Device device, double scale) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = device.size;
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Pumps a fresh app showing [home].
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

/// Opens [route] over a plain page.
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

/// Scrolls the page until [finder] is built and in view, then taps it.
Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .hitTestable()
          .first,
    );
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

/// Opens a surface with a Retry-After wait of the given seconds running;
/// returns what to dispose once the screen is gone.
typedef _Open =
    Future<List<ChangeNotifier>> Function(
      WidgetTester tester,
      _Device device,
      int seconds,
      bool reduced,
    );

class _Surface {
  const _Surface(this.name, this.open);

  final String name;
  final _Open open;
}

final _surfaces = <_Surface>[
  _Surface('the hotel search form, the wait by Search', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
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
      Scaffold(
        body: SafeArea(
          child: HotelsPage(
            repository: services.hotels,
            clock: _now,
            controller: search,
          ),
        ),
      ),
      reduced: reduced,
    );
    return [search];
  }),
  _Surface('the flight search form, the wait under Search', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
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
      Scaffold(
        body: SafeArea(
          child: FlightsPage(
            repository: services.flights,
            clock: _now,
            controller: search,
          ),
        ),
      ),
      reduced: reduced,
    );
    return [search];
  }),
  _Surface('the car search form, the wait under Search', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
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
      Scaffold(
        body: SafeArea(
          child: CarsPage(
            repository: services.cars,
            clock: _now,
            controller: search,
          ),
        ),
      ),
      reduced: reduced,
    );
    return [search];
  }),
  _Surface('hotel results, the failure notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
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
  }),
  _Surface('flight results, the failure notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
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
  }),
  _Surface('car results, the failure notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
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
  }),
  _Surface('hotel results, the filter re-search notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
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
  }),
  _Surface('saved details, the load notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(signedInAs: 'traveler_A'),
      account: FakeAccountRepository(
        onLoad: () async => throw _limited(seconds),
      ),
    );
    await _push(
      tester,
      device,
      services,
      const SavedDetailsRoute(),
      reduced: reduced,
    );
    return [];
  }),
  _Surface('saved details, Remove held', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(signedInAs: 'traveler_A'),
      account: FakeAccountRepository(
        onLoad: () async => const Account(
          saved: true,
          name: 'Sample Traveler',
          email: 'traveler@example.com',
        ),
        onRemove: () async => throw _limited(seconds),
      ),
    );
    await _push(
      tester,
      device,
      services,
      const SavedDetailsRoute(),
      reduced: reduced,
    );
    await _tapVisible(tester, find.text('Remove saved details'));
    await confirmNative(tester, 'Remove');
    await tester.pumpAndSettle();
    return [];
  }),
  _Surface('the sign-in sheet, the wait under its primary', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final transport = FakeTransport()
      ..on('POST', '/v1/session/password', (_) => throw _limited(seconds));
    final services = testServices(await testSession(transport: transport));
    await _push(
      tester,
      device,
      services,
      const SignInRoute(),
      reduced: reduced,
    );
    await tester.enterText(field('Email'), 'traveler@example.com');
    await tester.enterText(field('Password'), 'synthetic harbour lantern');
    // The primary scrolls with the form (R13): at the largest sizes it sits
    // below the fold.
    await tester.ensureVisible(find.text('Sign in with email'));
    await tester.pumpAndSettle();
    // The held primary's drain animates every second of the wait, so the
    // screen is read a moment after the refusal rather than settled.
    await tester.tap(find.text('Sign in with email'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    return [];
  }),
  _Surface('checkout, the price stub\'s footnote under the held Pay', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final transport = FakeTransport()
      ..on('POST', '/v1/bookings', (_) => throw _limited(seconds));
    final services = await scanServices(transport: transport, today: compNow);
    await _push(
      tester,
      device,
      services,
      CheckoutRoute(compStay()),
      reduced: reduced,
    );
    await _tapVisible(tester, find.byKey(const ValueKey('checkout-consent')));
    await _tapVisible(tester, find.textContaining(RegExp(r'^Pay USD')));
    return [];
  }),
  _Surface('the receipt, the docked refresh notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(signedInAs: 'traveler_A'),
      trips: FakeTripsRepository(onGet: (_) async => throw _limited(seconds)),
    );
    await _push(
      tester,
      device,
      services,
      ReceiptRoute(stayTrip()),
      reduced: reduced,
    );
    return [];
  }),
  _Surface('the cancellation quote sheet, Confirm held', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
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
  }),
];

/// The heights of every countdown on screen and of the notice each sits in
/// (the inline notice, the docked notice or the price stub), top to bottom.
List<double> _heights(WidgetTester tester) {
  final heights = <double>[];
  for (final element in find.byType(WaitLine).evaluate()) {
    final line = element.renderObject;
    if (line is! RenderBox || !line.attached || !line.hasSize) continue;
    heights.add(line.size.height);
    Element? holder;
    element.visitAncestorElements((ancestor) {
      final widget = ancestor.widget;
      if (widget is InlineNotice ||
          widget is DockedNotice ||
          widget is PriceStub) {
        holder = ancestor;
        return false;
      }
      return true;
    });
    final box = holder?.renderObject;
    if (box is RenderBox && box.hasSize) heights.add(box.size.height);
  }
  return heights;
}

/// Scrolls the countdown into view where the page builds it lazily.
Future<void> _reveal(WidgetTester tester) async {
  final line = find.byType(WaitLine);
  if (line.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      line,
      100,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .hitTestable()
          .first,
    );
  }
  await tester.pump();
}

/// Lets the running waits end and the screen go, so no timer outlives the
/// test.
Future<void> _close(WidgetTester tester, List<ChangeNotifier> owned) async {
  await tester.pumpWidget(const SizedBox.shrink());
  for (final notifier in owned) {
    notifier.dispose();
  }
  await tester.pump(const Duration(minutes: 3));
}

/// The countdown sentence shown on screen, as written.
String? _shownCount() {
  for (final element
      in find
          .descendant(
            of: find.byType(WaitLine),
            matching: find.byType(Semantics),
          )
          .evaluate()) {
    final widget = element.widget as Semantics;
    final value = widget.properties.value;
    if (value != null) return value;
  }
  return null;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('decision 132 (6): a countdown keeps one height from 20 seconds to '
      '1', () {
    for (final surface in _surfaces) {
      for (final (device, scale) in _sizes) {
        testWidgets('${surface.name}: ${device.name} at ${_pct(scale)}, '
            'animations on and off', (tester) async {
          await tester.runAsync(loadBrandFonts);
          _view(tester, device, scale);
          for (final reduced in const [false, true]) {
            final owned = await surface.open(tester, device, 20, reduced);
            await _reveal(tester);
            final start = _heights(tester);
            expect(start, isNotEmpty, reason: _motion(reduced));
            for (var seconds = 20; seconds >= 1; seconds--) {
              final case_ = '$seconds s, ${_motion(reduced)}';
              expect(_shownCount(), retryWaitText(seconds), reason: case_);
              expect(_heights(tester), start, reason: case_);
              expect(tester.takeException(), isNull, reason: case_);
              await tester.pump(const Duration(seconds: 1));
            }
            await _close(tester, owned);
          }
        }, variant: TargetPlatformVariant.only(device.platform));
      }
    }
  });

  group('decision 132 (6): the shared notices keep one height through the '
      'countdown at every width (every 5 pt from 240 to 430)', () {
    final widths = [for (var width = 240.0; width <= 430; width += 5) width];
    final notices = <String, Widget Function(RetryGate gate)>{
      'the inline notice with the wait under its sentence (results)': (gate) =>
          InlineNotice(
            'Too many attempts.',
            retryHeld: true,
            footer: RetryWait(gate),
          ),
      'the docked notice': (gate) => DockedNotice(
        child: InlineNotice(
          'We could not refresh this trip.',
          retryHeld: true,
          footer: RetryWait(gate),
        ),
      ),
      'a wait line on its own (Explore, sign-in, checkout)': (gate) =>
          RetryWait(gate),
    };
    for (final MapEntry(key: name, value: build) in notices.entries) {
      for (final (device, scale) in [
        (iPhone17Pro, 1.0),
        (iPhone17Pro, 2.0),
        (iPhone17Pro, 3.12),
        (androidPhone, 1.0),
        (androidPhone, 2.0),
      ]) {
        testWidgets('$name: ${device.name} at ${_pct(scale)}, every 5 pt '
            'from 240 to 430, 20 seconds to 1, animations on and off', (
          tester,
        ) async {
          await tester.runAsync(loadBrandFonts);
          for (final reduced in const [false, true]) {
            applyDevice(
              tester,
              device,
              Reader(textScale: scale, reduceMotion: reduced),
            );
            for (final width in widths) {
              final gate = RetryGate()..hold(const Duration(seconds: 20));
              final notice = GlobalKey();
              await tester.pumpWidget(
                themed(
                  device,
                  Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: width,
                      child: KeyedSubtree(key: notice, child: build(gate)),
                    ),
                  ),
                ),
              );
              await tester.pump(const Duration(milliseconds: 600));
              double height() => tester.getSize(find.byKey(notice)).height;
              final start = height();
              for (var seconds = 20; seconds >= 1; seconds--) {
                final case_ = '$width pt, $seconds s, ${_motion(reduced)}';
                expect(gate.waitMessage, retryWaitText(seconds), reason: case_);
                expect(height(), start, reason: case_);
                await tester.pump(const Duration(seconds: 1));
              }
              await tester.pumpWidget(const SizedBox.shrink());
              gate.dispose();
            }
          }
          expect(tester.takeException(), isNull);
        }, variant: TargetPlatformVariant.only(device.platform));
      }
    }
  });

  for (final (device, scale) in [
    (iPhone17Pro, 2.0),
    (iPhone17Pro, 3.12),
    (androidPhone, 2.0),
  ]) {
    testWidgets('decision 132 (6): a wait counted in minutes keeps one height '
        'into its seconds: ${device.name} at ${_pct(scale)}, 70 seconds to 1', (
      tester,
    ) async {
      await tester.runAsync(loadBrandFonts);
      applyDevice(tester, device, Reader(textScale: scale));
      for (var width = 240.0; width <= 430; width += 10) {
        final gate = RetryGate()..hold(const Duration(seconds: 70));
        final notice = GlobalKey();
        await tester.pumpWidget(
          themed(
            device,
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: KeyedSubtree(
                  key: notice,
                  child: InlineNotice(
                    'Too many attempts.',
                    retryHeld: true,
                    footer: RetryWait(gate),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 600));
        final start = tester.getSize(find.byKey(notice)).height;
        for (var seconds = 70; seconds >= 1; seconds--) {
          expect(gate.waitMessage, retryWaitText(seconds));
          expect(
            tester.getSize(find.byKey(notice)).height,
            start,
            reason: '$width pt, ${retryWaitText(seconds)}',
          );
          await tester.pump(const Duration(seconds: 1));
        }
        await tester.pumpWidget(const SizedBox.shrink());
        gate.dispose();
      }
    }, variant: TargetPlatformVariant.only(device.platform));
  }

  testWidgets('decision 132 (6): a wait line keeps the room of every count it '
      'will pass through, minutes then seconds', (tester) async {
    expect(waitLineRoom(retryWaitText(120)), [
      'Try again in 2 minutes.',
      'Try again in 1 minute.',
      'Try again in 59 seconds.',
      'Try again in 9 seconds.',
      'Try again in 1 second.',
    ]);
    expect(waitLineRoom(retryWaitText(20)), [
      'Try again in 20 seconds.',
      'Try again in 9 seconds.',
      'Try again in 1 second.',
    ]);
    expect(waitLineRoom(retryWaitText(4)), [
      'Try again in 4 seconds.',
      'Try again in 1 second.',
    ]);
    expect(waitLineRoom(retryWaitText(1)), ['Try again in 1 second.']);
    expect(waitLineRoom('Paused.'), ['Paused.']);
  });

  group('decision 132 (19): the car receipt\'s Lead driver keeps the section '
      'gap after the cancellation timeline', () {
    for (final (device, scale) in _sizes) {
      testWidgets(
        '${device.name} at ${_pct(scale)}',
        (tester) async {
          await tester.runAsync(loadBrandFonts);
          _view(tester, device, scale);
          final services = testServices(
            await testSession(signedInAs: 'traveler_A'),
            trips: FakeTripsRepository(onGet: (_) async => rentalTrip()),
          );
          await _push(
            tester,
            device,
            services,
            ReceiptRoute(rentalTrip()),
            reduced: false,
          );
          final label = find.text('Lead driver');
          await tester.scrollUntilVisible(
            label,
            100,
            scrollable: find
                .byWidgetPredicate(
                  (widget) =>
                      widget is Scrollable &&
                      widget.axisDirection == AxisDirection.down,
                )
                .first,
          );
          await tester.pumpAndSettle();
          final timeline = tester.getRect(
            find.byType(CarCancellationTimeline).first,
          );
          final lead = tester.getRect(label);
          // The receipt's section gap (20) over the row's own 7 pt: more than
          // the timeline's 18 pt between its steps, so the row never reads
          // as a fourth step.
          expect(lead.top - timeline.bottom, DjlSpace.lg + 7);
          expect(lead.top - timeline.bottom, greaterThan(18));
          expect(find.text('Synthetic Driver'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(device.platform),
      );
    }

    testWidgets('a stay and a flight receipt keep their traveler row where it '
        'was', (tester) async {
      await tester.runAsync(loadBrandFonts);
      _view(tester, _iPhone, 1);
      for (final trip in [stayTrip(), fareTrip()]) {
        final services = testServices(
          await testSession(signedInAs: 'traveler_A'),
          trips: FakeTripsRepository(onGet: (_) async => trip),
        );
        await _push(
          tester,
          _iPhone,
          services,
          ReceiptRoute(trip),
          reduced: false,
        );
        expect(
          find.byKey(
            const ValueKey('receipt-traveler-gap'),
            skipOffstage: false,
          ),
          findsNothing,
          reason: trip.kind,
        );
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });

  group('decision 132 (20): signed out, My Trips sets its large title where '
      'Account sets its own', () {
    for (final (device, scale) in _sizes) {
      testWidgets(
        '${device.name} at ${_pct(scale)}',
        (tester) async {
          await tester.runAsync(loadBrandFonts);
          _view(tester, device, scale);
          final services = testServices(await testSession());
          await tester.pumpWidget(TravelApp(services: services));
          await tester.pumpAndSettle();
          // The page's large title: the topmost of the name on screen (the
          // tab bar repeats it at the foot).
          Rect title(String name) {
            final rects = [
              for (final element in find.text(name).hitTestable().evaluate())
                tester.getRect(find.byWidget(element.widget).first),
            ]..sort((a, b) => a.top.compareTo(b.top));
            return rects.first;
          }

          await tester.tap(find.text('My Trips').last);
          await tester.pumpAndSettle();
          expect(
            find.text(
              'Sign in to book, see your trips and manage cancellations.',
            ),
            findsOneWidget,
          );
          final trips = title('My Trips');
          await tester.tap(tab('Profile'));
          await tester.pumpAndSettle();
          final account = title('Profile');
          expect(trips.top, closeTo(account.top, 2));
          expect(trips.left, closeTo(account.left, 2));
          expect(trips.height, greaterThanOrEqualTo(24));
          expect(account.height, greaterThanOrEqualTo(24));
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(device.platform),
      );
    }
  });

  test('decision 132 (21): the unused quiet pill tone is gone', () {
    expect(PillTone.values, [PillTone.ink, PillTone.outline, PillTone.lemon]);
  });
}
