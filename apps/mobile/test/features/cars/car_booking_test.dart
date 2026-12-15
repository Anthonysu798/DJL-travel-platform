import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_details.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/fixtures.dart';
import '../../support/icons.dart';
import '../trips/trip_fixtures.dart' show stayTrip;

/// The web's and the API's lead driver wording (PM decision 40): missing,
/// and refused (hidden characters, or over 80 characters).
const driverMissing =
    "Enter the lead driver's name as it appears on their licence.";
const driverInvalid =
    "Enter the lead driver's name as it appears on their licence (up to 80 characters).";

void main() {
  void tallView(WidgetTester tester, [Size size = const Size(420, 2600)]) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
  }

  group('car details', () {
    Future<void> pumpDetails(
      WidgetTester tester,
      Offer offer, {
      double textScale = 1,
    }) async {
      tallView(tester, Size(textScale > 1 ? 375 : 420, 5200));
      final services = testServices(await testSession());
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              // A car opens as the app opens it: the vehicle detail with
              // the price stub (mobile.md 6.9).
              child: offer.kind == 'car'
                  ? CarOfferDetails(offer: offer)
                  : OfferDetails(offer: offer),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('specs, inclusions, counter charges and the timeline', (
      tester,
    ) async {
      await pumpDetails(tester, carOffer);
      expect(find.text('Rental details'), findsOneWidget);
      expect(find.text('Economy'), findsOneWidget);
      for (final spec in ['4 seats', '1 bag', '4 doors', 'Automatic']) {
        expect(find.text(spec), findsWidgets, reason: spec);
      }
      expect(find.text("What's included"), findsOneWidget);
      expect(find.text('Unlimited mileage'), findsOneWidget);
      expect(find.text('Fuel policy: Full to full'), findsOneWidget);
      expect(find.text('Not included'), findsOneWidget);
      expect(
        find.text(
          'Protection products. Ask the rental company at the counter.',
        ),
        findsOneWidget,
      );
      expect(find.text('Deposit held at the counter'), findsOneWidget);
      expect(find.text('CAD 200.00'), findsOneWidget);
      expect(find.text('Rental, 3 days'), findsOneWidget);
      expect(find.text('Daily rate'), findsOneWidget);
      expect(find.text('USD 39.00'), findsOneWidget);
      expect(find.text('Rental total'), findsOneWidget);
      // The total once in the page body, and once in the price stub that
      // repeats it (PM decision 61, item 12).
      expect(inPage(find.text('USD 132.21')), findsOneWidget);
      expect(
        find.descendant(of: priceStub(), matching: find.text('USD 132.21')),
        findsOneWidget,
      );
      expect(find.text('Counter in the terminal'), findsOneWidget);
      expect(find.textContaining('inside the arrivals hall'), findsOneWidget);
      // Counter times are human, 24-hour and named by place.
      expect(find.text('Pick-up'), findsOneWidget);
      expect(
        keptText(
          'Toronto Pearson Airport (YYZ)\nSat, Feb 6, 2027 · 10:00 (Toronto time)',
        ),
        findsOneWidget,
      );
      expect(
        keptText(
          'Toronto Pearson Airport (YYZ)\nTue, Feb 9, 2027 · 10:00 (Toronto time)',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('America/'), findsNothing);
      expect(find.textContaining('2027-02'), findsNothing);
      expect(find.textContaining(r'$'), findsNothing);
      // Timeline, in order. This offer carries no server tier (an older
      // server), so the steps state the generic terms, not a dated promise.
      expect(find.text('Free cancellation'), findsOneWidget);
      expect(find.text('Until 24 hours before pick-up'), findsOneWidget);
      expect(find.textContaining('Fri, Feb 5'), findsNothing);
      expect(find.text('USD 15.00 fee'), findsOneWidget);
      expect(find.text('No refund'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Free cancellation')).dy,
        lessThan(tester.getTopLeft(find.text('USD 15.00 fee')).dy),
      );
      expect(findTravelIcon(TravelIcons.car), findsOneWidget);

      await tester.tap(find.text('Review final quote'));
      await tester.pumpAndSettle();
      expect(find.text('Checkout'), findsOneWidget);
    });

    testWidgets('a prepaid rate has one tier', (tester) async {
      await pumpDetails(tester, carOfferWith(refundable: false));
      expect(find.text('Prepaid rate'), findsOneWidget);
      expect(find.text('Nonrefundable once booked.'), findsOneWidget);
      expect(find.text('USD 15.00 fee'), findsNothing);
    });

    testWidgets('Price and terms labels the pre-tax price as rental and fees', (
      tester,
    ) async {
      // The server's offer baseMinor is the rental plus the online fees
      // (services/api kinds/car.mjs); details.baseMinor is the rental alone.
      final details = {
        ...carDetails(
          dropoff: 'YVR',
          driverAgeBand: '21_24',
          youngDriverFeeMinor: 7500,
          oneWayFeeMinor: 7500,
        ),
        // 13% on the rental and fees, as the API computes it.
        'taxMinor': 3471,
      };
      final offer = Offer.fromJson({
        ...carOfferWith(details: details).toJson(),
        'baseMinor': 11700 + 15000,
        'taxMinor': 3471,
        'totalMinor': 11700 + 15000 + 3471,
      });
      await pumpDetails(tester, offer);
      expect(find.text('Price before tax (rental and fees)'), findsOneWidget);
      expect(find.text('USD 267.00'), findsOneWidget);
      expect(find.text('Base price'), findsNothing);
      expect(find.text('Sales tax'), findsNothing);
      // The one "Price details" ledger keeps the rental-only price with the
      // fees beside it; no second "Paid online" ledger repeats the money
      // (PM decision 108), so each figure is shown once.
      expect(find.text('Rental, 3 days'), findsOneWidget);
      expect(find.text('USD 117.00'), findsOneWidget);
      expect(find.text('USD 75.00'), findsNWidgets(2));
      expect(find.text('Taxes'), findsOneWidget);
      expect(find.text('USD 34.71'), findsOneWidget);
      expect(find.text('Paid online'), findsNothing);
      expect(inPage(find.text('USD 301.71')), findsOneWidget);
      expect(
        find.descendant(of: priceStub(), matching: find.text('USD 301.71')),
        findsOneWidget,
      );
    });

    testWidgets('a hotel keeps the generic base price and taxes labels', (
      tester,
    ) async {
      await pumpDetails(tester, hotelOffer);
      expect(find.text('Base price'), findsOneWidget);
      expect(find.text('Taxes'), findsOneWidget);
      expect(find.text('Price before tax (rental and fees)'), findsNothing);
    });

    testWidgets('fees, limited mileage and a one-way drop-off zone', (
      tester,
    ) async {
      await pumpDetails(
        tester,
        carOfferWith(
          details: carDetails(
            dropoff: 'YVR',
            driverAgeBand: '21_24',
            youngDriverFeeMinor: 7500,
            oneWayFeeMinor: 7500,
            mileage: 'limited',
            counter: 'shuttle',
          ),
        ),
      );
      expect(find.text('Young driver fee'), findsOneWidget);
      expect(find.text('One-way fee'), findsOneWidget);
      // Drawn with the amount kept whole (PM decision 134 (3)).
      expect(keptText('Young driver fee USD 75.00'), findsOneWidget);
      expect(find.text('600 km included'), findsOneWidget);
      expect(find.text('Kilometres beyond the allowance'), findsOneWidget);
      expect(
        find.text('Each extra kilometre, paid at the counter'),
        findsOneWidget,
      );
      // Counter charges are in the counter currency, not the offer's.
      expect(find.text('CAD 0.35'), findsOneWidget);
      expect(find.text('USD 0.35'), findsNothing);
      expect(
        keptText(
          'Vancouver International Airport (YVR)\nTue, Feb 9, 2027 · 10:00 (Vancouver time)',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('America/'), findsNothing);
      expect(find.text('Free shuttle to the rental lot'), findsOneWidget);
    });

    /// Offer details as a 1.2.2 server sends them with the tier it computed
    /// for now. Past the free deadline the dated free-cancellation fields
    /// are omitted (the server never sends a passed deadline).
    Offer offerWithTier(Map<String, dynamic> cancellation) {
      final details = {...carDetails(), 'cancellation': cancellation};
      if (cancellation['tier'] != 'free') {
        details
          ..remove('cancellationDeadline')
          ..remove('cancellationTimeZone')
          ..remove('cancellationDeadlineAt');
      }
      return carOfferWith(details: details);
    }

    const freeTier = {
      'tier': 'free',
      'feeMinor': 0,
      'deadlineAt': '2027-02-05T15:00:00.000Z',
      'lateFeeMinor': 1500,
    };
    const lateTier = {
      'tier': 'late',
      'feeMinor': 1500,
      'deadlineAt': '2027-02-06T15:00:00.000Z',
      'lateFeeMinor': 1500,
    };

    testWidgets('tier free: free until the deadline in counter time', (
      tester,
    ) async {
      await pumpDetails(tester, offerWithTier(freeTier));
      expect(find.text('Free cancellation'), findsOneWidget);
      expect(
        keptText('Until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );
      expect(find.text('USD 15.00 fee'), findsOneWidget);
      expect(
        keptText(
          'From then until pick-up at Sat, Feb 6, 2027 · 10:00 (Toronto time)',
        ),
        findsOneWidget,
      );
      expect(find.text('Free cancellation has ended'), findsNothing);
    });

    testWidgets('tier late: free cancellation has ended and the fee applies '
        'until pick-up; no free-until step', (tester) async {
      await pumpDetails(tester, offerWithTier(lateTier));
      expect(find.text('Free cancellation has ended'), findsOneWidget);
      expect(find.text('Free cancellation'), findsNothing);
      expect(find.textContaining('Until '), findsNothing);
      expect(find.text('USD 15.00 fee'), findsOneWidget);
      expect(
        keptText(
          'Cancelling now, until pick-up at Sat, Feb 6, 2027 · 10:00 (Toronto time)',
        ),
        findsOneWidget,
      );
      expect(find.text('No refund'), findsOneWidget);
      // The tier line is not repeated under Price and terms.
      expect(find.text('Cancellation'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Free cancellation has ended')).dy,
        lessThan(tester.getTopLeft(find.text('USD 15.00 fee')).dy),
      );
    });

    testWidgets('tier late with a free deadline the server still sent shows '
        'no free-until step either', (tester) async {
      // Even if an older field lingers, the tier decides what is shown.
      await pumpDetails(
        tester,
        carOfferWith(details: {...carDetails(), 'cancellation': lateTier}),
      );
      expect(find.text('Free cancellation has ended'), findsOneWidget);
      expect(find.textContaining('Fri, Feb 5, 2027'), findsNothing);
    });

    testWidgets('tier none: the free window has ended, no refund', (
      tester,
    ) async {
      await pumpDetails(
        tester,
        offerWithTier(const {'tier': 'none', 'lateFeeMinor': 1500}),
      );
      expect(find.text('Free cancellation has ended'), findsOneWidget);
      expect(find.text('Cancellation is no longer available.'), findsOneWidget);
      expect(find.text('Free cancellation'), findsNothing);
    });

    testWidgets('a malformed tier keeps the rental and shows generic terms', (
      tester,
    ) async {
      await pumpDetails(
        tester,
        carOfferWith(
          details: {
            ...carDetails(),
            'cancellation': {'tier': 9},
          },
        ),
      );
      expect(find.text('Deposit held at the counter'), findsOneWidget);
      expect(find.text('Until 24 hours before pick-up'), findsOneWidget);
      expect(
        find.textContaining('not available in this version'),
        findsNothing,
      );
    });

    testWidgets('a prepaid rate stays one tier whatever the server tier', (
      tester,
    ) async {
      final prepaid = carOfferWith(
        refundable: false,
        details: {
          ...carDetails(refundable: false),
          'cancellation': {'tier': 'none'},
        },
      );
      await pumpDetails(tester, prepaid);
      expect(find.text('Prepaid rate'), findsOneWidget);
      expect(find.text('Free cancellation has ended'), findsNothing);
    });

    testWidgets('late tier details lay out at 200% text', (tester) async {
      await pumpDetails(tester, offerWithTier(lateTier), textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Review final quote'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('malformed car details fail closed', (tester) async {
      await pumpDetails(tester, carOfferWith(details: const {'pickup': 'YYZ'}));
      expect(
        find.textContaining('not available in this version'),
        findsOneWidget,
      );
      expect(find.text('Deposit held at the counter'), findsNothing);
    });

    testWidgets('details lay out at 200% text without overflow', (
      tester,
    ) async {
      await pumpDetails(tester, carOffer, textScale: 2);
      expect(tester.takeException(), isNull);
      // Scroll the whole screen so every section lays out at 200%.
      await tester.scrollUntilVisible(
        find.text('Review final quote'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Review final quote'), findsOneWidget);
    });
  });

  group('car checkout', () {
    late FakeTransport transport;
    late TravelerSession session;

    /// What the receipt's refresh returns: the trip the API last booked.
    Trip? booked;

    /// Answers POST /v1/bookings with [trip] and records it for the receipt.
    void book(Trip trip, [void Function(Map<String, dynamic>? body)? seen]) {
      transport.on('POST', '/v1/bookings', (request) {
        seen?.call(request.body);
        booked = trip;
        return trip.toJson();
      });
    }

    Future<AppServices> setUp(
      WidgetTester tester, {
      Offer? offer,
      FakeCheckoutRepository? checkout,
    }) async {
      tallView(tester);
      booked = null;
      transport = FakeTransport();
      session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      final services = testServices(
        session,
        checkout:
            checkout ?? FakeCheckoutRepository(onQuote: (_) async => carQuote),
        trips: FakeTripsRepository(onGet: (_) async => booked ?? carTrip()),
      );
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: CheckoutPage(
            session: session,
            repository: services.checkout,
            offer: offer ?? carOffer,
            showDemoProfiles: services.showDemoProfiles,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return services;
    }

    Finder nameField() => field('Lead driver name');
    Finder payButton() => action('Pay USD 132.21', kind: ActionKind.primary);

    Future<void> pay(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('checkout-consent')));
      await tester.pump();
      await tester.tap(payButton());
      await tester.pumpAndSettle();
    }

    testWidgets('shows the rental summary and what is paid at the counter', (
      tester,
    ) async {
      await setUp(tester);
      expect(find.text('Final total'), findsOneWidget);
      expect(find.text('Pick-up'), findsOneWidget);
      expect(
        keptText(
          'Toronto Pearson Airport\nSat, Feb 6, 2027 · 10:00 (Toronto time)',
        ),
        findsOneWidget,
      );
      // PM decision 13: the quote expiry reads like a deadline, in the
      // pick-up counter's place (15:15Z is 10:15 in Toronto), never "(UTC)".
      expect(
        stampValue('Thu, Jan 7, 2027 · 10:15 (Toronto time)'),
        findsOneWidget,
      );
      expect(find.textContaining('UTC'), findsNothing);
      // This quote carries no server tier: only its terms, no dated line.
      expect(find.text('Cancellation'), findsNothing);
      expect(find.text('Deposit held at the counter'), findsOneWidget);
      expect(find.text('Lead driver'), findsOneWidget);
      expect(find.text("As written on the driver's licence"), findsOneWidget);
      expect(find.text('Contact email (optional)'), findsOneWidget);
    });

    testWidgets('the quote\'s free tier is shown with its counter-time '
        'deadline', (tester) async {
      await setUp(
        tester,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async => carQuote,
          cancellation: const CancellationStatus(
            tier: 'free',
            feeMinor: 0,
            deadlineAt: '2027-02-05T15:00:00.000Z',
            lateFeeMinor: 1500,
          ),
        ),
      );
      expect(find.text('Cancellation'), findsOneWidget);
      expect(
        keptText('Free until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );
      expect(find.text('Free cancellation has ended.'), findsNothing);
    });

    testWidgets('the quote\'s late tier: free cancellation has ended and '
        'the fee runs until pick-up', (tester) async {
      await setUp(
        tester,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async => carQuote,
          cancellation: const CancellationStatus(
            tier: 'late',
            feeMinor: 1500,
            deadlineAt: '2027-02-06T15:00:00.000Z',
            lateFeeMinor: 1500,
          ),
        ),
      );
      expect(
        keptText(
          'USD 15.00 fee until pick-up at Sat, Feb 6, 2027 · 10:00 (Toronto time)',
        ),
        findsOneWidget,
      );
      expect(find.text('Free cancellation has ended.'), findsOneWidget);
      expect(find.textContaining('Free until'), findsNothing);
    });

    testWidgets('the lead driver name is required before payment', (
      tester,
    ) async {
      await setUp(tester);
      var purchases = 0;
      transport.on('POST', '/v1/bookings', (_) {
        purchases++;
        return carTrip().toJson();
      });
      await pay(tester);
      expect(find.text(driverMissing), findsOneWidget);
      expect(find.text(driverInvalid), findsNothing);
      expect(purchases, 0);
      final field = tester.widget<TextField>(nameField());
      expect(field.focusNode!.hasFocus, isTrue);

      await tester.enterText(nameField(), 'Line\u0000Break');
      // The previous message leaves in 120 ms (mobile.md 4.6).
      await tester.pumpAndSettle();
      expect(find.text(driverInvalid), findsOneWidget);
      expect(find.text(driverMissing), findsNothing);
      expect(
        find.text('Remove line breaks and hidden characters from the name.'),
        findsNothing,
      );

      // A valid name clears the message.
      await tester.enterText(nameField(), 'Alex Driver');
      await tester.pumpAndSettle();
      expect(find.text(driverInvalid), findsNothing);
    });

    testWidgets('the name is limited to 80 characters', (tester) async {
      await setUp(tester);
      await tester.enterText(nameField(), 'A' * 100);
      await tester.pump();
      expect(tester.widget<TextField>(nameField()).controller!.text.length, 80);
    });

    testWidgets('a valid purchase sends the driver and opens the receipt', (
      tester,
    ) async {
      await setUp(tester);
      Map<String, dynamic>? sent;
      book(carTrip(), (body) => sent = body);
      await tester.enterText(nameField(), '  Synthetic Driver ');
      await tester.enterText(
        field('Contact email (optional)'),
        'driver@example.com',
      );
      await pay(tester);
      expect(sent, {
        'quoteId': 'synthetic-car-quote',
        'paymentToken': 'tok_mock_success',
        'acceptedTotalMinor': 13221,
        'passengerName': 'Synthetic Driver',
        'contactEmail': 'driver@example.com',
      });
      expect(find.text('Trip receipt'), findsOneWidget);
      expect(statusPill('Booking confirmed'), findsOneWidget);
      expect(find.text('Lead driver'), findsOneWidget);
      expect(find.text('Synthetic Driver'), findsOneWidget);
    });

    testWidgets('reprice: a new total is shown and needs fresh consent', (
      tester,
    ) async {
      await setUp(
        tester,
        offer: carOfferWith(id: 'car-reprice'),
        checkout: FakeCheckoutRepository(
          onQuote: (_) async => const Quote(
            id: 'repriced',
            offerId: 'car-reprice',
            currency: 'USD',
            totalMinor: 14500,
            expiresAt: '2027-01-07T14:00:45Z',
            terms: 'Synthetic rental terms.',
          ),
        ),
      );
      expect(
        find.text('New quote. The previous total was USD 132.21.'),
        findsOneWidget,
      );
      final pay = action('Pay USD 145.00', kind: ActionKind.primary);
      expect(tester.widget<FilledButton>(pay).onPressed, isNull);
    });

    testWidgets('reprice then expiry asks for a fresh quote', (tester) async {
      await setUp(tester);
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw const TravelFailure('quote_expired', status: 409),
      );
      await tester.enterText(nameField(), 'Synthetic Driver');
      await pay(tester);
      expect(
        find.text(
          'This offer expired. Request a fresh quote or choose another offer.',
        ),
        findsOneWidget,
      );
      expect(find.text('Request fresh quote'), findsOneWidget);
    });

    testWidgets('sold out: the vehicle class message and the way back', (
      tester,
    ) async {
      await setUp(
        tester,
        offer: carOfferWith(id: 'car-sold-out'),
        checkout: FakeCheckoutRepository(
          onQuote: (_) async => throw TravelFailure.fromResponse(409, {
            'error': {
              'code': 'SOLD_OUT',
              'message': 'This vehicle class is no longer available.',
            },
          }),
        ),
      );
      expect(
        find.text('This vehicle class is no longer available.'),
        findsOneWidget,
      );
      expect(find.text('Back to car search'), findsOneWidget);
      expect(find.textContaining('Pay'), findsNothing);
    });

    testWidgets('timeout: an uncertain purchase is retried as the same one', (
      tester,
    ) async {
      await setUp(tester, offer: carOfferWith(id: 'car-timeout'));
      final keys = <String?>[];
      var attempt = 0;
      transport.on('POST', '/v1/bookings', (request) {
        keys.add(request.headers['Idempotency-Key']);
        attempt++;
        if (attempt == 1) {
          throw const TravelFailure('offline', uncertain: true);
        }
        booked = carTrip(status: 'pending');
        return booked!.toJson();
      });
      await tester.enterText(nameField(), 'Synthetic Driver');
      await pay(tester);
      expect(
        find.text(
          'Payment confirmation is pending. Retry to check the same purchase.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry same purchase'));
      await tester.pump();
      await tester.pump();
      expect(keys, hasLength(2));
      expect(keys.toSet(), hasLength(1));
      expect(statusPill('Rental confirmation pending'), findsOneWidget);
    });

    testWidgets('unavailable supplier: the booking is declined, nothing kept', (
      tester,
    ) async {
      await setUp(tester, offer: carOfferWith(id: 'car-unavailable'));
      final declined = Trip.fromJson({
        ...carTrip(status: 'declined').toJson(),
        'paymentStatus': 'voided',
      });
      book(declined);
      await tester.enterText(nameField(), 'Synthetic Driver');
      await pay(tester);
      expect(statusPill('Booking declined'), findsOneWidget);
      expect(find.text('Authorization released'), findsOneWidget);
      expect(find.text('Review cancellation'), findsNothing);
    });

    testWidgets('risk hold: the booking is under review', (tester) async {
      await setUp(tester, offer: carOfferWith(id: 'car-risk-hold'));
      final held = carTrip(status: 'held');
      book(held);
      await tester.enterText(nameField(), 'Synthetic Driver');
      await pay(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Booking under review'), findsOneWidget);
      expect(find.text('Review cancellation'), findsNothing);
    });
  });

  group('car trip', () {
    Future<FakeTripsRepository> pumpReceipt(
      WidgetTester tester,
      Trip initial, {
      FakeTripsRepository? trips,
    }) async {
      tallView(tester);
      final repository =
          trips ?? FakeTripsRepository(onGet: (_) async => initial);
      final session = await testSession(signedInAs: 'traveler_A');
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, trips: repository),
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

    CancellationQuote quote(int fee) => CancellationQuote(
      id: 'synthetic-cancel-quote',
      tripId: 'synthetic-car-trip',
      feeMinor: fee,
      refundMinor: 13221 - fee,
      currency: 'USD',
      expiresAt: '2027-01-07T14:15:00Z',
      // Pickup 2027-02-06 10:00 America/Toronto (EST, UTC-5) is 15:00Z; free
      // cancellation ends 24 hours earlier, the late tier at pickup.
      tier: fee == 0 ? 'free' : 'late',
      deadlineAt: fee == 0
          ? '2027-02-05T15:00:00.000Z'
          : '2027-02-06T15:00:00.000Z',
      lateFeeMinor: 1500,
    );

    testWidgets('the receipt shows the rental, driver and timeline', (
      tester,
    ) async {
      await pumpReceipt(tester, carTrip());
      expect(statusPill('Booking confirmed'), findsOneWidget);
      expect(find.text('Lead driver'), findsOneWidget);
      expect(find.text('Synthetic Driver'), findsOneWidget);
      expect(find.text('Vehicle'), findsOneWidget);
      expect(find.text('Rental company'), findsOneWidget);
      expect(find.text('Driver aged 25 to 69'), findsOneWidget);
      expect(
        find.text(
          'Return the car with a full tank at the drop-off location and local time shown above.',
        ),
        findsOneWidget,
      );
      expect(find.text('Deposit held at the counter'), findsOneWidget);
      expect(find.text('Free cancellation'), findsOneWidget);
      expect(find.text('Review cancellation'), findsOneWidget);
    });

    testWidgets('a cancelled rental has no return task', (tester) async {
      await pumpReceipt(tester, carTrip(status: 'cancelled'));
      expect(
        find.textContaining('Return the car with a full tank'),
        findsNothing,
      );
    });

    testWidgets('the fee tier and fee are shown before confirming', (
      tester,
    ) async {
      final trips = await pumpReceipt(
        tester,
        carTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => carTrip(),
          onCancellationQuote: (_) async => quote(0),
          onCancel: (_, _) async => carTrip(status: 'cancelled', version: 2),
        ),
      );
      await tester.tap(find.text('Review cancellation'));
      await tester.pumpAndSettle();
      expect(find.text('Fee tier'), findsOneWidget);
      expect(find.text('Free cancellation'), findsWidgets);
      expect(find.text('USD 0.00'), findsOneWidget);
      expect(find.text('USD 132.21'), findsWidgets);
      expect(trips.cancels, isEmpty);
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pumpAndSettle();
      expect(trips.cancels, [('synthetic-car-trip', 'synthetic-cancel-quote')]);
      expect(statusPill('Booking cancelled'), findsOneWidget);
    });

    testWidgets('inside 24 hours the late tier and its fee are shown', (
      tester,
    ) async {
      final trips = await pumpReceipt(
        tester,
        carTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => carTrip(),
          onCancellationQuote: (_) async => quote(1500),
        ),
      );
      await tester.tap(find.text('Review cancellation'));
      await tester.pumpAndSettle();
      expect(
        find.text('Late cancellation, within 24 hours of pick-up'),
        findsOneWidget,
      );
      expect(find.text('USD 15.00'), findsOneWidget);
      expect(find.text('USD 117.21'), findsOneWidget);
      await tester.tap(find.text('Keep booking'));
      await tester.pumpAndSettle();
      expect(find.text('Fee tier'), findsNothing);
      expect(trips.cancels, isEmpty);
    });

    testWidgets('refund outage: the cancellation shows a pending refund', (
      tester,
    ) async {
      await pumpReceipt(
        tester,
        carTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => carTrip(),
          onCancellationQuote: (_) async => quote(0),
          onCancel: (_, _) async =>
              carTrip(status: 'cancelled', version: 2, refundStatus: 'pending'),
        ),
      );
      await tester.tap(find.text('Review cancellation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pump();
      await tester.pump();
      expect(statusPill('Booking cancelled'), findsOneWidget);
      expect(find.text('Refund pending'), findsOneWidget);
      // A closed rental no longer shows the cancellation tiers.
      expect(find.text('USD 15.00 fee'), findsNothing);
    });

    testWidgets('a refunded payment is labelled, not left awaiting update', (
      tester,
    ) async {
      final refunded = Trip.fromJson({
        ...carTrip(status: 'cancelled', refundStatus: 'settled').toJson(),
        'paymentStatus': 'refunded',
        'refundedMinor': 13221,
      });
      await pumpReceipt(tester, refunded);
      expect(find.text('Refunded'), findsNWidgets(2));
      expect(find.text('Awaiting update'), findsNothing);
      expect(statusPill('Refund settled'), findsOneWidget);
    });

    testWidgets('a prepaid rental cannot be cancelled online', (tester) async {
      await pumpReceipt(tester, carTrip(refundable: false));
      expect(find.text('Prepaid rate'), findsOneWidget);
      expect(find.text('Review cancellation'), findsNothing);
    });

    Trip withTier(
      Map<String, dynamic> cancellation, {
      String status = 'confirmed',
    }) {
      final base = carTrip(status: status);
      return Trip.fromJson({
        ...base.toJson(),
        'details': {...base.details, 'cancellation': cancellation},
      });
    }

    testWidgets('tier free: free until the deadline in pickup time', (
      tester,
    ) async {
      await pumpReceipt(
        tester,
        withTier({
          'tier': 'free',
          'feeMinor': 0,
          'deadlineAt': '2027-02-05T15:00:00.000Z',
          'lateFeeMinor': 1500,
        }),
      );
      expect(find.text('Cancelling now'), findsOneWidget);
      expect(
        keptText('Free until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );
      // The tier in force replaces the booked deadline line.
      expect(find.text('Cancel before'), findsNothing);
      expect(find.text('Review cancellation'), findsOneWidget);
    });

    testWidgets('tier late: the late fee until pickup, not the past deadline', (
      tester,
    ) async {
      await pumpReceipt(
        tester,
        withTier({
          'tier': 'late',
          'feeMinor': 1500,
          'deadlineAt': '2027-02-06T15:00:00.000Z',
          'lateFeeMinor': 1500,
        }),
      );
      expect(
        keptText(
          'USD 15.00 late fee until pick-up at Sat, Feb 6, 2027 · 10:00 (Toronto time)',
        ),
        findsOneWidget,
      );
      expect(
        find.text('The free cancellation window has ended.'),
        findsOneWidget,
      );
      expect(find.text('Cancel before'), findsNothing);
      expect(
        find.textContaining('Fri, Feb 5, 2027'),
        findsNothing,
        reason: 'the passed free-cancellation deadline is not offered',
      );
      // The timeline marks the free window as ended, with no dated step.
      expect(find.text('Free cancellation has ended'), findsOneWidget);
      expect(find.text('Free cancellation'), findsNothing);
      expect(find.text('Review cancellation'), findsOneWidget);
    });

    testWidgets('tier none hides the cancel action despite the capability', (
      tester,
    ) async {
      await pumpReceipt(
        tester,
        withTier({'tier': 'none', 'lateFeeMinor': 1500}),
      );
      expect(find.text('Not available online'), findsOneWidget);
      expect(find.text('Review cancellation'), findsNothing);
      expect(find.text('Cancel before'), findsNothing);
    });

    testWidgets('a cancelled rental shows no tier and no deadline', (
      tester,
    ) async {
      await pumpReceipt(
        tester,
        withTier({'tier': 'none', 'lateFeeMinor': 1500}, status: 'cancelled'),
      );
      expect(statusPill('Booking cancelled'), findsOneWidget);
      expect(find.text('Cancelling now'), findsNothing);
      expect(find.text('Cancel before'), findsNothing);
      expect(find.text('Review cancellation'), findsNothing);
    });

    testWidgets('an unknown or malformed tier falls back to the terms', (
      tester,
    ) async {
      for (final cancellation in [
        {'tier': 'partial', 'feeMinor': 100},
        {'tier': 7},
      ]) {
        // Start from a fresh receipt for each case.
        await tester.pumpWidget(const SizedBox());
        await pumpReceipt(tester, withTier(cancellation));
        expect(find.text('Cancelling now'), findsNothing);
        expect(find.text('Cancel before'), findsOneWidget);
        expect(find.text('Review cancellation'), findsOneWidget);
      }
    });

    testWidgets('after cancelling, the deadline and tier disappear', (
      tester,
    ) async {
      final free = withTier({
        'tier': 'free',
        'feeMinor': 0,
        'deadlineAt': '2027-02-05T15:00:00.000Z',
        'lateFeeMinor': 1500,
      });
      await pumpReceipt(
        tester,
        free,
        trips: FakeTripsRepository(
          onGet: (_) async => free,
          onCancellationQuote: (_) async => quote(0),
          onCancel: (_, _) async => withTier({
            'tier': 'none',
            'lateFeeMinor': 1500,
          }, status: 'cancelled'),
        ),
      );
      await tester.tap(find.text('Review cancellation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pumpAndSettle();
      expect(statusPill('Booking cancelled'), findsOneWidget);
      expect(find.text('Cancelling now'), findsNothing);
      expect(find.text('Cancel before'), findsNothing);
    });

    testWidgets('My Trips lists a car with its own icon and status', (
      tester,
    ) async {
      tallView(tester);
      final session = await testSession(signedInAs: 'traveler_A');
      final trips = FakeTripsRepository(
        onList: (_) async => TripPage(
          items: [
            // The dated stay is the page's hero; the car keeps its own
            // kind icon on its stub row.
            stayTrip(),
            carTrip(status: 'pending'),
          ],
          nextCursor: null,
        ),
      );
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
      expect(find.text('Kia Rio or similar'), findsOneWidget);
      expect(
        find.textContaining('Rental confirmation pending'),
        findsOneWidget,
      );
      expect(findTravelIcon(TravelIcons.car), findsOneWidget);
    });
  });
}
