import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/data/checkout_repository.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/trips/data/trips_repository.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

/// Review regressions for PM decision 1 (mobile). Dart timers pause while the
/// app is suspended or the device sleeps, but the wall clock does not: a
/// screen resumed after a watched deadline passed must word it as ended (and
/// checkout must expire its quote) at once, not when the paused timer finally
/// runs out. The tests move a mutable app clock without letting fake time
/// run, which is what a sleeping device looks like to the app.

const _deadline = '2027-02-05T15:00:00.000Z';
final _deadlineAt = DateTime.parse(_deadline);
const _free = {
  'tier': 'free',
  'feeMinor': 0,
  'deadlineAt': _deadline,
  'lateFeeMinor': 1500,
};
const _until = 'Until Fri, Feb 5, 2027 · 10:00 (Toronto time)';
const _endedCar =
    'Free cancellation ended at Fri, Feb 5, 2027 · 10:00 (Toronto time).';
const _endedCarSentence =
    'Free cancellation ended at Fri, Feb 5, 2027 · 10:00 (Toronto time). Get a fresh quote to see the current terms.';
const _expired =
    'This offer expired. Request a fresh quote or choose another offer.';

Offer _car() => carOfferWith(details: {...carDetails(), 'cancellation': _free});

/// The app clock; tests move it to simulate time passing while suspended.
late DateTime _now;

void _tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 5200);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

AppServices _services(
  TravelerSession session, {
  CheckoutRepository? checkout,
  TripsRepository? trips,
}) {
  final base = testServices(session, checkout: checkout, trips: trips);
  return AppServices(
    session: session,
    hotels: base.hotels,
    flights: base.flights,
    cars: base.cars,
    checkout: base.checkout,
    trips: base.trips,
    account: base.account,
    clock: () => _now,
  );
}

/// Suspends the app, moves the wall clock by [slept] while no timer runs, and
/// resumes it.
Future<void> _sleep(WidgetTester tester, Duration slept) async {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  _now = _now.add(slept);
  for (final state in const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pump();
  await tester.pump();
}

void main() {
  setUp(() {
    _now = _deadlineAt.subtract(const Duration(minutes: 10)).toLocal();
  });

  group('car details resumed after the device slept', () {
    Future<void> pump(WidgetTester tester) async {
      _tall(tester);
      await tester.pumpWidget(
        TestApp(
          services: _services(await testSession()),
          home: OfferDetails(offer: _car()),
        ),
      );
      await tester.pump();
    }

    testWidgets('past the deadline: the free step reads as ended at once', (
      tester,
    ) async {
      await pump(tester);
      expect(keptText(_until), findsOneWidget);
      await _sleep(tester, const Duration(hours: 1));
      expect(keptText(_until), findsNothing);
      expect(keptText(_endedCar), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('one millisecond short of the deadline: still free, and the '
        'wait is measured again from the clock', (tester) async {
      await pump(tester);
      await _sleep(
        tester,
        const Duration(minutes: 10) - const Duration(milliseconds: 1),
      );
      expect(keptText(_until), findsOneWidget);
      expect(keptText(_endedCar), findsNothing);
      // Without the resume, the paused timer would still wait ten minutes.
      await tester.pump(const Duration(milliseconds: 1));
      expect(keptText(_endedCar), findsOneWidget);
    });

    testWidgets('resuming after leaving the screen does nothing', (
      tester,
    ) async {
      await pump(tester);
      await tester.pumpWidget(const SizedBox());
      await _sleep(tester, const Duration(hours: 1));
      expect(tester.takeException(), isNull);
    });
  });

  group('checkout resumed after the device slept', () {
    const bounded = Quote(
      id: 'synthetic-car-quote',
      offerId: 'car-refundable',
      currency: 'USD',
      totalMinor: 13221,
      expiresAt: _deadline,
      terms: 'Synthetic terms.',
    );

    Future<FakeTransport> pump(
      WidgetTester tester, {
      Quote quote = bounded,
    }) async {
      _tall(tester);
      final transport = FakeTransport();
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      final checkout = FakeCheckoutRepository(
        onQuote: (_) async => quote,
        cancellation: CancellationStatus.fromJson(_free),
      );
      await tester.pumpWidget(
        TestApp(
          services: _services(session, checkout: checkout),
          home: CheckoutPage(
            session: session,
            repository: checkout,
            offer: _car(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return transport;
    }

    testWidgets('past the deadline: the quote is expired and the tier ended', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Pay USD 132.21'), findsOneWidget);
      await _sleep(tester, const Duration(hours: 1));
      expect(find.text('Pay USD 132.21'), findsNothing);
      expect(find.text(_expired), findsOneWidget);
      expect(keptText(_endedCarSentence), findsOneWidget);
      expect(find.text('Request fresh quote'), findsOneWidget);
    });

    testWidgets('an expiry and a later deadline both passed: the tier still '
        'reads as ended', (tester) async {
      // The quote expires five minutes before the free deadline; the device
      // sleeps past both.
      await pump(
        tester,
        quote: const Quote(
          id: 'synthetic-car-quote',
          offerId: 'car-refundable',
          currency: 'USD',
          totalMinor: 13221,
          expiresAt: '2027-02-05T14:55:00.000Z',
          terms: 'Synthetic terms.',
        ),
      );
      await _sleep(tester, const Duration(hours: 1));
      expect(find.text('Pay USD 132.21'), findsNothing);
      expect(find.text(_expired), findsOneWidget);
      expect(keptText(_endedCarSentence), findsOneWidget);
    });

    testWidgets('a payment declined after the deadline leaves no payable '
        'quote behind', (tester) async {
      final transport = await pump(tester);
      final sale = Completer<Map<String, dynamic>>();
      transport.on('POST', '/v1/bookings', (_) => sale.future);
      await tester.enterText(field('Lead driver name'), 'Synthetic Driver');
      await tester.tap(find.byKey(const ValueKey('checkout-consent')));
      await tester.pump();
      await tester.tap(find.text('Pay USD 132.21'));
      await tester.pump();
      expect(find.text('Checking payment'), findsOneWidget);
      // The deadline passes while the payment is being checked: the server
      // decides that payment.
      await tester.pump(const Duration(minutes: 10));
      expect(find.text('Checking payment'), findsOneWidget);
      sale.completeError(const TravelFailure('payment_declined', status: 402));
      await tester.pump();
      await tester.pump();
      // Its answer came after the quote expired: no payment on that quote.
      expect(find.textContaining('Pay USD'), findsNothing);
      expect(find.text('Complete test verification'), findsNothing);
      expect(find.text('Request fresh quote'), findsOneWidget);
      expect(keptText(_endedCarSentence), findsOneWidget);
    });
  });

  group('receipt resumed after the device slept', () {
    final base = trip();
    final initial = Trip.fromJson({
      ...base.toJson(),
      'details': {
        ...base.details,
        'cancellationDeadline': '2027-02-05T09:00:00',
        'cancellationTimeZone': 'America/Belize',
        'cancellationDeadlineAt': _deadline,
        'cancellation': {
          'tier': 'free',
          'feeMinor': 0,
          'deadlineAt': _deadline,
        },
      },
    });
    const freeQuote = CancellationQuote(
      id: 'synthetic-cancel-quote',
      tripId: 'synthetic-trip',
      currency: 'USD',
      feeMinor: 0,
      refundMinor: 31600,
      expiresAt: _deadline,
      tier: 'free',
      deadlineAt: _deadline,
    );

    testWidgets(
      'a confirm tap after a clock jump cannot send an expired cancellation',
      (tester) async {
        _tall(tester);
        final trips = FakeTripsRepository(
          onGet: (_) async => initial,
          onCancellationQuote: (_) async => freeQuote,
        );
        final session = await testSession(signedInAs: 'traveler_A');
        addTearDown(session.dispose);
        await tester.pumpWidget(
          TestApp(
            services: _services(session, trips: trips),
            home: ReceiptPage(
              session: session,
              repository: trips,
              initial: initial,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Review cancellation'));
        await tester.pumpAndSettle();
        _now = DateTime.parse(_deadline);
        await tester.tap(find.text('Confirm cancellation'));
        await tester.pumpAndSettle();
        expect(trips.cancels, isEmpty);
        expect(
          find.textContaining('This cancellation quote expired.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('a confirmation sent before the deadline is left to the '
        'server', (tester) async {
      _tall(tester);
      final confirmed = Completer<Trip>();
      final trips = FakeTripsRepository(
        onGet: (_) async => initial,
        onCancellationQuote: (_) async => freeQuote,
        onCancel: (_, _) => confirmed.future,
      );
      final session = await testSession(signedInAs: 'traveler_A');
      await tester.pumpWidget(
        TestApp(
          services: _services(session, trips: trips),
          home: ReceiptPage(
            session: session,
            repository: trips,
            initial: initial,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Review cancellation'));
      await tester.pump();
      // The quote opens in a sheet: let it rise before tapping its confirm.
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pump();
      // The quote's expiry passes while the server is confirming it.
      await tester.pump(const Duration(minutes: 10));
      confirmed.complete(trip(status: 'cancelled'));
      await tester.pump();
      await tester.pump();
      expect(statusPill('Booking cancelled'), findsOneWidget);
      expect(find.textContaining('cancellation quote expired'), findsNothing);
    });

    testWidgets('an open cancellation quote that expired meanwhile is dropped '
        'while the trip is read again', (tester) async {
      _tall(tester);
      final reads = <Completer<Trip>>[];
      final trips = FakeTripsRepository(
        onGet: (_) {
          final read = Completer<Trip>();
          reads.add(read);
          return read.future;
        },
        onCancellationQuote: (_) async => freeQuote,
      );
      final session = await testSession(signedInAs: 'traveler_A');
      await tester.pumpWidget(
        TestApp(
          services: _services(session, trips: trips),
          home: ReceiptPage(
            session: session,
            repository: trips,
            initial: initial,
          ),
        ),
      );
      await tester.pump();
      reads.single.complete(initial);
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Review cancellation'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Confirm cancellation'), findsOneWidget);

      // On resume the receipt starts reading the trip again; that read is
      // still running when the watch reaches the passed expiry.
      await _sleep(tester, const Duration(hours: 1));
      expect(reads, hasLength(2));
      expect(find.text('Confirm cancellation'), findsNothing);
      expect(
        find.text(
          'This cancellation quote expired. Review cancellation again to see the current fee.',
        ),
        findsOneWidget,
      );
      reads.last.complete(initial);
      await tester.pump();
      await tester.pump();
      expect(find.text('Confirm cancellation'), findsNothing);
    });
  });

  group('the ended wording at 390 px', () {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('car and hotel details and checkout lay out at text scale '
          '$scale', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final session = await testSession(signedInAs: 'traveler_A');
        final hotel = Offer.fromJson({
          ...hotelOffer.toJson(),
          'details': {
            ...hotelOffer.details,
            'cancellationDeadline': '2027-02-05T09:00:00',
            'cancellationTimeZone': 'America/Belize',
            'cancellationDeadlineAt': _deadline,
            'cancellation': {
              'tier': 'free',
              'feeMinor': 0,
              'deadlineAt': _deadline,
            },
          },
        });
        final checkout = FakeCheckoutRepository(
          onQuote: (_) async => const Quote(
            id: 'synthetic-car-quote',
            offerId: 'car-refundable',
            currency: 'USD',
            totalMinor: 13221,
            expiresAt: _deadline,
            terms: 'Synthetic terms.',
          ),
          cancellation: CancellationStatus.fromJson(_free),
        );
        for (final home in <Widget>[
          OfferDetails(offer: _car()),
          OfferDetails(offer: hotel),
          CheckoutPage(session: session, repository: checkout, offer: _car()),
        ]) {
          _now = _deadlineAt.subtract(const Duration(minutes: 10)).toLocal();
          await tester.pumpWidget(
            TestApp(
              services: _services(session, checkout: checkout),
              home: home,
            ),
          );
          await tester.pump();
          await tester.pump();
          await tester.pump(const Duration(minutes: 10));
          await tester.pump();
          final ended = find.textContaining('ended at');
          await tester.scrollUntilVisible(
            ended,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(ended, findsWidgets);
          final box = tester.getRect(ended.first);
          expect(box.left, greaterThanOrEqualTo(0));
          expect(box.right, lessThanOrEqualTo(390));
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  });
}
