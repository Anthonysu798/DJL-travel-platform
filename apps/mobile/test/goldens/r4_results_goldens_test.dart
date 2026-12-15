// Round 4 results-lane goldens (PM decisions 102, 108, docs/design/mobile.md
// 6.4, 6.6, 6.8, 6.9, 14): the results chip rows as one sideways row with a
// trailing fade (hotels, flights, cars), the Cars ticket on the route line
// where it no longer fits side by side, and Explore's Flights and Cars
// boards with "Continue your search" per vertical, on iOS and Android.
// Real widgets, synthetic data, Geist loaded through the harness. Update
// with:
//   flutter test test/goldens/r4_results_goldens_test.dart --update-goldens
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/cars/car_catalog.dart';
import '../features/flights/flight_fixtures.dart';
import '../features/home/fake_home_browse.dart';
import '../support/fakes.dart';
import '../support/finders.dart' as finders show vertical;
import '../support/fixtures.dart';
import 'harness.dart';

const _images = <ImageProvider>[
  AssetImage('assets/images/home/hero-cove.webp'),
];

/// A synthetic lowest fare of one of the web's sample routes on Feb 6,
/// 2027 (one way, economy, one traveler).
Offer sampleRouteFare(
  String origin,
  String destination, {
  required String carrier,
  required int totalMinor,
  required String depart,
  required String arrive,
  required int minutes,
  int dayOffset = 0,
}) => Offer.fromJson({
  ...flightOffer.toJson(),
  'id': 'sample-$origin-$destination',
  'title': carrier,
  'subtitle': '$origin · $destination',
  'totalMinor': totalMinor,
  'baseMinor': totalMinor - 4000,
  'taxMinor': 4000,
  'unitMinor': totalMinor,
  'details': {
    'startDate': '2027-02-06',
    'origin': origin,
    'destination': destination,
    'passengers': 1,
    'cabin': 'Economy',
    'baggage': 'Cabin bag',
    'segments': [
      {
        'origin': origin,
        'destination': destination,
        'departureLocal': '2027-02-06T$depart:00',
        'arrivalLocal': '2027-02-${dayOffset == 0 ? '06' : '07'}T$arrive:00',
        'stops': 0,
        'dayOffset': dayOffset,
        'durationMinutes': minutes,
      },
    ],
  },
});

/// The web's six sample routes, each with one synthetic lowest fare.
final sampleFares = [
  sampleRouteFare(
    'YYZ',
    'YVR',
    carrier: 'Synthetic Air 211',
    totalMinor: 31840,
    depart: '08:15',
    arrive: '10:40',
    minutes: 325,
  ),
  sampleRouteFare(
    'YYZ',
    'LHR',
    carrier: 'Synthetic Air 860',
    totalMinor: 68420,
    depart: '21:30',
    arrive: '09:35',
    minutes: 425,
    dayOffset: 1,
  ),
  sampleRouteFare(
    'YUL',
    'CDG',
    carrier: 'Synthetic Air 870',
    totalMinor: 71250,
    depart: '19:05',
    arrive: '08:10',
    minutes: 425,
    dayOffset: 1,
  ),
  sampleRouteFare(
    'YVR',
    'HND',
    carrier: 'Synthetic Air 7',
    totalMinor: 98760,
    depart: '13:20',
    arrive: '16:05',
    minutes: 645,
    dayOffset: 1,
  ),
  sampleRouteFare(
    'YYZ',
    'JFK',
    carrier: 'Synthetic Air 512',
    totalMinor: 24310,
    depart: '07:00',
    arrive: '08:35',
    minutes: 95,
  ),
  sampleRouteFare(
    'YVR',
    'YYC',
    carrier: 'Synthetic Air 118',
    totalMinor: 15990,
    depart: '06:45',
    arrive: '09:10',
    minutes: 85,
  ),
];

/// Services with Explore's boards from [browse] and, with [recents],
/// recent searches in every vertical (written after the test session, which
/// resets the secure storage), so a golden shows only the selected
/// vertical's.
Future<AppServices> _services({
  HomeBrowse? browse,
  bool recents = false,
}) async {
  final base = testServices(await testSession());
  final kept = recents
      ? RecentSearches(clock: () => DateTime(2027, 1, 7, 9))
      : null;
  await kept?.add(
    RecentSearch(
      vertical: 'hotel',
      place: 'Halifax',
      start: DateTime(2027, 3, 12),
      end: DateTime(2027, 3, 14),
      party: 2,
    ),
  );
  await kept?.add(
    RecentSearch(
      vertical: 'flight',
      place: 'YYZ-BZE',
      start: DateTime(2027, 2, 9),
      party: 1,
    ),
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
    homeBrowse: browse,
    recentSearches: kept,
  );
}

/// Explore in the home shell on [device], switched to [vertical], compared
/// with `r4/results/<device>/<name>.png`.
Future<void> _explore(
  WidgetTester tester, {
  required String name,
  required Device device,
  required String vertical,
  required AppServices services,
  Reader reader = const Reader(),
  double? heightPt,
}) => shootScreen(
  tester,
  path: 'r4/results/${device.name}/$name.png',
  device: device,
  reader: reader,
  heightPt: heightPt,
  images: _images,
  screen: AppScope(
    services: services,
    child: HomeShell(services: services),
  ),
  prepare: (tester) async {
    await tester.tap(finders.vertical(vertical));
    await tester.pump();
  },
);

/// [page] pushed over a blank route in the app's router, so it shows its
/// Back, compared with `r4/results/<device>/<name>.png`.
Future<void> _pushed(
  WidgetTester tester, {
  required String name,
  required Device device,
  required Widget Function() page,
  Reader reader = const Reader(),
  Future<void> Function(WidgetTester tester)? prepare,
}) async {
  final services = testServices(await testSession(), today: carsNow);
  await shootScreen(
    tester,
    path: 'r4/results/${device.name}/$name.png',
    device: device,
    reader: reader,
    screen: AppScope(
      services: services,
      child: Navigator(
        onGenerateRoute: (settings) => settings.name == '/'
            ? MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink())
            : AppRouter.onGenerateRoute(settings),
        onGenerateInitialRoutes: (_, _) => [
          MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
          MaterialPageRoute<void>(builder: (_) => page()),
        ],
      ),
    ),
    prepare: prepare,
  );
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final device in devices) {
    group(device.name, () {
      // Explore's Flights board, with only the flight recent search.
      testWidgets('explore, Fly from Canada', (tester) async {
        final services = await _services(
          browse: FakeHomeBrowse(fares: () async => sampleFares),
          recents: true,
        );
        await _explore(
          tester,
          name: 'explore_flights_board',
          device: device,
          vertical: 'Flights',
          services: services,
          heightPt: 2600,
        );
      });

      // Explore's Cars board: the counters under their countries.
      testWidgets('explore, Pick up a car where you land', (tester) async {
        final services = await _services(
          browse: FakeHomeBrowse(),
          recents: true,
        );
        await _explore(
          tester,
          name: 'explore_cars_board',
          device: device,
          vertical: 'Cars',
          services: services,
          heightPt: 2200,
        );
      });

      // The chip rows: one sideways row on the gutter, fading at the end.
      testWidgets('hotel results chip row', (tester) async {
        final hotels = FakeHotelsRepository((_) async => [hotelOffer]);
        final search = HotelSearchController(
          repository: hotels,
          clock: () => DateTime(2027, 1, 7, 9),
        )..destination.text = 'Toronto';
        addTearDown(search.dispose);
        await search.search();
        await _pushed(
          tester,
          name: 'hotel_results_chips',
          device: device,
          page: () => HotelResultsPage(search: search),
        );
      });
      testWidgets('flight results chip row', (tester) async {
        final flights = FakeFlightsRepository((_) async => oneWayFares);
        final search = FlightSearchController(
          repository: flights,
          clock: () => DateTime(2027, 1, 7, 9),
        );
        addTearDown(search.dispose);
        await search.search();
        await _pushed(
          tester,
          name: 'flight_results_chips',
          device: device,
          page: () => FlightResultsPage(search: search),
        );
      });
      testWidgets('car results chip row scrolled to Filters', (tester) async {
        final cars = FakeCarsRepository((_) async => carCatalog);
        final search = CarSearchController(
          repository: cars,
          clock: () => carsNow,
        );
        addTearDown(search.dispose);
        await search.search();
        await _pushed(
          tester,
          name: 'car_results_chips_end',
          device: device,
          page: () => CarResultsPage(search: search),
          prepare: (tester) async {
            await tester.drag(find.byType(ChipRow).last, const Offset(-600, 0));
            await tester.pumpAndSettle();
          },
        );
      });
    });
  }

  // iOS-only states.
  testWidgets('explore, Fly from Canada at 200%', (tester) async {
    final services = await _services(
      browse: FakeHomeBrowse(fares: () async => sampleFares.take(2).toList()),
    );
    await _explore(
      tester,
      name: 'explore_flights_board_200',
      device: iPhone17Pro,
      vertical: 'Flights',
      services: services,
      reader: const Reader(textScale: 2),
      heightPt: 3400,
    );
  });
  testWidgets('explore, Pick up a car where you land at 200%', (tester) async {
    final services = await _services(browse: FakeHomeBrowse());
    await _explore(
      tester,
      name: 'explore_cars_board_200',
      device: iPhone17Pro,
      vertical: 'Cars',
      services: services,
      reader: const Reader(textScale: 2),
      heightPt: 3600,
    );
  });
  testWidgets('explore, fares loading', (tester) async {
    final services = await _services(browse: FakeHomeBrowse(fares: never));
    await _explore(
      tester,
      name: 'explore_flights_loading',
      device: iPhone17Pro,
      vertical: 'Flights',
      services: services,
      heightPt: 1700,
    );
  });
  testWidgets('explore, fares unavailable', (tester) async {
    final services = await _services(
      browse: FakeHomeBrowse(fares: () => Future.error(StateError('down'))),
    );
    await _explore(
      tester,
      name: 'explore_flights_failed',
      device: iPhone17Pro,
      vertical: 'Flights',
      services: services,
      heightPt: 1400,
    );
  });
  testWidgets('explore, hotels list only hotel recent searches', (
    tester,
  ) async {
    final services = await _services(recents: true);
    await _explore(
      tester,
      name: 'explore_hotel_recents',
      device: iPhone17Pro,
      vertical: 'Hotels',
      services: services,
      heightPt: 1500,
    );
  });
  testWidgets('cars ticket at 120%, stacked where the line does not fit', (
    tester,
  ) async {
    final cars = FakeCarsRepository((_) async => carCatalog);
    final services = testServices(
      await testSession(),
      cars: cars,
      today: carsNow,
    );
    await shootScreen(
      tester,
      path: 'r4/results/ios/cars_ticket_120.png',
      device: iPhone17Pro,
      reader: const Reader(textScale: 1.2),
      heightPt: 1100,
      screen: AppScope(
        services: services,
        child: Scaffold(
          backgroundColor: DjlColor.paper,
          body: SafeArea(
            bottom: false,
            child: CarsPage(repository: cars, clock: services.clock),
          ),
        ),
      ),
    );
  });
  testWidgets('cars ticket, one-way to another zone', (tester) async {
    final cars = FakeCarsRepository((_) async => carCatalog);
    final services = testServices(
      await testSession(),
      cars: cars,
      today: carsNow,
    );
    await shootScreen(
      tester,
      path: 'r4/results/android/cars_ticket_oneway.png',
      device: androidPhone,
      heightPt: 1100,
      screen: AppScope(
        services: services,
        child: Scaffold(
          backgroundColor: DjlColor.paper,
          body: SafeArea(
            bottom: false,
            child: CarsPage(repository: cars, clock: services.clock),
          ),
        ),
      ),
      prepare: (tester) async {
        await tester.tap(find.text('Return to a different location'));
        await tester.pumpAndSettle();
      },
    );
  });
  // A chip row at 310% text: a long label wraps inside its chip.
  testWidgets('car results chip row at 310%', (tester) async {
    final cars = FakeCarsRepository((_) async => carCatalog);
    final search = CarSearchController(repository: cars, clock: () => carsNow);
    addTearDown(search.dispose);
    await search.search();
    await _pushed(
      tester,
      name: 'car_results_chips_310',
      device: iPhone17Pro,
      reader: const Reader(textScale: 3.1),
      page: () => CarResultsPage(search: search),
      prepare: (tester) async {
        // The list scrolled down to the chip row, which stays at its start.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -440));
        await tester.pumpAndSettle();
      },
    );
  });
}
