// Screen goldens for P5 (docs/design/mobile.md 6.11 to 6.13): My Trips, the
// trip receipt, the cancellation quote sheet and the refund tracker, on iOS
// and Android, with synthetic trips; every booking reference masked (PM
// decision 128 (2)). Update with:
//   flutter test test/goldens/p5_goldens_test.dart --update-goldens
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/trips/trip_fixtures.dart';
import '../support/fakes.dart';
import 'harness.dart';
import 'reference_mask.dart';

/// Renders [screen] full screen on [device] with [reader], lets [prepare]
/// move it to the state under test, and compares it with `p5/<device>/<name>`.
Future<void> _shoot(
  WidgetTester tester, {
  required String name,
  required Device device,
  required Widget Function(AppServices services) screen,
  Reader reader = const Reader(),
  TravelerSession? session,
  FakeTripsRepository? trips,
  double? heightPt,
  Future<void> Function(WidgetTester tester)? prepare,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  final height = heightPt ?? device.logical.height;
  tester.view.physicalSize = Size(device.physical.width, height * device.ratio);
  final services = testServices(
    session ?? await testSession(signedInAs: 'traveler_A'),
    trips: trips,
  );
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: themed(
          device,
          DeviceChrome(device: device, child: screen(services)),
        ),
      ),
    );
    await settle(tester);
    if (prepare != null) {
      await prepare(tester);
      await settle(tester);
    }
    // No booking reference shows (PM decision 128 (2)).
    await maskBookingReferences(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('p5/${device.name}/$name.png'),
    );
  } finally {
    debugDisableShadows = true;
  }
}

/// My Trips as the shell shows it: under the section bar, the capsule
/// floating over the list on both platforms.
Widget _myTrips(AppServices services, Device device) => Scaffold(
  backgroundColor: DjlColor.desk,
  extendBody: true,
  body: SafeArea(
    bottom: false,
    child: TripsPage(
      session: services.session,
      repository: services.trips,
      displayed: true,
      showDemoProfiles: services.showDemoProfiles,
      onExplore: () {},
    ),
  ),
  bottomNavigationBar: DjlTabBar(
    selected: DjlSection.trips,
    onSelected: (_) {},
    ground: DjlColor.desk,
    style: DjlTabBarStyle.floating,
  ),
);

/// The receipt pushed over another screen, as the app opens it, so its
/// navigation bar shows Back.
Widget _receipt(AppServices services, Trip trip) => Navigator(
  onGenerateInitialRoutes: (navigator, initialRoute) => [
    MaterialPageRoute<void>(
      builder: (_) => const ColoredBox(color: DjlColor.desk),
    ),
    MaterialPageRoute<void>(
      builder: (_) => ReceiptPage(
        session: services.session,
        repository: services.trips,
        initial: trip,
      ),
    ),
  ],
);

FakeTripsRepository _ledger({String? nextCursor}) => FakeTripsRepository(
  onList: (_) async => TripPage(items: ledgerTrips(), nextCursor: nextCursor),
);

FakeTripsRepository _reading(
  Trip trip, {
  Future<CancellationQuote> Function(String id)? onQuote,
  Future<Trip> Function(String id, String quoteId)? onCancel,
  Future<Trip> Function(String id)? onGet,
}) => FakeTripsRepository(
  onGet: onGet ?? (_) async => trip,
  onCancellationQuote: onQuote ?? (_) async => stayQuote(),
  onCancel: onCancel,
);

Future<void> _openQuote(WidgetTester tester) async {
  final review = find.text('Review cancellation');
  await tester.scrollUntilVisible(
    review,
    300,
    scrollable: find.byType(Scrollable).last,
  );
  await settle(tester);
  await tester.tap(review);
  await settle(tester);
}

void main() {
  for (final device in devices) {
    group(device.name, () {
      // My Trips (mobile.md 6.12).
      for (final scale in const [1.0, 1.5, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('My Trips ledger at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'my_trips_${reader.tag}',
            device: device,
            reader: reader,
            trips: _ledger(nextCursor: 'page-2'),
            screen: (services) => _myTrips(services, device),
          );
        });
      }

      // A trip the server sent without dates joins "Other bookings" with no
      // date gutter, and from 175% no dated line above it.
      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('My Trips other bookings at ${reader.tag}%', (
          tester,
        ) async {
          await _shoot(
            tester,
            name: 'my_trips_other_${reader.tag}',
            device: device,
            reader: reader,
            trips: FakeTripsRepository(
              onList: (_) async => TripPage(
                items: [stayTrip(), undatedStayTrip()],
                nextCursor: null,
              ),
            ),
            screen: (services) => _myTrips(services, device),
            // At 200% the undated stub sits below the fold: scroll to it.
            prepare: scale > 1
                ? (tester) => tester.drag(
                    find.byType(Scrollable).first,
                    const Offset(0, -600),
                  )
                : null,
          );
        });
      }

      testWidgets('My Trips first load', (tester) async {
        await _shoot(
          tester,
          name: 'my_trips_loading',
          device: device,
          trips: FakeTripsRepository(onList: (_) => pending<TripPage>()),
          screen: (services) => _myTrips(services, device),
        );
      });

      testWidgets('My Trips empty', (tester) async {
        await _shoot(
          tester,
          name: 'my_trips_empty',
          device: device,
          trips: FakeTripsRepository(),
          screen: (services) => _myTrips(services, device),
        );
      });

      testWidgets('My Trips signed out', (tester) async {
        await _shoot(
          tester,
          name: 'my_trips_signed_out',
          device: device,
          session: await testSession(),
          screen: (services) => _myTrips(services, device),
        );
      });

      testWidgets('My Trips error with Retry-After', (tester) async {
        var calls = 0;
        await _shoot(
          tester,
          name: 'my_trips_retry_after',
          device: device,
          trips: FakeTripsRepository(
            onList: (_) async {
              if (calls++ == 0) {
                return TripPage(items: ledgerTrips(), nextCursor: null);
              }
              throw const TravelFailure(
                'service_busy',
                status: 503,
                retryAfter: Duration(seconds: 12),
              );
            },
          ),
          screen: (services) => _myTrips(services, device),
          prepare: (tester) async {
            await tester.tap(
              device.ios
                  ? find.bySemanticsLabel('Refresh trips')
                  : find.byTooltip('Refresh trips'),
            );
          },
        );
      });

      testWidgets('My Trips pending purchase', (tester) async {
        final session = await sessionWithPendingPurchase();
        await _shoot(
          tester,
          name: 'my_trips_pending_purchase',
          device: device,
          session: session,
          trips: _ledger(),
          screen: (services) => _myTrips(services, device),
        );
      });

      // The receipt (mobile.md 6.11) and its states; from 150% Copy sits
      // under the booking reference.
      for (final scale in const [1.0, 1.5, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('receipt confirmed at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'receipt_${reader.tag}',
            device: device,
            reader: reader,
            trips: _reading(stayTrip()),
            screen: (services) => _receipt(services, stayTrip()),
          );
        });
      }

      final states = <String, Trip>{
        'receipt_pending': stayTrip(
          status: 'pending',
          paymentStatus: 'authorized',
        ),
        'receipt_held': stayTrip(status: 'held', paymentStatus: 'not_started'),
        'receipt_declined': stayTrip(
          status: 'declined',
          paymentStatus: 'not_started',
        ),
        'receipt_needs_attention': stayTrip(status: 'recovery_required'),
        'receipt_refund_pending': stayTrip(
          status: 'cancelled',
          refundStatus: 'pending',
          cancellation: null,
        ),
        'receipt_refund_settled': stayTrip(
          status: 'cancelled',
          paymentStatus: 'refunded',
          refundStatus: 'settled',
          refundedMinor: 46100,
          cancellation: null,
        ),
        'receipt_unsupported_kind': transferTrip(),
      };
      for (final MapEntry(key: name, value: trip) in states.entries) {
        testWidgets(name, (tester) async {
          await _shoot(
            tester,
            name: name,
            device: device,
            trips: _reading(trip),
            screen: (services) => _receipt(services, trip),
            prepare: name == 'receipt_refund_pending'
                ? (tester) => tester.drag(
                    find.byType(Scrollable).last,
                    const Offset(0, -420),
                  )
                : null,
          );
        });
      }

      testWidgets('receipt with an ended deadline', (tester) async {
        // The fee tier's deadline (15:00 Toronto time) has passed.
        final trip = stayTrip();
        await _shoot(
          tester,
          name: 'receipt_ended',
          device: device,
          trips: FakeTripsRepository(onGet: (_) async => trip),
          screen: (services) => AppScope(
            services: testServices(
              services.session,
              trips: services.trips,
              today: DateTime.utc(2027, 1, 7, 21).toLocal(),
            ),
            child: _receipt(services, trip),
          ),
          prepare: (tester) =>
              tester.drag(find.byType(Scrollable).last, const Offset(0, -520)),
        );
      });

      testWidgets('receipt booking help and a refusal', (tester) async {
        await _shoot(
          tester,
          name: 'receipt_help_refusal',
          device: device,
          trips: _reading(
            stayTrip(),
            onQuote: (_) async =>
                throw const TravelFailure('not_cancellable', status: 409),
          ),
          screen: (services) => _receipt(services, stayTrip()),
          prepare: (tester) async {
            await tester.drag(
              find.byType(Scrollable).last,
              const Offset(0, -600),
            );
            await settle(tester);
            await tester.tap(find.text('Review cancellation'));
            await settle(tester);
            await tester.tap(find.text('Booking help'));
            await settle(tester);
            await tester.drag(
              find.byType(Scrollable).last,
              const Offset(0, -600),
            );
          },
        );
      });

      testWidgets('receipt refresh failure', (tester) async {
        await _shoot(
          tester,
          name: 'receipt_offline',
          device: device,
          trips: FakeTripsRepository(
            onGet: (_) async =>
                throw const TravelFailure('offline', uncertain: true),
          ),
          screen: (services) => _receipt(services, stayTrip()),
        );
      });

      // The cancellation quote sheet (mobile.md 6.13).
      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('cancellation quote at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'cancellation_quote_${reader.tag}',
            device: device,
            reader: reader,
            trips: _reading(stayTrip()),
            screen: (services) => _receipt(services, stayTrip()),
            prepare: (tester) async {
              await _openQuote(tester);
            },
          );
        });
      }

      testWidgets('cancellation quote confirming', (tester) async {
        await _shoot(
          tester,
          name: 'cancellation_confirming',
          device: device,
          trips: _reading(stayTrip(), onCancel: (_, _) => pending<Trip>()),
          screen: (services) => _receipt(services, stayTrip()),
          prepare: (tester) async {
            await _openQuote(tester);
            await tester.tap(find.text('Confirm cancellation'));
          },
        );
      });

      testWidgets('cancellation quote expired while open', (tester) async {
        await _shoot(
          tester,
          name: 'cancellation_expired',
          device: device,
          trips: _reading(stayTrip()),
          screen: (services) => _receipt(services, stayTrip()),
          prepare: (tester) async {
            await _openQuote(tester);
            await tester.pump(const Duration(hours: 1));
          },
        );
      });

      testWidgets('cancellation confirm uncertain, Retry-After', (
        tester,
      ) async {
        await _shoot(
          tester,
          name: 'cancellation_uncertain',
          device: device,
          trips: _reading(
            stayTrip(),
            onCancel: (_, _) async => throw const TravelFailure(
              'service_busy',
              status: 503,
              uncertain: true,
              retryAfter: Duration(seconds: 20),
            ),
          ),
          screen: (services) => _receipt(services, stayTrip()),
          prepare: (tester) async {
            await _openQuote(tester);
            await tester.tap(find.text('Confirm cancellation'));
          },
        );
      });

      testWidgets('cancelled in place', (tester) async {
        // The server's record after the confirm: the receipt's 4-second
        // refresh (the refund is pending) reads it again, so the fake must
        // answer with it too, not with the confirmed trip it began with.
        var current = stayTrip();
        final cancelled = stayTrip(
          status: 'cancelled',
          refundStatus: 'pending',
          cancellation: null,
          version: 2,
        );
        await _shoot(
          tester,
          name: 'receipt_cancelled_in_place',
          device: device,
          trips: _reading(
            stayTrip(),
            onGet: (_) async => current,
            onCancel: (_, _) async => current = cancelled,
          ),
          screen: (services) => _receipt(services, stayTrip()),
          prepare: (tester) async {
            await _openQuote(tester);
            await tester.tap(find.text('Confirm cancellation'));
            await settle(tester);
            await tester.drag(
              find.byType(Scrollable).last,
              const Offset(0, 1200),
            );
          },
        );
      });
    });
  }

  // The spec's full-length renders (my_trips_ios_full, receipt_ios_full).
  testWidgets('ios: My Trips, full length', (tester) async {
    await _shoot(
      tester,
      name: 'my_trips_full',
      device: iPhone17Pro,
      heightPt: 1500,
      trips: _ledger(nextCursor: 'page-2'),
      screen: (services) => _myTrips(services, iPhone17Pro),
    );
  });

  testWidgets('ios: receipt, full length', (tester) async {
    await _shoot(
      tester,
      name: 'receipt_full',
      device: iPhone17Pro,
      heightPt: 1500,
      trips: _reading(stayTrip()),
      screen: (services) => _receipt(services, stayTrip()),
    );
  });
}
