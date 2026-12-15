// Car rental screen goldens (P3, docs/design/mobile.md 6.9): the Cars
// ticket, the counter picker, the dates and times sheet, the driver age
// sheet, the results with their Sort and Filters sheets, and the vehicle
// detail with its price details (free and late tiers), on iOS and Android,
// every listed state at 100% and each screen's primary state at 200% (the
// detail also at 130%, where its price stub stacks, and the ticket at
// 150%). The rental's receipt sections, live and cancelled (struck dates, a
// muted route), are shot on their own until the receipt passes the trip's
// state to them. Update with:
//   flutter test test/goldens/p3_goldens_test.dart --update-goldens
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart'
    show TripSectionsState;
import 'package:djl_travel/ui/documents.dart' show DjlDocument, SectionHead;
import 'package:djl_travel/ui/chips.dart' show ChipRow;
import 'package:djl_travel/ui/price_stub.dart';
import 'package:djl_travel/ui/theme.dart';
import 'package:djl_travel/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/cars/car_catalog.dart';
import '../support/drivers/car_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart' show carTrip;
import 'harness.dart';

typedef _Prepare = Future<void> Function(WidgetTester tester);

/// Renders the Cars ticket on [device] with [reader], lets [prepare] move
/// the app to the state under test (taps through the real screens), and
/// compares the whole screen with `p3/<device>/<name>.png`.
Future<void> _shoot(
  WidgetTester tester, {
  required String name,
  required Device device,
  Reader reader = const Reader(),
  FakeCarsRepository? cars,
  _Prepare? prepare,
  double? heightPt,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  final height = heightPt ?? device.logical.height;
  tester.view.physicalSize = Size(device.physical.width, height * device.ratio);
  final repository = cars ?? FakeCarsRepository((_) async => carCatalog);
  final services = testServices(
    await testSession(),
    cars: repository,
    today: carsNow,
  );
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          // The app's theme: platform transitions, Hugeicons on Material's
          // own back and close buttons.
          theme: travelAppTheme(platform: device.platform),
          onGenerateRoute: AppRouter.onGenerateRoute,
          onUnknownRoute: AppRouter.onUnknownRoute,
          // The status bar and home indicator over every route.
          builder: (context, child) => DjlReaderSettings(
            child: Material(
              type: MaterialType.transparency,
              child: DeviceChrome(device: device, child: child!),
            ),
          ),
          home: Scaffold(
            backgroundColor: DjlColor.paper,
            body: SafeArea(
              bottom: false,
              child: CarsPage(repository: repository, clock: services.clock),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    if (prepare != null) {
      await prepare(tester);
      await settle(tester);
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('p3/${device.name}/$name.png'),
    );
  } finally {
    debugDisableShadows = true;
    // Ends the screens (and any Retry-After countdown) before the test does.
    await tester.pumpWidget(const SizedBox());
  }
}

/// Shoots the rental's receipt sections ([CarKindView.tripSectionsFor]) for
/// [trip] in [state] on a white document under "Booking details", as the
/// receipt lays them out, and compares them with `p3/<device>/<name>.png`.
Future<void> _shootSections(
  WidgetTester tester, {
  required String name,
  required Device device,
  required Trip trip,
  required TripSectionsState state,
  Reader reader = const Reader(),
  double? heightPt,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  final height = heightPt ?? device.logical.height;
  tester.view.physicalSize = Size(device.physical.width, height * device.ratio);
  final services = testServices(await testSession(), today: carsNow);
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: themed(
          device,
          DeviceChrome(
            device: device,
            child: SafeArea(
              bottom: false,
              child: Builder(
                builder: (context) => ListView(
                  padding: const EdgeInsets.all(DjlSpace.document),
                  children: [
                    DjlDocument(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SectionHead('Booking details'),
                          const SizedBox(height: DjlSpace.xxs),
                          ...const CarKindView().tripSectionsFor(
                            context,
                            trip,
                            state,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('p3/${device.name}/$name.png'),
    );
  } finally {
    debugDisableShadows = true;
    await tester.pumpWidget(const SizedBox());
  }
}

Future<void> _search(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Search cars'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Search cars'));
  await tester.pumpAndSettle();
}

Future<void> _openDetail(WidgetTester tester) async {
  await _search(tester);
  // As a tap on the card does (the card can sit below the fold at large
  // text).
  unawaited(
    openCarDetails(tester.element(find.byType(CarResultsPage)), freeEconomy),
  );
  await tester.pumpAndSettle();
}

/// A search whose refundable=true re-search waits for ever (updating) or
/// fails with [failure].
FakeCarsRepository _refining({Object? failure}) =>
    FakeCarsRepository((request) {
      if (!request.refundable) return Future.value(carCatalog);
      if (failure != null) return Future.error(failure);
      return Completer<List<Offer>>().future;
    });

final _rateLimited = TravelFailure.fromResponse(429, {
  'error': {'code': 'RATE_LIMITED', 'message': 'x'},
}, retryAfter: '12');

void main() {
  for (final device in devices) {
    group(device.name, () {
      // The ticket.
      testWidgets('ticket', (tester) async {
        await _shoot(tester, name: 'ticket', device: device);
      });
      for (final scale in const [1.5, 2.0]) {
        testWidgets('ticket at ${(scale * 100).round()}%', (tester) async {
          await _shoot(
            tester,
            name: 'ticket_${(scale * 100).round()}',
            device: device,
            reader: Reader(textScale: scale),
            heightPt: scale > 1.5 ? 1500 : 1180,
          );
        });
      }
      testWidgets('ticket, one-way', (tester) async {
        await _shoot(
          tester,
          name: 'ticket_oneway',
          device: device,
          prepare: (tester) async {
            await tester.tap(find.text('Return to a different location'));
            await tester.pumpAndSettle();
          },
        );
      });
      testWidgets('ticket, invalid', (tester) async {
        await _shoot(
          tester,
          name: 'ticket_invalid',
          device: device,
          heightPt: 980,
          prepare: (tester) async {
            await carSearch.chooseDate(tester, 'Pick-up date', '01/07/2027');
            await carSearch.chooseTime(tester, 'Pick-up time', '07:00');
            await tester.tap(find.text('Search cars'));
            await tester.pumpAndSettle();
            await tester.drag(
              find.byType(Scrollable).first,
              const Offset(0, -200),
            );
            await tester.pumpAndSettle();
          },
        );
      });
      testWidgets('ticket, locked while searching', (tester) async {
        await _shoot(
          tester,
          name: 'ticket_locked',
          device: device,
          cars: FakeCarsRepository((_) => Completer<List<Offer>>().future),
          prepare: (tester) async {
            await tester.tap(find.text('Search cars'));
            await tester.pump();
          },
        );
      });
      testWidgets('ticket, Retry-After', (tester) async {
        await _shoot(
          tester,
          name: 'ticket_retry',
          device: device,
          heightPt: 980,
          cars: FakeCarsRepository((_) => Future.error(_rateLimited)),
          prepare: (tester) async {
            await tester.tap(find.text('Search cars'));
            await tester.pump();
            await tester.pump();
            await tester.drag(
              find.byType(Scrollable).first,
              const Offset(0, -200),
            );
            await tester.pump();
          },
        );
      });

      testWidgets('ticket, offline', (tester) async {
        await _shoot(
          tester,
          name: 'ticket_offline',
          device: device,
          heightPt: 980,
          cars: FakeCarsRepository(
            (_) =>
                Future.error(const TravelFailure('offline', uncertain: true)),
          ),
          prepare: (tester) async {
            await tester.tap(find.text('Search cars'));
            await tester.pumpAndSettle();
            await tester.drag(
              find.byType(Scrollable).first,
              const Offset(0, -200),
            );
            await tester.pumpAndSettle();
          },
        );
      });

      // The counter picker.
      for (final scale in const [1.0, 2.0]) {
        testWidgets('counter picker at ${(scale * 100).round()}%', (
          tester,
        ) async {
          await _shoot(
            tester,
            name: scale == 1 ? 'counter_picker' : 'counter_picker_200',
            device: device,
            reader: Reader(textScale: scale),
            prepare: (tester) async {
              await tester.tap(cell('Pick-up · YYZ'));
              await tester.pumpAndSettle();
            },
          );
        });
      }
      testWidgets('counter picker, no match', (tester) async {
        await _shoot(
          tester,
          name: 'counter_picker_nomatch',
          device: device,
          prepare: (tester) async {
            await tester.tap(cell('Pick-up · YYZ'));
            await tester.pumpAndSettle();
            await tester.enterText(find.byType(TextField), 'zzz');
            await tester.pumpAndSettle();
          },
        );
      });

      // The dates and times sheet and the driver age sheet.
      for (final scale in const [1.0, 2.0]) {
        final tag = scale == 1 ? '' : '_200';
        testWidgets('dates and times at ${(scale * 100).round()}%', (
          tester,
        ) async {
          await _shoot(
            tester,
            name: 'dates_sheet$tag',
            device: device,
            reader: Reader(textScale: scale),
            prepare: (tester) => carSearch.openDates(tester, 'Drop-off date'),
          );
        });
        testWidgets('driver age at ${(scale * 100).round()}%', (tester) async {
          await _shoot(
            tester,
            name: 'driver_age$tag',
            device: device,
            reader: Reader(textScale: scale),
            prepare: carSearch.openDriverAge,
          );
        });
      }

      // The results.
      for (final scale in const [1.0, 2.0]) {
        testWidgets('results at ${(scale * 100).round()}%', (tester) async {
          await _shoot(
            tester,
            name: scale == 1 ? 'results' : 'results_200',
            device: device,
            reader: Reader(textScale: scale),
            prepare: _search,
          );
        });
      }
      testWidgets('results, updating', (tester) async {
        await _shoot(
          tester,
          name: 'results_updating',
          device: device,
          cars: _refining(),
          prepare: (tester) async {
            await _search(tester);
            await tester.tap(chip('Free cancellation only'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));
          },
        );
      });
      testWidgets('results, failed re-search with Retry-After', (tester) async {
        await _shoot(
          tester,
          name: 'results_failure',
          device: device,
          cars: _refining(failure: _rateLimited),
          prepare: (tester) async {
            await _search(tester);
            await tester.tap(chip('Free cancellation only'));
            await tester.pump();
            await tester.pump();
          },
        );
      });
      testWidgets('results, re-search with the connection lost', (
        tester,
      ) async {
        await _shoot(
          tester,
          name: 'results_offline',
          device: device,
          cars: _refining(
            failure: const TravelFailure('offline', uncertain: true),
          ),
          prepare: (tester) async {
            await _search(tester);
            await tester.tap(chip('Free cancellation only'));
            await tester.pumpAndSettle();
          },
        );
      });
      testWidgets('results, no match', (tester) async {
        await _shoot(
          tester,
          name: 'results_empty',
          device: device,
          prepare: (tester) async {
            await _search(tester);
            await tester.tap(chip('Free cancellation only'));
            await tester.pumpAndSettle();
            await tester.tap(chip('Manual'));
            await tester.pumpAndSettle();
          },
        );
      });
      testWidgets('results, Sort sheet', (tester) async {
        await _shoot(
          tester,
          name: 'sort_sheet',
          device: device,
          prepare: (tester) async {
            await _search(tester);
            // Scroll the sideways chip row to its end (PM decision 108).
            await tester.drag(find.byType(ChipRow).last, const Offset(-600, 0));
            await tester.pumpAndSettle();
            await tester.tap(chip('Sort'));
            await tester.pumpAndSettle();
          },
        );
      });
      testWidgets('results, Filters sheet', (tester) async {
        await _shoot(
          tester,
          name: 'filters_sheet',
          device: device,
          prepare: (tester) async {
            await _search(tester);
            // Scroll the sideways chip row to its end (PM decision 108).
            await tester.drag(find.byType(ChipRow).last, const Offset(-600, 0));
            await tester.pumpAndSettle();
            await tester.tap(chip('Filters'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Harbour Car Hire').last);
            await tester.pumpAndSettle();
          },
        );
      });

      // The vehicle detail.
      for (final scale in const [1.0, 1.3, 2.0]) {
        final tag = scale == 1 ? '' : '_${(scale * 100).round()}';
        testWidgets('detail at ${(scale * 100).round()}%', (tester) async {
          await _shoot(
            tester,
            name: 'detail$tag',
            device: device,
            reader: Reader(textScale: scale),
            prepare: _openDetail,
          );
        });
      }
      testWidgets('detail, the whole page', (tester) async {
        await _shoot(
          tester,
          name: 'detail_full',
          device: device,
          heightPt: 2900,
          prepare: _openDetail,
        );
      });
      testWidgets('detail, late tier and one-way fees', (tester) async {
        // The one-way rental's prices (fees in the online total), inside
        // the late tier.
        final late = Offer.fromJson({
          ...oneWayYoungDriver.toJson(),
          'id': 'car-late-one-way',
          'details': {...oneWayYoungDriver.details, 'cancellation': lateTier}
            ..removeWhere((key, _) => key.startsWith('cancellationDeadline')),
        });
        await _shoot(
          tester,
          name: 'detail_late_full',
          device: device,
          heightPt: 3100,
          cars: FakeCarsRepository((_) async => [late]),
          prepare: (tester) async {
            await _search(tester);
            await tester.tap(find.text(late.title));
            await tester.pumpAndSettle();
          },
        );
      });
      testWidgets('detail, price details sheet in the late tier', (
        tester,
      ) async {
        await _shoot(
          tester,
          name: 'price_details_sheet_late',
          device: device,
          cars: FakeCarsRepository((_) async => [lateFeePremium]),
          prepare: (tester) async {
            await _search(tester);
            await tester.tap(find.text(lateFeePremium.title));
            await tester.pumpAndSettle();
            await tester.tap(
              find.descendant(
                of: find.byType(PriceStub),
                matching: find.text('USD 335.61'),
              ),
            );
            await tester.pumpAndSettle();
          },
        );
      });

      // The rental's receipt sections.
      testWidgets('receipt sections, confirmed', (tester) async {
        await _shootSections(
          tester,
          name: 'trip_sections',
          device: device,
          trip: carTrip(),
          state: TripSectionsState.live,
          heightPt: 1500,
        );
      });
      for (final scale in const [1.0, 2.0]) {
        testWidgets('receipt sections, cancelled, at '
            '${(scale * 100).round()}%', (tester) async {
          await _shootSections(
            tester,
            name: scale == 1
                ? 'trip_sections_cancelled'
                : 'trip_sections_cancelled_200',
            device: device,
            trip: carTrip(status: 'cancelled'),
            state: const TripSectionsState(cancelled: true),
            reader: Reader(textScale: scale),
            heightPt: scale == 1 ? null : 1700,
          );
        });
      }
      testWidgets('detail, price details sheet', (tester) async {
        await _shoot(
          tester,
          name: 'price_details_sheet',
          device: device,
          prepare: (tester) async {
            await _openDetail(tester);
            await tester.tap(
              find.descendant(
                of: find.byType(PriceStub),
                matching: find.text('USD 132.21'),
              ),
            );
            await tester.pumpAndSettle();
          },
        );
      });
    });
  }
}
