// R6 text step (PM decision 124, with 93, 95, 97, 108, 112, 117, 118 and
// 119 still in force): a scanner that reads back every paragraph the app
// draws on its main screens and sheets, on the golden devices at the sizes
// beyond 200% the device reviews used (iOS AX5, a 3.1 text scale on the
// iPhone 17 Pro; iOS AX2, 1.94) and at Android's 200%, and fails on what
// decision 124 forbids at any size:
//
// * a drawn line that starts with the " · " separator's dot;
// * a break inside a word without a hyphen, unless that single word is
//   wider than its line at the size it is drawn (its capped size), the
//   310% gap decision 124 records; a break at a no-break space (it splits
//   what the text binds);
// * a glyph drawn past its 1.5x cap (decisions 97 and 124);
// * a unit split from its number ("1 / guest", "Jan / 12", "USD / 25.00");
// * a clipped or ellipsized airport or counter code.
//
// Each screen is scrolled end to end, every vertical scroll view on it, so
// lazily built rows are read too. With R6_SCAN_DIR set, each test writes
// what it found (and the gap breaks it allowed) to a JSON file there, for
// the step's before and after report.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../goldens/r4_results_goldens_test.dart' show sampleFares;
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/text_scan.dart';
import 'cars/car_catalog.dart';
import 'checkout/checkout_fixtures.dart';
import 'flights/flight_fixtures.dart';
import 'home/fake_home_browse.dart';
import 'trips/trip_fixtures.dart';

/// A golden device's screen: logical size, safe areas and platform.
class ScanDevice {
  const ScanDevice(this.name, this.size, this.top, this.bottom, this.platform);

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;
}

const scanIPhone = ScanDevice(
  'iOS',
  Size(402, 874),
  62,
  34,
  TargetPlatform.iOS,
);
const scanAndroid = ScanDevice(
  'Android',
  Size(411, 914),
  36,
  24,
  TargetPlatform.android,
);

/// The settings the device reviews read: iOS AX5 (310%) and AX2 (194%) on
/// the iPhone 17 Pro, Android's 200%.
const scanSettings = <(ScanDevice, double)>[
  (scanIPhone, 3.1),
  (scanIPhone, 1.94),
  (scanAndroid, 2.0),
];

String _pct(double scale) => '${(scale * 100).round()}%';

DateTime _now() => DateTime(2027, 1, 7, 9);

/// Recent searches in every vertical, as the device reviews had them:
/// Toronto and Tofino stays, a one-way and a round-trip flight, and a car.
Future<RecentSearches> _recents() async {
  final kept = RecentSearches(clock: _now);
  for (final entry in [
    RecentSearch(
      vertical: 'hotel',
      place: 'Tofino',
      start: DateTime(2027, 2, 6),
      end: DateTime(2027, 2, 8),
      party: 2,
    ),
    RecentSearch(
      vertical: 'hotel',
      place: 'Toronto',
      start: DateTime(2027, 1, 9),
      end: DateTime(2027, 1, 11),
      party: 1,
    ),
    RecentSearch(
      vertical: 'car',
      place: 'YYZ',
      start: DateTime(2027, 1, 9),
      end: DateTime(2027, 1, 12),
      startTime: '10:00',
      endTime: '10:00',
    ),
    RecentSearch(
      vertical: 'flight',
      place: 'YYZ-YVR',
      start: DateTime(2027, 1, 10),
      end: DateTime(2027, 1, 17),
      party: 1,
    ),
    RecentSearch(
      vertical: 'flight',
      place: 'YYZ-BZE',
      start: DateTime(2027, 2, 6),
      party: 1,
    ),
  ]) {
    await kept.add(entry);
  }
  return kept;
}

/// The app's services over [transport], signed in as Traveler A, with
/// Explore's boards, recent searches in every vertical, and trips.
Future<AppServices> scanServices({
  FakeTransport? transport,
  FakeTripsRepository? trips,
  FakeCheckoutRepository? checkout,
  DateTime? today,
}) async {
  final session = await testSession(
    transport: transport ?? FakeTransport(),
    signedInAs: 'traveler_A',
  );
  final recents = await _recents();
  final base = testServices(
    session,
    hotels: FakeHotelsRepository((_) async => sampleCatalog()),
    flights: FakeFlightsRepository((_) async => oneWayFares),
    cars: FakeCarsRepository((_) async => carCatalog),
    trips:
        trips ??
        FakeTripsRepository(
          onList: (_) async => TripPage(items: ledgerTrips(), nextCursor: null),
        ),
    checkout:
        checkout ??
        FakeCheckoutRepository(
          onQuote: (_) async => compStayQuote(),
          cancellation: CancellationStatus.fromJson(compFeeTier),
          onSaved: () async => const Account(
            saved: true,
            name: 'Sample Traveler',
            email: 'traveler@example.com',
          ),
        ),
    today: today,
  );
  return AppServices(
    session: base.session,
    hotels: base.hotels,
    flights: base.flights,
    cars: base.cars,
    checkout: base.checkout,
    trips: base.trips,
    account: base.account,
    clock: base.clock,
    showDemoProfiles: true,
    homeBrowse: FakeHomeBrowse(fares: () async => sampleFares),
    recentSearches: recents,
  );
}

/// Launches the app on [device] at [scale] text with [services].
Future<void> launchScan(
  WidgetTester tester,
  ScanDevice device,
  double scale,
  AppServices services,
) async {
  await tester.runAsync(loadBrandFonts);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = device.size;
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(TravelApp(services: services));
  await tester.pumpAndSettle();
}

/// Home owns the booking forms and pushes results on the app stack.
BuildContext _home(WidgetTester tester) =>
    tester.element(find.byType(TravelHome));

Future<void> _push(WidgetTester tester, AppRoute<Object?> route) async {
  AppNavigator.push(_home(tester), route);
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

/// The glyphs on screen drawn larger than 1.5x their size at 100% text
/// (PM decisions 97 and 124), transforms included. A route arrow is a
/// letter of its line, scaled with its codes (PM decision 107), not a
/// glyph.
List<String> glyphsPastCap(WidgetTester tester) => [
  for (final element
      in find
          .byType(TravelIcon)
          .evaluate()
          .where(
            (element) => find
                .ancestor(
                  of: find.byElementPredicate((e) => e == element),
                  matching: find.byType(RouteArrow),
                )
                .evaluate()
                .isEmpty,
          ))
    if (element.renderObject case final RenderBox box when box.hasSize)
      if (() {
        final icon = element.widget as TravelIcon;
        final rect = MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        );
        final base = icon.size ?? IconTheme.of(element).size ?? 24;
        return math.max(rect.width, rect.height) > base * 1.5 + .5;
      }())
        'glyph of ${(element.widget as TravelIcon).size} pt drawn past '
            '1.5x',
];

/// Every defect decision 124 forbids on the screen as it stands, reading
/// each vertical scroll view from its start to its end.
Future<List<String>> scanScreen(
  WidgetTester tester, {
  List<String>? gaps,
}) async {
  final found = <String>{};
  final allowed = <String>{};
  void read() {
    final seen = <String>[];
    found
      ..addAll(textDefectsOnScreen(gaps: seen))
      ..addAll(glyphsPastCap(tester));
    allowed.addAll(seen);
  }

  read();
  final scrollables = find
      .byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
      )
      .evaluate()
      .map((element) => (element as StatefulElement).state as ScrollableState)
      .toList();
  for (final state in scrollables) {
    if (!state.mounted) continue;
    final position = state.position;
    if (!position.hasContentDimensions || position.maxScrollExtent <= 0) {
      continue;
    }
    final start = position.pixels;
    final step = position.viewportDimension * .5;
    for (
      var offset = position.minScrollExtent;
      offset < position.maxScrollExtent + step;
      offset += step
    ) {
      if (!state.mounted) break;
      position.jumpTo(offset.clamp(0, position.maxScrollExtent));
      await tester.pump();
      read();
    }
    if (state.mounted) {
      position.jumpTo(start);
      await tester.pump();
    }
  }
  gaps?.addAll(allowed);
  return found.toList()..sort();
}

/// Writes [defects] and [gaps] for [name] to R6_SCAN_DIR, when it is set.
void _report(String name, List<String> defects, List<String> gaps) {
  final dir = Platform.environment['R6_SCAN_DIR'];
  if (dir == null || dir.isEmpty) return;
  final file = File(
    '$dir/${name.replaceAll(RegExp('[^A-Za-z0-9]+'), '_')}.json',
  );
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(
    const JsonEncoder.withIndent(
      '  ',
    ).convert({'surface': name, 'defects': defects, 'gaps': gaps}),
  );
}

/// One surface: how to open it on a launched app.
typedef _Open = Future<void> Function(WidgetTester tester);

/// The services a surface launches with (Explore's by default).
typedef _Services = Future<AppServices> Function();

class _Surface {
  const _Surface(this.name, this.open, {this.services});

  final String name;
  final _Open open;
  final _Services? services;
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

AppServices _services(WidgetTester tester) =>
    AppScope.of(tester.element(find.byType(TravelHome)));

/// The trips a receipt surface reads: [trip] on every read.
_Services _receiptServices(Trip trip, {DateTime? today}) =>
    () => scanServices(
      trips: FakeTripsRepository(
        onGet: (_) async => trip,
        onList: (_) async => TripPage(items: [trip], nextCursor: null),
      ),
      today: today,
    );

Future<void> _openReceipt(WidgetTester tester, Trip trip) async {
  AppNavigator.push(_home(tester), ReceiptRoute(trip));
  await tester.pumpAndSettle();
}

final _surfaces = <_Surface>[
  _Surface('Explore destination guide', (tester) async {
    await tester.tap(tab('Explore'));
    await tester.pumpAndSettle();
  }),
  _Surface('Home hotels with recents and boards', (tester) async {}),
  _Surface('Home flights with recents and boards', (tester) async {
    await tester.tap(vertical('Flights'));
    await tester.pumpAndSettle();
  }),
  _Surface('Home cars with recents and boards', (tester) async {
    await tester.ensureVisible(vertical('Cars'));
    await tester.tap(vertical('Cars'));
    await tester.pumpAndSettle();
  }),
  _Surface('hotel results', (tester) async {
    final search = _hotelSearch(_services(tester));
    addTearDown(search.dispose);
    await search.search();
    await _push(tester, HotelResultsRoute(search));
  }),
  _Surface('flight results', (tester) async {
    final search = _flightSearch(_services(tester));
    addTearDown(search.dispose);
    await search.search();
    await _push(tester, FlightResultsRoute(search));
  }),
  _Surface('car results', (tester) async {
    final search = _carSearch(_services(tester));
    addTearDown(search.dispose);
    await search.search();
    await _push(tester, CarResultsRoute(search));
  }),
  _Surface('hotel detail with its stub', (tester) async {
    await _push(tester, OfferDetailsRoute(compStay()));
  }),
  _Surface('hotel price details sheet', (tester) async {
    await _push(tester, OfferDetailsRoute(compStay()));
    await _tapVisible(
      tester,
      find.descendant(
        of: find.byType(PriceStub),
        matching: find.byType(Amount),
      ),
    );
  }),
  _Surface('fare detail with its stub', (tester) async {
    await _push(tester, const OfferDetailsRoute(compFare));
  }),
  _Surface('vehicle detail with its stub', (tester) async {
    await _push(tester, OfferDetailsRoute(freeEconomy));
  }),
  _Surface('checkout quoted', (tester) async {
    await _push(tester, CheckoutRoute(compStay()));
  }, services: () => scanServices(today: compNow)),
  _Surface(
    'checkout pending',
    (tester) async {
      await _push(tester, CheckoutRoute(compStay()));
      final consent = find.byKey(const ValueKey('checkout-consent'));
      await _tapVisible(tester, consent);
      await _tapVisible(tester, find.textContaining(RegExp(r'^Pay USD')));
    },
    services: () async {
      final transport = FakeTransport()
        ..on(
          'POST',
          '/v1/bookings',
          (_) => throw const TravelFailure('offline', uncertain: true),
        );
      return scanServices(transport: transport, today: compNow);
    },
  ),
  _Surface(
    'receipt pending',
    (tester) => _openReceipt(
      tester,
      stayTrip(status: 'held', paymentStatus: 'not_started'),
    ),
    services: _receiptServices(
      stayTrip(status: 'held', paymentStatus: 'not_started'),
    ),
  ),
  _Surface(
    'receipt confirmed',
    (tester) => _openReceipt(tester, stayTrip()),
    services: _receiptServices(stayTrip()),
  ),
  _Surface(
    'receipt cancelled with the refund tracker',
    (tester) => _openReceipt(
      tester,
      stayTrip(
        status: 'cancelled',
        refundStatus: 'pending',
        cancellation: const {'tier': 'none'},
      ),
    ),
    services: _receiptServices(
      stayTrip(
        status: 'cancelled',
        refundStatus: 'pending',
        cancellation: const {'tier': 'none'},
      ),
    ),
  ),
  _Surface('cancellation quote sheet', (tester) async {
    await _openReceipt(tester, stayTrip());
    await _tapVisible(tester, find.text('Review cancellation'));
  }, services: _receiptServices(stayTrip())),
  _Surface('My Trips', (tester) async {
    await tester.tap(find.text('My Trips').last);
    await tester.pumpAndSettle();
  }),
  _Surface('Profile', (tester) async {
    await tester.tap(tab('Profile'));
    await tester.pumpAndSettle();
  }),
  _Surface('hotel destination picker with recents', (tester) async {
    final search = _hotelSearch(_services(tester));
    addTearDown(search.dispose);
    showDestinationPicker(_home(tester), search);
    await tester.pumpAndSettle();
  }),
  _Surface('hotel dates sheet', (tester) async {
    final search = _hotelSearch(_services(tester));
    addTearDown(search.dispose);
    showStayDatesPicker(_home(tester), search, checkOut: false);
    await tester.pumpAndSettle();
  }),
  _Surface('guests sheet', (tester) async {
    final search = _hotelSearch(_services(tester));
    addTearDown(search.dispose);
    showGuestsPicker(_home(tester), search);
    await tester.pumpAndSettle();
  }),
  _Surface('airport picker', (tester) async {
    AppNavigator.push(
      _home(tester),
      AirportPickerRoute(
        title: 'Arrival airport',
        airports: _services(tester).flights.airports,
      ),
    );
    await tester.pumpAndSettle();
  }),
  _Surface('flight dates sheet', (tester) async {
    final search = _flightSearch(_services(tester))
      ..chooseDates(
        depart: DateTime(2027, 1, 10),
        returnDate: DateTime(2027, 1, 17),
      );
    addTearDown(search.dispose);
    showFlightDatesSheet(_home(tester), search, end: FlightDateEnd.ret);
    await tester.pumpAndSettle();
  }),
  _Surface('passengers sheet', (tester) async {
    final search = _flightSearch(_services(tester));
    addTearDown(search.dispose);
    showFlightPartySheet(_home(tester), search);
    await tester.pumpAndSettle();
  }),
  _Surface('counter picker', (tester) async {
    AppNavigator.push(
      _home(tester),
      CounterPickerRoute(
        title: 'Pick-up location',
        counters: _services(tester).cars.counters,
      ),
    );
    await tester.pumpAndSettle();
  }),
  _Surface('car dates sheet with one rule', (tester) async {
    final search =
        CarSearchController(repository: _services(tester).cars, clock: _now)
          ..chooseDate(pickup: true, selection: DateTime(2027, 1, 7))
          ..chooseDate(pickup: false, selection: DateTime(2027, 1, 7))
          ..setTime(pickup: true, value: '07:30')
          ..setTime(pickup: false, value: '07:00');
    addTearDown(search.dispose);
    showRentalDatesSheet(_home(tester), search, pickup: true);
    await tester.pumpAndSettle();
  }),
];

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  group('decision 124: no screen draws what the rules beyond 200% forbid', () {
    for (final (device, scale) in scanSettings) {
      for (final surface in _surfaces) {
        final name = '${device.name} ${_pct(scale)} ${surface.name}';
        testWidgets(
          '$name: no line starts with " · ", no word or unit is split, no '
          'code is cut',
          (tester) async {
            final services = await (surface.services ?? scanServices)();
            await launchScan(tester, device, scale, services);
            await surface.open(tester);
            final gaps = <String>[];
            final defects = await scanScreen(tester, gaps: gaps);
            _report(name, defects, gaps);
            expect(defects, isEmpty);
            expect(tester.takeException(), isNull);
          },
          variant: TargetPlatformVariant.only(device.platform),
        );
      }
    }
  });
}
