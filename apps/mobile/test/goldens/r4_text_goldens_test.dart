// R4 text lane goldens (PM decisions 100, 107, 109 and 112): each screen the
// native capture showed broken at the largest text size, rendered at 200%
// on iOS and Android (175% for the switch and the pickers), and the route
// arrow at 100%; with the car dates sheet's rule sentences at 100%, 150%
// and 200% (PM decision 118). Real widgets, synthetic data, Geist loaded
// through the harness. Every 200% render is also scanned: no drawn line
// starts with the " · " separator's dot, and no word is split across two
// lines. Update with:
//   flutter test test/goldens/r4_text_goldens_test.dart --update-goldens
import 'dart:async';

import 'package:djl_travel/app/travel_app.dart' show HomeShell, travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/retry_gate.dart';
import 'package:djl_travel/features/account/presentation/pages/sign_in_page.dart'
    show TravelerSignIn;
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/features/trips/presentation/widgets/cancellation_sheet.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/cars/car_catalog.dart';
import '../features/flights/flight_fixtures.dart';
import '../features/trips/trip_fixtures.dart';
import '../support/drivers/flight_search_driver.dart';
import '../support/drivers/sign_in_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import '../support/text_scan.dart';
import 'harness.dart';
import 'reference_mask.dart';

DateTime _now() => DateTime(2027, 1, 7, 9);

/// The services a golden runs with: fakes on the golden clock, the
/// development badge on (Explore's "Local demo").
Future<AppServices> _services({bool signedIn = false}) async {
  final session = await testSession(
    signedInAs: signedIn ? 'traveler_K3J9QX' : null,
  );
  return AppServices(
    session: session,
    hotels: FakeHotelsRepository((_) async => [hotelOffer]),
    flights: FakeFlightsRepository((_) async => oneWayFares),
    cars: FakeCarsRepository((_) async => carCatalog),
    checkout: FakeCheckoutRepository(),
    trips: FakeTripsRepository(),
    account: FakeAccountRepository(),
    clock: _now,
    showDemoProfiles: true,
    showEnvironmentBadge: true,
  );
}

/// Renders [home] in the app's router on [device] with [reader], lets
/// [prepare] move it to the state under test, and compares the screen with
/// `r4/text/<device>/<name>.png`, through the harness's fonts, reader
/// settings, real shadows, device chrome and fixed settle (as
/// [shootScreen] does, with the services and the router above the app so
/// sheets and pushed routes find them). A 200% render is scanned for lines
/// that start with the separator's dot and for words split across lines.
Future<void> _shoot(
  WidgetTester tester, {
  required String name,
  required Device device,
  required Widget Function(AppServices services) home,
  Reader reader = const Reader(),
  AppServices? services,
  Future<void> Function(WidgetTester tester)? prepare,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  tester.view.physicalSize = device.physical;
  final scope = services ?? await _services();
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(
      AppScope(
        services: scope,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: travelAppTheme(platform: device.platform),
          builder: (context, child) => DjlReaderSettings(
            child: Material(
              type: MaterialType.transparency,
              child: DeviceChrome(device: device, child: child!),
            ),
          ),
          onGenerateRoute: AppRouter.onGenerateRoute,
          onUnknownRoute: AppRouter.onUnknownRoute,
          home: home(scope),
        ),
      ),
    );
    // The cove and any other photograph are decoded before the frame.
    await precache(tester, const [
      AssetImage('assets/images/home/hero-cove.webp'),
    ]);
    await settle(tester);
    if (prepare != null) {
      await prepare(tester);
      await settle(tester);
    }
    expect(tester.takeException(), isNull, reason: 'no overflow');
    if (reader.textScale >= 2) {
      expect(linesStartingWithDot(), isEmpty, reason: 'decision 112');
      expect(splitWordsOnScreen(), isEmpty, reason: 'no word is broken');
    }
    await maskBookingReferences(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('r4/text/${device.name}/$name.png'),
    );
  } finally {
    debugDisableShadows = true;
  }
}

Widget _page(Widget child) => Scaffold(
  backgroundColor: DjlColor.desk,
  body: SafeArea(bottom: false, child: child),
);

/// A page with one button that opens [open] (a sheet).
Widget _opener(void Function(BuildContext context) open) => _page(
  Center(
    child: Builder(
      builder: (context) =>
          TextButton(onPressed: () => open(context), child: const Text('Open')),
    ),
  ),
);

/// [page] pushed over a blank page, so its Back shows.
Widget _pushed(Widget page) => Navigator(
  onGenerateInitialRoutes: (_, _) => [
    MaterialPageRoute<void>(
      builder: (_) => const ColoredBox(color: DjlColor.desk),
    ),
    MaterialPageRoute<void>(builder: (_) => page),
  ],
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

/// The open sheet's months scroll.
Finder _sheetScroll() => find
    .ancestor(
      of: find.byType(RangeCalendar).first,
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _toSheetTop(WidgetTester tester) async {
  await tester.drag(_sheetScroll(), const Offset(0, 20000));
  await tester.pumpAndSettle();
}

Future<void> _toSheetEnd(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(sheetFooterKey),
    2000,
    scrollable: _sheetScroll(),
  );
  // The months are built lazily: reveal the footer until it stays put.
  for (var i = 0; i < 3; i++) {
    await tester.ensureVisible(find.byKey(sheetFooterKey));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final device in devices) {
    group(device.name, () {
      // F3: the picker sheets at 175% and 200%.
      for (final scale in const [1.75, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('hotel dates sheet at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'hotel_dates_${reader.tag}',
            device: device,
            reader: reader,
            home: (services) => _page(
              HotelsPage(repository: services.hotels, clock: services.clock),
            ),
            prepare: (tester) async {
              await _tap(tester, cell('Check-in'));
              // At 200%: the end of the one scroll, where Done now sits.
              if (scale >= 2) await _toSheetEnd(tester);
            },
          );
        });

        testWidgets('car dates and times sheet at ${reader.tag}%', (
          tester,
        ) async {
          await _shoot(
            tester,
            name: 'car_dates_${reader.tag}',
            device: device,
            reader: reader,
            home: (services) => _page(
              CarsPage(repository: services.cars, clock: services.clock),
            ),
            prepare: (tester) async {
              await _tap(tester, cell('Pick-up date'));
              // At 200%: the top of the one scroll, the summary line and
              // the time rails above the months.
              if (scale >= 2) await _toSheetTop(tester);
            },
          );
        });
      }

      // PM decision 118: the car dates and times sheet with both rules (a
      // pick-up in the past, a drop-off not after it): both over Done below
      // 150% text, from 150% the pick-up rule alone, whole, over the pinned
      // Done.
      for (final scale in const [1.0, 1.5, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('car dates and times sheet with both rules at '
            '${reader.tag}%', (tester) async {
          final services = await _services();
          final search =
              CarSearchController(
                  repository: services.cars,
                  clock: services.clock,
                )
                ..chooseDate(pickup: true, selection: DateTime(2027, 1, 7))
                ..chooseDate(pickup: false, selection: DateTime(2027, 1, 7))
                ..setTime(pickup: true, value: '07:00')
                ..setTime(pickup: false, value: '07:00');
          addTearDown(search.dispose);
          await _shoot(
            tester,
            name: 'car_dates_rules_${reader.tag}',
            device: device,
            reader: reader,
            services: services,
            home: (services) => _page(
              CarsPage(
                repository: services.cars,
                clock: services.clock,
                controller: search,
              ),
            ),
            prepare: (tester) async {
              await _tap(tester, cell('Pick-up date'));
              expect(
                find.descendant(
                  of: find.byKey(sheetFooterKey),
                  matching: find.byType(InlineNotice),
                ),
                findsNWidgets(scale >= 1.5 ? 1 : 2),
              );
            },
          );
        });
      }

      // F3 and F6: the flight dates (single-letter weekdays) and the
      // passengers sheet at 200%.
      testWidgets('flight dates sheet at 200%', (tester) async {
        await _shoot(
          tester,
          name: 'flight_dates_200',
          device: device,
          reader: const Reader(textScale: 2),
          home: (services) {
            final search =
                FlightSearchController(
                  repository: services.flights,
                  clock: services.clock,
                )..chooseDates(
                  depart: DateTime(2027, 2, 7),
                  returnDate: DateTime(2027, 2, 14),
                );
            addTearDown(search.dispose);
            return _page(
              FlightsPage(
                repository: services.flights,
                clock: services.clock,
                controller: search,
              ),
            );
          },
          prepare: (tester) => _tap(tester, cell('Return')),
        );
      });

      testWidgets('passengers sheet at 200%', (tester) async {
        await _shoot(
          tester,
          name: 'passengers_200',
          device: device,
          reader: const Reader(textScale: 2),
          home: (services) => _page(
            FlightsPage(repository: services.flights, clock: services.clock),
          ),
          prepare: (tester) => _tap(tester, flightSearch.party),
        );
      });

      // F5: One way / Round trip stacked as 14 radius rows.
      testWidgets('flights ticket at 200%', (tester) async {
        await _shoot(
          tester,
          name: 'flights_ticket_200',
          device: device,
          reader: const Reader(textScale: 2),
          home: (services) => _page(
            FlightsPage(repository: services.flights, clock: services.clock),
          ),
        );
      });

      // F4 and F6: the Explore header (brand row, display line, switch).
      for (final scale in const [1.75, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('explore header at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'explore_${reader.tag}',
            device: device,
            reader: reader,
            home: (services) => Scaffold(body: ExplorePage(services: services)),
          );
        });
      }

      testWidgets('Home with Cars selected at 200%', (tester) async {
        await _shoot(
          tester,
          name: 'explore_cars_200',
          device: device,
          reader: const Reader(textScale: 2),
          home: (services) => HomeShell(services: services),
          prepare: (tester) async {
            // All products remain in the Home row.
            await tester.tap(vertical('Cars'));
            await settle(tester);
          },
        );
      });

      // F5 and F16: the search stub capsules on the results.
      testWidgets('hotel results at 200%', (tester) async {
        final services = await _services();
        final search = HotelSearchController(
          repository: services.hotels,
          clock: services.clock,
        )..setDestination('Toronto');
        addTearDown(search.dispose);
        await search.search();
        await _shoot(
          tester,
          name: 'hotel_results_200',
          device: device,
          reader: const Reader(textScale: 2),
          services: services,
          home: (_) => _pushed(HotelResultsPage(search: search)),
        );
      });

      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('flight results at ${reader.tag}%', (tester) async {
          final services = await _services();
          final search = FlightSearchController(
            repository: services.flights,
            clock: services.clock,
          );
          addTearDown(search.dispose);
          await search.search();
          await _shoot(
            tester,
            name: 'flight_results_${reader.tag}',
            device: device,
            reader: reader,
            services: services,
            home: (_) => _pushed(FlightResultsPage(search: search)),
          );
        });
      }

      testWidgets('car results at 200%', (tester) async {
        final services = await _services();
        final search = CarSearchController(
          repository: services.cars,
          clock: () => carsNow,
        );
        addTearDown(search.dispose);
        await search.search();
        await _shoot(
          tester,
          name: 'car_results_200',
          device: device,
          reader: const Reader(textScale: 2),
          services: services,
          home: (_) => _pushed(CarResultsPage(search: search)),
        );
      });

      // F5: the sign-in sheet (R13: the outline switch pill under the primary).
      testWidgets('sign-in sheet at 200%', (tester) async {
        await _shoot(
          tester,
          name: 'sign_in_200',
          device: device,
          reader: const Reader(textScale: 2),
          home: (services) => _page(
            ListView(children: [TravelerSignIn(session: services.session)]),
          ),
          prepare: (tester) => openSignIn(tester),
        );
      });

      // F8: the price details sheet and the cancellation quote sheet.
      testWidgets('price details sheet at 200%', (tester) async {
        await _shoot(
          tester,
          name: 'price_details_200',
          device: device,
          reader: const Reader(textScale: 2),
          home: (_) => _opener(
            (context) => showPriceDetailsSheet(
              context,
              Builder(
                builder: (sheet) => PriceDetailsSheet(
                  rows: const [
                    LedgerRow('Per night', 'USD 243.00'),
                    LedgerRow('Base price', 'USD 430.00'),
                    LedgerRow('Taxes', 'USD 56.00'),
                  ],
                  total: const LedgerTotal(
                    'Stay total',
                    'USD 486.00',
                    caption: '2 nights · 1 guest',
                  ),
                  tier: const TierBlock(
                    'USD 25.00 fee until Fri, Feb 5, 2027 · 15:00 '
                    '(Toronto time)',
                    tier: TierTone.fee,
                  ),
                  stub: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    child: PriceStub(
                      lead: 'USD 486.00',
                      caption: '2 nights · Feb 6 – 8',
                      action: 'Review final quote',
                      inFlow: true,
                      sheetOpen: true,
                      onAction: () {},
                      onOpen: () => Navigator.of(sheet).pop(),
                    ),
                  ),
                ),
              ),
            ),
          ),
          prepare: (tester) => _tap(tester, find.text('Open')),
        );
      });

      testWidgets('cancellation quote sheet at 200%', (tester) async {
        final flow = CancellationFlow()..quoted(stayQuote());
        final gate = RetryGate();
        addTearDown(flow.dispose);
        addTearDown(gate.dispose);
        await _shoot(
          tester,
          name: 'cancellation_quote_200',
          device: device,
          reader: const Reader(textScale: 2),
          home: (_) => _opener(
            (context) => unawaited(
              Navigator.of(context, rootNavigator: true).push(
                cancellationSheetRoute(
                  context,
                  flow: flow,
                  trip: stayTrip(),
                  gate: gate,
                  onConfirm: () {},
                  onKeep: () {},
                  onReview: () {},
                ),
              ),
            ),
          ),
          prepare: (tester) => _tap(tester, find.text('Open')),
        );
      });

      // F6: the Account title and the sort sheet's "Recommended".
      testWidgets('Account signed in at 200%', (tester) async {
        await _shoot(
          tester,
          name: 'account_200',
          device: device,
          reader: const Reader(textScale: 2),
          services: await _services(signedIn: true),
          home: (services) => HomeShell(
            services: services,
            tabBarStyle: DjlTabBarStyle.floating,
          ),
          prepare: (tester) => _tap(tester, tab('Profile')),
        );
      });

      testWidgets('Account signed in at 100%', (tester) async {
        await _shoot(
          tester,
          name: 'account_100',
          device: device,
          reader: const Reader(textScale: 1),
          services: await _services(signedIn: true),
          home: (services) => HomeShell(
            services: services,
            tabBarStyle: DjlTabBarStyle.floating,
          ),
          prepare: (tester) => _tap(tester, tab('Profile')),
        );
      });

      testWidgets('Account signed out at 100%', (tester) async {
        await _shoot(
          tester,
          name: 'account_out_100',
          device: device,
          reader: const Reader(textScale: 1),
          home: (services) => HomeShell(
            services: services,
            tabBarStyle: DjlTabBarStyle.floating,
          ),
          prepare: (tester) => _tap(tester, tab('Profile')),
        );
      });

      testWidgets('sign-in sheet at 100%', (tester) async {
        await _shoot(
          tester,
          name: 'sign_in_100',
          device: device,
          reader: const Reader(textScale: 1),
          home: (services) => _page(
            ListView(children: [TravelerSignIn(session: services.session)]),
          ),
          prepare: (tester) => openSignIn(tester),
        );
      });

      testWidgets('car sort sheet at 200%', (tester) async {
        final services = await _services();
        final search = CarSearchController(
          repository: services.cars,
          clock: () => carsNow,
        );
        addTearDown(search.dispose);
        await _shoot(
          tester,
          name: 'car_sort_200',
          device: device,
          reader: const Reader(textScale: 2),
          services: services,
          home: (_) => _opener((context) => showCarSortSheet(context, search)),
          prepare: (tester) => _tap(tester, find.text('Open')),
        );
      });
    });
  }
}
