// Screen goldens for round R4, money and state (PM decisions 101, 103, 106
// and 111): the receipt's status header before and after a pending booking
// is confirmed, the refund tracker pending and settled, the booking
// reference shown whole, and the toast and snackbar set in Geist, on iOS and
// Android. Update with:
//   flutter test test/goldens/r4_money_goldens_test.dart --update-goldens
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/trips/trip_fixtures.dart';
import '../support/fakes.dart';
import 'harness.dart';

String _path(Device device, String name) => 'r4/money/${device.name}/$name.png';

/// The receipt pushed over another screen, as the app opens it, with the
/// trip read through [onGet].
Widget _receipt(AppServices services, Trip initial) => AppScope(
  services: services,
  child: Navigator(
    onGenerateInitialRoutes: (navigator, initialRoute) => [
      MaterialPageRoute<void>(
        builder: (_) => const ColoredBox(color: DjlColor.desk),
      ),
      MaterialPageRoute<void>(
        builder: (_) => ReceiptPage(
          session: services.session,
          repository: services.trips,
          initial: initial,
        ),
      ),
    ],
  ),
);

Future<Trip> Function(String) _thenRead(Trip first, Trip next) {
  var reads = 0;
  return (_) async => ++reads == 1 ? first : next;
}

Future<AppServices> _services(Future<Trip> Function(String) onGet) async =>
    testServices(
      await testSession(signedInAs: 'traveler_A'),
      trips: FakeTripsRepository(onGet: onGet),
    );

void main() {
  final pending = stayTrip(status: 'pending', paymentStatus: 'authorized');
  final confirmed = stayTrip();

  for (final device in devices) {
    group(device.name, () {
      // MF4: the status header from pending to confirmed keeps its height.
      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('receipt pending at ${reader.tag}%', (tester) async {
          final services = await _services((_) async => pending);
          await shootScreen(
            tester,
            path: _path(device, 'receipt_pending_${reader.tag}'),
            device: device,
            reader: reader,
            screen: _receipt(services, pending),
          );
        });

        testWidgets('receipt confirmed after pending at ${reader.tag}%', (
          tester,
        ) async {
          final services = await _services(_thenRead(pending, confirmed));
          await shootScreen(
            tester,
            path: _path(
              device,
              'receipt_confirmed_after_pending_${reader.tag}',
            ),
            device: device,
            reader: reader,
            screen: _receipt(services, pending),
            prepare: (tester) => tester.pump(const Duration(seconds: 4)),
          );
        });
      }

      // MF5: the tracker's pill row is reserved while the refund is
      // pending and filled once it settles.
      final refundPending = stayTrip(
        status: 'cancelled',
        refundStatus: 'pending',
        refundedMinor: 46100,
        cancellation: null,
      );
      final refundSettled = stayTrip(
        status: 'cancelled',
        refundStatus: 'settled',
        refundedMinor: 46100,
        cancellation: null,
        version: 2,
      );
      testWidgets('refund pending', (tester) async {
        final services = await _services((_) async => refundPending);
        await shootScreen(
          tester,
          path: _path(device, 'refund_pending'),
          device: device,
          screen: _receipt(services, refundPending),
          prepare: (tester) =>
              tester.drag(find.byType(Scrollable).last, const Offset(0, -460)),
        );
      });

      testWidgets('refund settled during the session', (tester) async {
        final services = await _services(
          _thenRead(refundPending, refundSettled),
        );
        await shootScreen(
          tester,
          path: _path(device, 'refund_settled'),
          device: device,
          screen: _receipt(services, refundPending),
          prepare: (tester) async {
            await tester.drag(
              find.byType(Scrollable).last,
              const Offset(0, -460),
            );
            await tester.pump(const Duration(seconds: 4));
          },
        );
      });

      // F15: the trip id whole, in the code role, up to 1.5x.
      final uuid = stayTrip(id: 'b96891c3-0e2a-4f7d-9c1b-5a6d7e8f9012');
      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('booking reference whole at ${reader.tag}%', (
          tester,
        ) async {
          final services = await _services((_) async => uuid);
          await shootScreen(
            tester,
            path: _path(device, 'reference_${reader.tag}'),
            device: device,
            reader: reader,
            screen: _receipt(services, uuid),
          );
        });
      }

      // F7: the toast (iOS) and snackbar (Android) set in Geist.
      testWidgets('saved toast', (tester) async {
        await shootScreen(
          tester,
          path: _path(device, device.ios ? 'toast' : 'snackbar'),
          device: device,
          screen: Builder(
            builder: (context) => Scaffold(
              backgroundColor: DjlColor.desk,
              body: Center(
                child: DjlPill(
                  'Save traveler details',
                  onPressed: () =>
                      showDjlToast(context, 'Traveler details saved.'),
                ),
              ),
            ),
          ),
          prepare: (tester) async {
            await tester.tap(find.text('Save traveler details'));
            await tester.pump();
          },
        );
        // Let the toast leave so no timer outlives the test.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      });
    });
  }
}
