import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/hotel_search_driver.dart';
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

/// Regressions found in the independent review of wave 2g (mobile).

const _deadline = '2027-02-05T15:00:00.000Z';
const _free = {'tier': 'free', 'deadlineAt': _deadline};
const _ended = 'Free cancellation has ended.';

/// One minute before the free deadline.
final _minuteBefore = DateTime.utc(2027, 2, 5, 14, 59);

Offer _car(Map<String, dynamic>? status) =>
    carOfferWith(details: {...carDetails(), 'cancellation': ?status});

void _phone(WidgetTester tester, {double height = 3200}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(420, height);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  group(
    'hotels "Refundable only" when the fields are refused (decision 21)',
    () {
      Future<FakeHotelsRepository> pumpHotels(WidgetTester tester) async {
        _phone(tester);
        final repository = FakeHotelsRepository();
        await tester.pumpWidget(
          TestApp(
            services: testServices(await testSession(), hotels: repository),
            home: Scaffold(body: HotelsPage(repository: repository)),
          ),
        );
        await hotelSearch.enterDestination(tester, 'Lisbon');
        await tester.tap(find.text('Search hotels'));
        await tester.pumpAndSettle();
        return repository;
      }

      bool chipSelected(WidgetTester tester) =>
          tester.widget<FilterChip>(chip('Refundable only')).selected;

      testWidgets('no search is sent and the chip stays off, so it never reads '
          'as applied to the unfiltered list', (tester) async {
        final repository = await pumpHotels(tester);
        expect(repository.searches, hasLength(1));
        await hotelSearch.openTicket(tester);
        await hotelSearch.enterDestination(tester, '  ');
        await tester.pumpAndSettle();
        await hotelSearch.closeTicket(tester);

        await tester.tap(find.text('Refundable only'));
        await tester.pumpAndSettle();

        expect(repository.searches, hasLength(1));
        expect(chipSelected(tester), isFalse);
        await hotelSearch.openTicket(tester);
        expect(find.text('Enter a destination.'), findsOneWidget);
        // The list read without the filter is still the one shown.
        expect(find.text(hotelOffer.title), findsOneWidget);

        // Once the destination is valid again, the chip searches with the
        // server filter and reads as on.
        await hotelSearch.enterDestination(tester, 'Lisbon');
        await hotelSearch.closeTicket(tester);
        await tester.tap(find.text('Refundable only'));
        await tester.pumpAndSettle();
        expect(repository.searches, hasLength(2));
        expect(repository.searches.last.refundable, isTrue);
        expect(repository.searches.last.toQuery()['refundable'], 'true');
        expect(chipSelected(tester), isTrue);
      });

      testWidgets('turning the chip off with refused fields keeps it on', (
        tester,
      ) async {
        final repository = await pumpHotels(tester);
        await tester.tap(find.text('Refundable only'));
        await tester.pumpAndSettle();
        expect(repository.searches.last.refundable, isTrue);
        await hotelSearch.openTicket(tester);
        await hotelSearch.enterDestination(tester, '');
        await hotelSearch.closeTicket(tester);
        await tester.tap(find.text('Refundable only'));
        await tester.pumpAndSettle();
        expect(repository.searches, hasLength(2));
        expect(chipSelected(tester), isTrue);
      });
    },
  );

  group('car results across the free deadline (decision 19)', () {
    Future<void> pumpCars(WidgetTester tester, List<Offer> offers) async {
      _phone(tester);
      DateTime clock() => _minuteBefore;
      final cars = FakeCarsRepository((_) async => offers);
      final base = testServices(await testSession(), cars: cars);
      final services = AppServices(
        session: base.session,
        hotels: base.hotels,
        flights: base.flights,
        cars: cars,
        checkout: base.checkout,
        trips: base.trips,
        account: base.account,
        clock: clock,
        showDemoProfiles: true,
      );
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(
            body: CarsPage(repository: cars, clock: clock),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search cars'));
      await tester.pumpAndSettle();
    }

    testWidgets('a card read before the deadline and shown again after it '
        '(Back from the details) reads ended, not the free promise', (
      tester,
    ) async {
      final offer = _car(_free);
      await pumpCars(tester, [offer]);
      expect(find.text('Free cancellation'), findsOneWidget);

      await tester.tap(find.text(offer.title));
      await tester.pumpAndSettle();
      // Before the deadline the list beneath still reads free (the timer is
      // measured from the search; opening the details took under a second).
      await tester.pump(const Duration(seconds: 50));
      expect(find.text(_ended, skipOffstage: false), findsNothing);
      final card = find.byType(CarResult, skipOffstage: false);
      expect(
        find.descendant(
          of: card,
          matching: find.text('Free cancellation', skipOffstage: false),
        ),
        findsOneWidget,
      );
      // Past the deadline, while the details still cover it, it has ended.
      await tester.pump(const Duration(seconds: 10));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text(_ended), findsOneWidget);
      expect(find.text('Free cancellation'), findsNothing);
      expect(find.textContaining('24 hours'), findsNothing);
    });

    testWidgets('a list left open drops the car from "Free cancellation '
        'only" at the deadline', (tester) async {
      await pumpCars(tester, [_car(_free)]);
      await tester.ensureVisible(find.text('Free cancellation only'));
      await tester.tap(find.text('Free cancellation only'));
      await tester.pumpAndSettle();
      expect(find.text('1 car'), findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('0 cars'), findsOneWidget);
      expect(find.textContaining('No cars match'), findsOneWidget);
    });

    testWidgets('without a server tier the generic line ends at the older '
        'cancellationDeadlineAt on an open list', (tester) async {
      await pumpCars(tester, [_car(null)]);
      expect(
        find.text('Free cancellation until 24 hours before pick-up'),
        findsOneWidget,
      );
      await tester.pump(const Duration(minutes: 1));
      expect(find.text(_ended), findsOneWidget);
      expect(find.textContaining('24 hours'), findsNothing);
    });
  });

  testWidgets('after a purchase and Back from the receipt, "Review final '
      'quote" opens one checkout again (decision 20)', (tester) async {
    _phone(tester, height: 2600);
    final transport = FakeTransport();
    final session = await testSession(
      transport: transport,
      signedInAs: 'traveler_A',
    );
    transport.on(
      'POST',
      '/v1/bookings',
      (_) => trip(id: 'synthetic-trip').toJson(),
    );
    await tester.pumpWidget(
      TestApp(
        services: testServices(session),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  AppNavigator.push(context, OfferDetailsRoute(hotelOffer)),
              child: const Text('Open offer'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open offer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review final quote'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Alex Traveler');
    await tester.enterText(find.byType(TextField).at(1), 'alex@example.test');
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('Pay USD'));
    await tester.tap(find.textContaining('Pay USD'));
    await tester.pumpAndSettle();
    expect(find.byType(CheckoutPage, skipOffstage: false), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Hotel details'), findsOneWidget);
    await tester.ensureVisible(find.text('Review final quote'));
    await tester.tap(find.text('Review final quote'));
    await tester.tap(find.text('Review final quote'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(CheckoutPage, skipOffstage: false), findsOneWidget);
  });

  group('Back while a payment is checked (decision 20)', () {
    late List<Completer<Map<String, dynamic>>> answers;

    Future<void> payAndHold(WidgetTester tester) async {
      _phone(tester, height: 2600);
      final transport = FakeTransport();
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      answers = [];
      transport.on('POST', '/v1/bookings', (_) {
        final answer = Completer<Map<String, dynamic>>();
        answers.add(answer);
        return answer.future;
      });
      await tester.pumpWidget(
        TestApp(
          services: testServices(session),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    AppNavigator.push(context, OfferDetailsRoute(hotelOffer)),
                child: const Text('Open offer'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open offer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review final quote'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('checkout-consent')));
      await tester.pump();
      await tester.tap(find.text('Pay USD 316.00'));
      await tester.pump();
      expect(answers, hasLength(1));
    }

    testWidgets('system Back and the app bar Back keep the checkout open; the '
        'receipt follows and Back from it lands on the details', (
      tester,
    ) async {
      await payAndHold(tester);
      // Android system Back, then the app bar's back button. The busy Pay's
      // progress ring never settles, so each step waits a full second: far
      // longer than a page's Back transition.
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 1));
      await tester.pageBack();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(CheckoutPage), findsOneWidget);
      expect(find.text('Checking payment'), findsOneWidget);

      answers.single.complete(trip(id: 'synthetic-trip').toJson());
      await tester.pumpAndSettle();
      expect(find.byType(ReceiptPage), findsOneWidget);
      expect(find.byType(CheckoutPage, skipOffstage: false), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Hotel details'), findsOneWidget);
      expect(answers, hasLength(1));
    });

    testWidgets('once the payment has answered, Back works again', (
      tester,
    ) async {
      await payAndHold(tester);
      answers.single.completeError(
        const TravelFailure('payment_declined', status: 402),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutPage), findsNothing);
      expect(find.text('Hotel details'), findsOneWidget);
    });
  });
}
