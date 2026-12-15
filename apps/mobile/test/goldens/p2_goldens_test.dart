// Flights goldens (P2, docs/design/mobile.md 6.8, 6.11, 6.15 and 7.2): the
// flight ticket, the airport picker, the dates and the passengers and cabin
// sheets, the results route in each state, fare detail, and a flight trip's
// booking details on the receipt, on iOS and Android at 100%, with the
// primary state of each screen at 150% or 200%. Rendered through the
// harness (the app's theme, Geist loaded, real shadows, the device's safe
// areas and status bar). Update with:
//   flutter test test/goldens/p2_goldens_test.dart --update-goldens
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/flights/data/flights_repository.dart';
import 'package:djl_travel/features/account/presentation/widgets/form_sheet_route.dart';
import 'package:djl_travel/features/flights/presentation/pages/airport_picker_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/fare_details_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_kind_view.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart'
    show TripSectionsState;
import 'package:djl_travel/ui/ui.dart' show DjlDocument, DjlSpace, SectionHead;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/flights/flight_fixtures.dart';
import '../features/trips/trip_fixtures.dart' show fareTrip;
import '../support/drivers/flight_search_driver.dart';
import '../support/fakes.dart';
import 'harness.dart';

DateTime _now() => DateTime(2027, 1, 7, 9);

/// The app as the harness draws a screen ([themed]: the app's own theme,
/// with its platform transitions and the Hugeicons on Material's back and
/// close buttons, PM decision 89), with the device's status bar over every
/// route, so a pushed screen (with its Back) reads as on the phone.
Widget _app(Device device, AppServices services, Widget home) => AppScope(
  services: services,
  child: themed(device, DeviceChrome(device: device, child: home)),
);

/// Renders [screen] on [device] with [reader], pushed over a blank page when
/// [pushed] (so it shows its Back), lets [prepare] move it to the state
/// under test, and compares it with `p2/<device>/<name>.png`. [after] runs
/// once the golden is taken (a Retry-After wait runs out there).
Future<void> _shoot(
  WidgetTester tester, {
  required String name,
  required Device device,
  required Widget Function() screen,
  Reader reader = const Reader(),
  bool pushed = false,
  bool sheet = false,
  double? heightPt,
  FlightsRepository? flights,
  Future<void> Function(WidgetTester tester)? prepare,
  Future<void> Function(WidgetTester tester)? after,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  final height = heightPt ?? device.logical.height;
  tester.view.physicalSize = Size(device.physical.width, height * device.ratio);
  final services = testServices(await testSession(), flights: flights);
  debugDisableShadows = false;
  try {
    final home = pushed ? const SizedBox.shrink() : screen();
    await tester.pumpWidget(_app(device, services, home));
    if (pushed) {
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              sheet
                  // As the router presents the picker (PM decisions 88 and
                  // 89): the iOS large-detent sheet, the Android full-screen
                  // dialog.
                  ? DjlFormSheetRoute<void>(builder: (_) => screen())
                  : MaterialPageRoute<void>(builder: (_) => screen()),
            ),
      );
    }
    await settle(tester);
    if (prepare != null) {
      await prepare(tester);
      await settle(tester);
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('p2/${device.name}/$name.png'),
    );
    await after?.call(tester);
  } finally {
    debugDisableShadows = true;
  }
}

/// A search on the golden clock (2027-01-07) whose repository answers with
/// [answer].
FlightSearchController _search(
  FakeFlightsRepository flights, {
  bool roundTrip = false,
}) {
  final search = FlightSearchController(repository: flights, clock: _now);
  if (roundTrip) {
    search.chooseDates(
      depart: DateTime(2027, 2, 7),
      returnDate: DateTime(2027, 2, 14),
    );
  }
  return search;
}

/// The ticket alone on the desk, under the status bar.
Widget _ticket(FlightSearchController search) => SafeArea(
  bottom: false,
  child: FlightsPage(
    repository: search.repository,
    clock: search.clock,
    controller: search,
  ),
);

Future<void> _pumpFor(WidgetTester tester, Duration duration) async {
  for (var left = duration; left > Duration.zero;) {
    final step = left > const Duration(seconds: 1)
        ? const Duration(seconds: 1)
        : left;
    await tester.pump(step);
    left -= step;
  }
}

void main() {
  for (final device in devices) {
    group(device.name, () {
      // The flight ticket.
      for (final scale in const [1.0, 1.5, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('ticket at ${reader.tag}%', (tester) async {
          final flights = FakeFlightsRepository();
          final search = _search(flights);
          addTearDown(search.dispose);
          await _shoot(
            tester,
            name: 'ticket_${reader.tag}',
            device: device,
            reader: reader,
            heightPt: switch (scale) {
              2.0 => 1500,
              1.5 => 1150,
              _ => null,
            },
            screen: () => _ticket(search),
          );
        });
      }

      testWidgets('ticket, round trip', (tester) async {
        final search = _search(FakeFlightsRepository(), roundTrip: true);
        addTearDown(search.dispose);
        await _shoot(
          tester,
          name: 'ticket_round_trip_100',
          device: device,
          screen: () => _ticket(search),
        );
      });

      testWidgets('ticket, the same airport twice refused', (tester) async {
        final flights = FakeFlightsRepository();
        final search = _search(flights)
          ..chooseAirport(outbound: false, code: 'YYZ');
        addTearDown(search.dispose);
        await _shoot(
          tester,
          name: 'ticket_invalid_100',
          device: device,
          screen: () => _ticket(search),
          prepare: (tester) => tester.tap(find.text('Search flights')),
        );
      });

      testWidgets('ticket, locked while it searches', (tester) async {
        final pending = Completer<List<Offer>>();
        final search = _search(FakeFlightsRepository((_) => pending.future));
        addTearDown(search.dispose);
        await _shoot(
          tester,
          name: 'ticket_searching_100',
          device: device,
          screen: () => _ticket(search),
          prepare: (tester) => tester.tap(find.text('Search flights')),
        );
      });

      testWidgets('ticket, Retry-After under Search', (tester) async {
        final search = _search(
          FakeFlightsRepository((_) async => throw rateLimited('12')),
        );
        addTearDown(search.dispose);
        await _shoot(
          tester,
          name: 'ticket_retry_after_100',
          device: device,
          screen: () => _ticket(search),
          prepare: (tester) => tester.tap(find.text('Search flights')),
          after: (tester) => _pumpFor(tester, const Duration(seconds: 13)),
        );
      });

      testWidgets('ticket, a lost connection', (tester) async {
        final search = _search(
          FakeFlightsRepository((_) async => throw offline),
        );
        addTearDown(search.dispose);
        await _shoot(
          tester,
          name: 'ticket_offline_100',
          device: device,
          screen: () => _ticket(search),
          prepare: (tester) => tester.tap(find.text('Search flights')),
        );
      });

      testWidgets('ticket, the next empty cell', (tester) async {
        final search = _search(FakeFlightsRepository())..destination = '';
        addTearDown(search.dispose);
        await _shoot(
          tester,
          name: 'ticket_next_100',
          device: device,
          screen: () => _ticket(search),
        );
      });

      // The airport picker.
      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('airport picker at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'airport_picker_${reader.tag}',
            device: device,
            reader: reader,
            pushed: true,
            sheet: true,
            screen: () => const AirportPickerPage(
              title: AirportPickerPage.arrivalTitle,
              airports: syntheticAirports,
              unavailable: (code: 'YYZ', reason: 'Your departure'),
            ),
          );
        });
      }

      testWidgets('airport picker, matches in bold', (tester) async {
        await _shoot(
          tester,
          name: 'airport_picker_match_100',
          device: device,
          pushed: true,
          sheet: true,
          screen: () => const AirportPickerPage(
            title: AirportPickerPage.departureTitle,
            airports: syntheticAirports,
            unavailable: (code: 'BZE', reason: 'Your arrival'),
          ),
          prepare: (tester) => tester.enterText(find.byType(TextField), 'new'),
        );
      });

      testWidgets('airport picker, no match', (tester) async {
        await _shoot(
          tester,
          name: 'airport_picker_no_match_100',
          device: device,
          pushed: true,
          sheet: true,
          screen: () => const AirportPickerPage(
            title: AirportPickerPage.departureTitle,
            airports: syntheticAirports,
          ),
          prepare: (tester) =>
              tester.enterText(find.byType(TextField), 'Atlantis'),
        );
      });

      // The dates and the passengers and cabin sheets.
      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('dates sheet at ${reader.tag}%', (tester) async {
          final search = _search(FakeFlightsRepository(), roundTrip: true);
          addTearDown(search.dispose);
          await _shoot(
            tester,
            name: 'dates_sheet_${reader.tag}',
            device: device,
            reader: reader,
            screen: () => _ticket(search),
            prepare: (tester) async {
              await tester.ensureVisible(flightSearch.cell('Return'));
              await tester.pump();
              await tester.tap(flightSearch.cell('Return'));
              await tester.pump();
            },
          );
        });

        testWidgets('passengers sheet at ${reader.tag}%', (tester) async {
          final search = _search(FakeFlightsRepository())
            ..setPassengers(2)
            ..setCabin('Premium Economy');
          addTearDown(search.dispose);
          await _shoot(
            tester,
            name: 'passengers_sheet_${reader.tag}',
            device: device,
            reader: reader,
            screen: () => _ticket(search),
            prepare: (tester) async {
              await tester.ensureVisible(flightSearch.party);
              await tester.pump();
              await tester.tap(flightSearch.party);
              await tester.pump();
            },
          );
        });
      }

      // Flight results.
      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('results at ${reader.tag}%', (tester) async {
          final flights = FakeFlightsRepository((_) async => oneWayFares);
          final search = _search(flights);
          addTearDown(search.dispose);
          await search.search();
          await _shoot(
            tester,
            name: 'results_${reader.tag}',
            device: device,
            reader: reader,
            pushed: true,
            screen: () => FlightResultsPage(search: search),
          );
        });
      }

      testWidgets('results, round trip', (tester) async {
        final flights = FakeFlightsRepository((_) async => [roundTripFare]);
        final search = _search(flights, roundTrip: true);
        addTearDown(search.dispose);
        await search.search();
        await _shoot(
          tester,
          name: 'results_round_trip_100',
          device: device,
          pushed: true,
          screen: () => FlightResultsPage(search: search),
        );
      });

      testWidgets('results, first search', (tester) async {
        final pending = Completer<List<Offer>>();
        final search = _search(FakeFlightsRepository((_) => pending.future));
        addTearDown(search.dispose);
        unawaited(search.search());
        await _shoot(
          tester,
          name: 'results_searching_100',
          device: device,
          pushed: true,
          screen: () => FlightResultsPage(search: search),
        );
      });

      testWidgets('results, updating', (tester) async {
        final flights = FakeFlightsRepository((_) async => oneWayFares);
        final search = _search(flights);
        addTearDown(search.dispose);
        await search.search();
        final pending = Completer<List<Offer>>();
        await _shoot(
          tester,
          name: 'results_updating_100',
          device: device,
          pushed: true,
          screen: () => FlightResultsPage(search: search),
          prepare: (tester) async {
            flights.handler = (_) => pending.future;
            search.toggleRefundable(true);
          },
        );
      });

      testWidgets('results, a failed re-search with Retry-After', (
        tester,
      ) async {
        final flights = FakeFlightsRepository((_) async => oneWayFares);
        final search = _search(flights);
        addTearDown(search.dispose);
        await search.search();
        await _shoot(
          tester,
          name: 'results_retry_after_100',
          device: device,
          pushed: true,
          screen: () => FlightResultsPage(search: search),
          prepare: (tester) async {
            flights.handler = (_) async => throw rateLimited('12');
            search.toggleRefundable(true);
          },
          after: (tester) => _pumpFor(tester, const Duration(seconds: 13)),
        );
      });

      testWidgets('results, the filter refused', (tester) async {
        final flights = FakeFlightsRepository((_) async => oneWayFares);
        final search = _search(flights);
        addTearDown(search.dispose);
        await search.search();
        await _shoot(
          tester,
          name: 'results_refused_100',
          device: device,
          pushed: true,
          screen: () => FlightResultsPage(search: search),
          prepare: (tester) async {
            flights.handler = (_) async => throw refused;
            search.toggleRefundable(true);
          },
        );
      });

      testWidgets('results, a new search offline', (tester) async {
        final flights = FakeFlightsRepository((_) async => oneWayFares);
        final search = _search(flights);
        addTearDown(search.dispose);
        await search.search();
        flights.handler = (_) async => throw offline;
        await search.search();
        await _shoot(
          tester,
          name: 'results_offline_100',
          device: device,
          pushed: true,
          screen: () => FlightResultsPage(search: search),
        );
      });

      testWidgets('results, empty', (tester) async {
        final search = _search(FakeFlightsRepository((_) async => const []));
        addTearDown(search.dispose);
        await search.search();
        await _shoot(
          tester,
          name: 'results_empty_100',
          device: device,
          pushed: true,
          screen: () => FlightResultsPage(search: search),
        );
      });

      // Fare detail.
      for (final scale in const [1.0, 1.5, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('fare detail at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'fare_detail_${reader.tag}',
            device: device,
            reader: reader,
            pushed: true,
            heightPt: switch (scale) {
              2.0 => 3000,
              1.5 => 2300,
              _ => null,
            },
            screen: () => FareDetailsPage(offer: directFare),
          );
        });
      }

      testWidgets('fare detail, round trip with a layover (full page)', (
        tester,
      ) async {
        await _shoot(
          tester,
          name: 'fare_detail_round_trip_full_100',
          device: device,
          pushed: true,
          heightPt: 2000,
          screen: () => FareDetailsPage(offer: roundTripFare),
        );
      });

      testWidgets('fare detail, unavailable', (tester) async {
        await _shoot(
          tester,
          name: 'fare_detail_unavailable_100',
          device: device,
          pushed: true,
          heightPt: 1400,
          screen: () => FareDetailsPage(
            offer: fare(
              id: 'flight-gone',
              carrier: 'Island Connector',
              cabin: 'Economy',
              baseMinor: 38800,
              taxMinor: 5900,
              capabilities: const [],
            ),
          ),
        );
      });

      testWidgets('fare detail, a late tier (full page)', (tester) async {
        await _shoot(
          tester,
          name: 'fare_detail_late_full_100',
          device: device,
          pushed: true,
          heightPt: 1500,
          screen: () => FareDetailsPage(
            offer: fare(
              id: 'flight-late',
              carrier: 'Coastal Airways',
              cabin: 'Economy',
              baseMinor: 42000,
              taxMinor: 6150,
              cancellation: const {
                'tier': 'late',
                'feeMinor': 12000,
                'deadlineAt': '2027-02-07T14:30:00.000Z',
              },
            ),
          ),
        );
      });

      // A flight trip's booking details on the receipt (mobile.md 6.11).
      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('trip sections at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'trip_sections_${reader.tag}',
            device: device,
            reader: reader,
            heightPt: scale == 2.0 ? 1700 : null,
            screen: () => const _TripSections(),
          );
        });
      }

      testWidgets('trip sections, cancelled', (tester) async {
        await _shoot(
          tester,
          name: 'trip_sections_cancelled_100',
          device: device,
          screen: () =>
              const _TripSections(state: TripSectionsState(cancelled: true)),
        );
      });
    });
  }
}

/// A round trip with a layover, as the receipt holds it: the overnight
/// outbound through MIA and the nonstop return.
final _roundTripTrip = () {
  final base = fareTrip();
  return Trip.fromJson({
    ...base.toJson(),
    'status': 'ticketed',
    'details': {
      ...base.details,
      'baggage': 'Cabin bag and one checked bag',
      'segments': roundTripFare.details['segments'],
    },
  });
}();

/// The flight kind's booking details in a receipt face under "Booking
/// details", as the receipt lays them out.
class _TripSections extends StatelessWidget {
  const _TripSections({this.state = TripSectionsState.live});

  final TripSectionsState state;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        DjlSpace.lg,
        DjlSpace.lg,
        DjlSpace.lg,
        DjlSpace.xxl,
      ),
      child: DjlDocument(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHead('Booking details'),
            const SizedBox(height: DjlSpace.xxs),
            ...const FlightKindView().tripSectionsFor(
              context,
              _roundTripTrip,
              state,
            ),
          ],
        ),
      ),
    ),
  );
}
