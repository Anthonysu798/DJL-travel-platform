// R10 lane M goldens (PM decision 134): the repriced notice under checkout's
// Final total with the CU03 previous total ("USD 360.00") and a six-digit
// one ("USD 360,000.00"), at 100% and at the largest size each device
// review used (iOS AX5 312%, Android 200%): "USD 360.00" is never split
// from its code. Then the receipt's "Booking details" heading at iOS AX5,
// as large as the labels under it, and the refund tracker while the
// booking's cancellation is pending. The integrate step renders them:
//   flutter test test/features/r10_m_goldens_test.dart --update-goldens
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/fakes.dart';
import 'checkout/checkout_fixtures.dart';
import 'trips/trip_fixtures.dart';

/// The previous totals the notice names, by tag.
const _previous = {'cu03': 36000, 'six_digit': 36000000};

/// The new totals the quote reads, by tag.
const _quoted = {'cu03': 37200, 'six_digit': 37200000};

List<Reader> _readers(Device device) => [
  const Reader(),
  Reader(textScale: device.ios ? 3.12 : 2.0),
];

Future<void> _repriced(
  WidgetTester tester, {
  required Device device,
  required Reader reader,
  required String tag,
}) async {
  final session = await testSession(signedInAs: 'traveler_A');
  final checkout = FakeCheckoutRepository(
    onQuote: (_) async => compStayQuote(totalMinor: _quoted[tag]!),
    cancellation: CancellationStatus.fromJson(compFeeTier),
  );
  await shootScreen(
    tester,
    path: 'r10m/${device.name}/checkout_repriced_${tag}_${reader.tag}.png',
    device: device,
    reader: reader,
    screen: AppScope(
      services: testServices(
        session,
        checkout: checkout,
        today: compNow,
        showDemoProfiles: false,
      ),
      child: CheckoutPage(
        session: session,
        repository: checkout,
        offer: compStay(totalMinor: _previous[tag]!),
      ),
    ),
    prepare: (tester) async {
      // The Final total and the notice under it at the top of the view.
      final total = find.descendant(
        of: find.byKey(const ValueKey('quote-document')),
        matching: find.byType(LedgerTotal),
      );
      await tester.ensureVisible(total);
      await tester.pump();
      final position = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(CheckoutPage),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      final top = tester.getTopLeft(total).dy;
      position.jumpTo(
        (position.pixels + top - 140).clamp(0, position.maxScrollExtent),
      );
      await tester.pump();
      expect(
        find.bySemanticsLabel(RegExp(r'^New quote\. The previous total was')),
        findsOneWidget,
      );
    },
  );
  // Ends the deadline watch before the test does.
  await tester.pumpWidget(const SizedBox());
}

Future<void> _receipt(
  WidgetTester tester, {
  required Device device,
  required Reader reader,
  required Trip trip,
  required String name,
  required Finder top,
}) async {
  final session = await testSession(signedInAs: 'traveler_A');
  final trips = FakeTripsRepository(onGet: (_) async => trip);
  final services = testServices(session, trips: trips);
  await shootScreen(
    tester,
    path: 'r10m/${device.name}/$name.png',
    device: device,
    reader: reader,
    // The receipt pushed over another screen, as the app opens it.
    screen: AppScope(
      services: services,
      child: Navigator(
        onGenerateInitialRoutes: (navigator, initialRoute) => [
          MaterialPageRoute<void>(
            builder: (_) => const ColoredBox(color: DjlColor.desk),
          ),
          MaterialPageRoute<void>(
            builder: (_) =>
                ReceiptPage(session: session, repository: trips, initial: trip),
          ),
        ],
      ),
    ),
    prepare: (tester) async {
      await tester.ensureVisible(top);
      await tester.pump();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      position.jumpTo(
        (position.pixels + tester.getTopLeft(top).dy - 140).clamp(
          0,
          position.maxScrollExtent,
        ),
      );
      await tester.pump();
    },
  );
}

void main() {
  for (final device in devices) {
    for (final reader in _readers(device)) {
      for (final tag in _previous.keys) {
        testWidgets('${device.name} ${reader.tag}%: the repriced notice with '
            'the $tag previous total keeps "USD" with its figure', (
          tester,
        ) async {
          await _repriced(tester, device: device, reader: reader, tag: tag);
        });
      }
    }

    final large = Reader(textScale: device.ios ? 3.12 : 2.0);
    testWidgets('${device.name} ${large.tag}%: the receipt\'s "Booking '
        'details" heading as large as its labels', (tester) async {
      await _receipt(
        tester,
        device: device,
        reader: large,
        trip: stayTrip(),
        name: 'receipt_booking_details_${large.tag}',
        top: find.text('Booking details'),
      );
    });

    testWidgets('${device.name} 100%: the refund tracker while the '
        'cancellation is pending', (tester) async {
      await _receipt(
        tester,
        device: device,
        reader: const Reader(),
        trip: stayTrip(status: 'cancellation_pending', refundStatus: 'pending'),
        name: 'receipt_cancellation_requested_100',
        top: find.byType(RefundTracker),
      );
    });
  }
}
