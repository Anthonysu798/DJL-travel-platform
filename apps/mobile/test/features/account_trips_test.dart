import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/sign_in_driver.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';
import '../support/icons.dart';
import '../support/finders.dart' show keptText, statusPill;

void main() {
  void tallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
  }

  group('TripsPage', () {
    testWidgets('lists trips, pages with the cursor and opens a receipt', (
      tester,
    ) async {
      tallView(tester);
      final trips = FakeTripsRepository(
        onList: (cursor) async => cursor == null
            ? TripPage(
                items: [trip(id: 'first')],
                nextCursor: 'page-2',
              )
            : TripPage(
                items: [trip(id: 'second', kind: 'flight')],
                nextCursor: null,
              ),
      );
      final session = await testSession(signedInAs: 'traveler_A');
      final services = testServices(session, trips: trips);
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(
            body: TripsPage(
              session: session,
              repository: trips,
              displayed: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Synthetic Harbour Stay'), findsOneWidget);
      await tester.tap(find.text('Load more trips'));
      await tester.pumpAndSettle();
      expect(trips.cursors, [null, 'page-2']);
      expect(find.text('Synthetic trip'), findsOneWidget);
      expect(findTravelIcon(TravelIcons.flight), findsOneWidget);
      expect(findTravelIcon(TravelIcons.hotel), findsOneWidget);
      expect(find.text('Load more trips'), findsNothing);

      await tester.tap(find.text('Synthetic Harbour Stay'));
      await tester.pumpAndSettle();
      expect(find.text('Trip receipt'), findsOneWidget);
    });

    testWidgets('signed out shows sign-in instead of trips', (tester) async {
      final trips = FakeTripsRepository();
      final session = await testSession();
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, trips: trips),
          home: Scaffold(
            body: TripsPage(
              session: session,
              repository: trips,
              displayed: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(trips.cursors, isEmpty);
      await openSignIn(tester);
      expect(find.text('Sign in with email'), findsOneWidget);
    });
  });

  group('ReceiptPage', () {
    Future<FakeTripsRepository> pumpReceipt(
      WidgetTester tester,
      Trip initial, {
      FakeTripsRepository? trips,
    }) async {
      tallView(tester);
      final repository =
          trips ?? FakeTripsRepository(onGet: (_) async => initial);
      final session = await testSession(signedInAs: 'traveler_A');
      final AppServices services = testServices(session, trips: repository);
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: ReceiptPage(
            session: session,
            repository: repository,
            initial: initial,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return repository;
    }

    testWidgets('cancellation uses a quote, then the confirmed cancel', (
      tester,
    ) async {
      final trips = await pumpReceipt(tester, trip());
      await tester.tap(find.text('Review cancellation'));
      await tester.pumpAndSettle();
      expect(find.text('Cancellation quote'), findsOneWidget);
      expect(find.text('USD 25.00'), findsOneWidget);
      expect(find.text('USD 291.00'), findsOneWidget);
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pumpAndSettle();
      expect(trips.cancels, [('synthetic-trip', 'synthetic-cancel-quote')]);
      expect(statusPill('Booking cancelled'), findsOneWidget);
    });

    testWidgets('a denied cancellation shows the mapped message', (
      tester,
    ) async {
      final initial = trip();
      await pumpReceipt(
        tester,
        initial,
        trips: FakeTripsRepository(
          onGet: (_) async => initial,
          onCancellationQuote: (_) async =>
              throw const TravelFailure('not_cancellable', status: 409),
        ),
      );
      await tester.tap(find.text('Review cancellation'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This trip cannot be cancelled online. Check the booking terms.',
        ),
        findsOneWidget,
      );
      expect(find.text('Confirm cancellation'), findsNothing);
    });

    Trip hotelTrip({
      String status = 'confirmed',
      Map<String, dynamic>? cancellation,
      bool wallTime = true,
    }) {
      final base = trip(status: status);
      return Trip.fromJson({
        ...base.toJson(),
        'details': {
          ...base.details,
          // Synthetic hotel: check-in 2027-02-06, America/Belize (UTC-6).
          if (wallTime) ...{
            'cancellationDeadline': '2027-02-05T15:00:00',
            'cancellationTimeZone': 'America/Belize',
            'cancellationDeadlineAt': '2027-02-05T21:00:00.000Z',
          },
          'cancellation': ?cancellation,
        },
      });
    }

    const feeTier = {
      'tier': 'fee',
      'feeMinor': 2500,
      'deadlineAt': '2027-02-05T21:00:00.000Z',
    };

    testWidgets('tier fee shows the fee until the deadline in hotel time', (
      tester,
    ) async {
      await pumpReceipt(tester, hotelTrip(cancellation: feeTier));
      expect(find.text('Cancelling now'), findsOneWidget);
      expect(
        keptText('USD 25.00 fee until Fri, Feb 5, 2027 · 15:00 (Belize time)'),
        findsOneWidget,
      );
      expect(find.text('Cancel before'), findsNothing);
      expect(find.text('Review cancellation'), findsOneWidget);
    });

    testWidgets('a deadline the details do not carry is shown in the '
        'device zone, never as UTC', (tester) async {
      await pumpReceipt(
        tester,
        hotelTrip(cancellation: feeTier, wallTime: false),
      );
      final local = DateTime.parse('2027-02-05T21:00:00.000Z').toLocal();
      final clock =
          '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
      expect(
        keptText('USD 25.00 fee until ${humanDay(local)} · $clock'),
        findsOneWidget,
      );
      expect(find.textContaining('UTC'), findsNothing);
    });

    testWidgets('without a tier the booked deadline is shown while open', (
      tester,
    ) async {
      await pumpReceipt(tester, hotelTrip());
      expect(find.text('Cancel before'), findsOneWidget);
      expect(
        keptText('Fri, Feb 5, 2027 · 15:00 (Belize time)'),
        findsOneWidget,
      );
    });

    for (final status in ['pending', 'held']) {
      testWidgets('a $status booking hides the cancellation tier until it is '
          'confirmed', (tester) async {
        // The first read is still unconfirmed; the next poll confirms it.
        var reads = 0;
        final trips = FakeTripsRepository(
          onGet: (_) async => hotelTrip(
            status: ++reads == 1 ? status : 'confirmed',
            cancellation: feeTier,
          ),
        );
        await pumpReceipt(
          tester,
          hotelTrip(status: status, cancellation: feeTier),
          trips: trips,
        );
        expect(
          statusPill(
            status == 'held'
                ? 'Booking under review'
                : 'Booking confirmation pending',
          ),
          findsOneWidget,
        );
        expect(find.text('Cancelling now'), findsNothing);
        expect(find.text('Cancel before'), findsNothing);
        expect(find.textContaining('USD 25.00 fee'), findsNothing);
        expect(find.text('Review cancellation'), findsNothing);
        // Once the booking is confirmed the tier line appears.
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        expect(statusPill('Booking confirmed'), findsOneWidget);
        expect(find.text('Cancelling now'), findsOneWidget);
        expect(
          keptText(
            'USD 25.00 fee until Fri, Feb 5, 2027 · 15:00 (Belize time)',
          ),
          findsOneWidget,
        );
      });

      testWidgets('a $status booking without a tier hides Cancel before', (
        tester,
      ) async {
        await pumpReceipt(tester, hotelTrip(status: status));
        expect(find.text('Cancel before'), findsNothing);
      });
    }

    testWidgets('a cancelled booking no longer shows Cancel before', (
      tester,
    ) async {
      await pumpReceipt(tester, hotelTrip(status: 'cancelled'));
      expect(statusPill('Booking cancelled'), findsOneWidget);
      expect(find.text('Cancel before'), findsNothing);
      expect(find.text('Cancelling now'), findsNothing);
    });

    testWidgets('tier none hides the hotel cancel action', (tester) async {
      await pumpReceipt(
        tester,
        hotelTrip(cancellation: const {'tier': 'none'}),
      );
      expect(find.text('Not available online'), findsOneWidget);
      expect(find.text('Review cancellation'), findsNothing);
    });

    testWidgets('an unknown kind is not rendered as a flight or cancelled', (
      tester,
    ) async {
      final unknown = trip(kind: 'transfer');
      await pumpReceipt(tester, unknown);
      expect(
        find.textContaining('not available in this version'),
        findsOneWidget,
      );
      expect(find.text('Review cancellation'), findsNothing);
      expect(find.text('Passengers'), findsNothing);
      expect(
        tripStatus(trip(kind: 'transfer', status: 'pending')),
        'Booking confirmation pending',
      );
      expect(
        tripStatus(trip(kind: 'flight', status: 'pending')),
        'Ticket issuance pending',
      );
    });
  });
}
