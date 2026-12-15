import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/deadline_watch.dart';
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/hotel_search_driver.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';
import '../support/finders.dart' show keptText;

/// PM decisions 1 and 2 (mobile): a screen left open past the deadline of the
/// cancellation tier it shows wakes at that exact instant (a one-shot timer,
/// cancelled in dispose) and words the tier as ended; checkout treats its
/// quote as expired at that moment. While the server says free cancellation
/// is over (tier late or none) the generic terms are not shown; without a
/// tier they are. The tests use a fixed app clock: the timer measures the
/// wait itself, so the screen changes exactly when the fake time reaches the
/// deadline, never a millisecond earlier.

/// The free-cancellation deadline in the shared car fixture:
/// Fri, Feb 5, 2027 · 10:00 Toronto time.
const _deadline = '2027-02-05T15:00:00.000Z';
final _deadlineAt = DateTime.parse(_deadline);

/// The app clock, ten minutes before [_deadline] (device zone).
final _tenBefore = _deadlineAt.subtract(const Duration(minutes: 10)).toLocal();

const _oneMs = Duration(milliseconds: 1);
const _tenMinutes = Duration(minutes: 10);

const _freeStatus = {
  'tier': 'free',
  'feeMinor': 0,
  'deadlineAt': _deadline,
  'lateFeeMinor': 1500,
};

const _endedCar =
    'Free cancellation ended at Fri, Feb 5, 2027 · 10:00 (Toronto time).';
const _endedCarSentence =
    'Free cancellation ended at Fri, Feb 5, 2027 · 10:00 (Toronto time). Get a fresh quote to see the current terms.';
const _freshHint = 'Get a fresh quote to see the current terms.';
const _genericCarTerms =
    'Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs USD 15.00.';

Offer _carWith(Map<String, dynamic>? cancellation) =>
    carOfferWith(details: {...carDetails(), 'cancellation': ?cancellation});

Offer _hotelWith(Map<String, dynamic>? cancellation) => Offer.fromJson({
  ...hotelOffer.toJson(),
  'details': {
    ...hotelOffer.details,
    'cancellationDeadline': '2027-02-05T09:00:00',
    'cancellationTimeZone': 'America/Belize',
    'cancellationDeadlineAt': _deadline,
    'cancellation': ?cancellation,
  },
});

void _tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 5200);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _pumpDetails(
  WidgetTester tester,
  Offer offer, {
  DateTime? today,
}) async {
  _tall(tester);
  await tester.pumpWidget(
    TestApp(
      services: testServices(await testSession(), today: today ?? _tenBefore),
      home: OfferDetails(offer: offer),
    ),
  );
  await tester.pump();
}

void main() {
  group('untilInstant', () {
    final now = DateTime.parse('2027-02-05T14:50:00Z');
    test('is the wait until an instant still ahead', () {
      expect(untilInstant(_deadline, now), _tenMinutes);
    });
    test('is null at or after the instant, and for text', () {
      expect(untilInstant(_deadline, _deadlineAt), isNull);
      expect(untilInstant(_deadline, _deadlineAt.add(_oneMs)), isNull);
      expect(untilInstant(null, now), isNull);
      expect(untilInstant('tomorrow', now), isNull);
    });
  });

  group('DeadlineTimer', () {
    testWidgets('fires once, exactly when the wait has elapsed', (
      tester,
    ) async {
      final timer = DeadlineTimer();
      var fired = 0;
      timer.schedule(_tenMinutes, () => fired++);
      expect(timer.isActive, isTrue);
      await tester.pump(_tenMinutes - _oneMs);
      expect(fired, 0);
      await tester.pump(_oneMs);
      expect(fired, 1);
      expect(timer.isActive, isFalse);
      await tester.pump(const Duration(days: 1));
      expect(fired, 1);
    });

    testWidgets('waits beyond 2^31-1 ms in chunks', (tester) async {
      final timer = DeadlineTimer();
      var fired = 0;
      const wait = Duration(days: 30);
      expect(wait > maxTimerChunk, isTrue);
      timer.schedule(wait, () => fired++);
      await tester.pump(maxTimerChunk);
      expect(fired, 0, reason: 'the first chunk only re-arms the wait');
      expect(timer.isActive, isTrue);
      await tester.pump(wait - maxTimerChunk - _oneMs);
      expect(fired, 0);
      await tester.pump(_oneMs);
      expect(fired, 1);
    });

    testWidgets('cancel stops the wait, and a passed wait is not set', (
      tester,
    ) async {
      final timer = DeadlineTimer();
      var fired = 0;
      timer.schedule(_tenMinutes, () => fired++);
      timer.cancel();
      expect(timer.isActive, isFalse);
      timer.schedule(Duration.zero, () => fired++);
      timer.schedule(-_oneMs, () => fired++);
      expect(timer.isActive, isFalse);
      await tester.pump(const Duration(hours: 1));
      expect(fired, 0);
    });

    testWidgets('a new schedule replaces the earlier one', (tester) async {
      final timer = DeadlineTimer();
      final fired = <String>[];
      timer.schedule(_tenMinutes, () => fired.add('first'));
      timer.schedule(const Duration(minutes: 20), () => fired.add('second'));
      await tester.pump(const Duration(minutes: 20));
      expect(fired, ['second']);
    });
  });

  group('car details left open past the free deadline', () {
    testWidgets('swap to the ended wording at the exact instant', (
      tester,
    ) async {
      await _pumpDetails(tester, _carWith(_freeStatus));
      expect(
        keptText('Until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );
      await tester.pump(_tenMinutes - _oneMs);
      expect(
        keptText('Until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
        reason: 'one millisecond before the deadline the promise holds',
      );
      expect(keptText(_endedCar), findsNothing);

      await tester.pump(_oneMs);
      expect(find.textContaining('Until Fri, Feb 5, 2027'), findsNothing);
      expect(keptText(_endedCar), findsOneWidget);
      expect(find.text(_freshHint), findsOneWidget);
      // The later tiers stay as the supplier set them; no fee is computed.
      expect(find.text('USD 15.00 fee'), findsOneWidget);
      // PM decision 8: an ended tier counts as late, so the generic free
      // promise is hidden from that instant.
      expect(keptText(_genericCarTerms), findsNothing);
    });

    testWidgets('the ended step is announced to assistive technology', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pumpDetails(tester, _carWith(_freeStatus));
      await tester.pump(_tenMinutes);
      expect(
        tester.getSemantics(keptText(_endedCar)),
        matchesSemantics(label: '$_endedCar\n$_freshHint', isLiveRegion: true),
      );
      semantics.dispose();
    });

    testWidgets('leaving the screen cancels the timer', (tester) async {
      await _pumpDetails(tester, _carWith(_freeStatus));
      // Replace the screen before the deadline.
      await tester.pumpWidget(const SizedBox());
      // Stop short of the deadline: a timer that dispose did not cancel is
      // still pending when the test ends, which flutter_test reports as a
      // failure ("A Timer is still pending even after the widget tree was
      // disposed").
      await tester.pump(_tenMinutes - _oneMs);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rebuilds while open do not restart the wait', (tester) async {
      await _pumpDetails(tester, _carWith(_freeStatus));
      await tester.pump(const Duration(minutes: 9));
      // A theme or size change rebuilds the screen with the same deadline.
      tester.view.physicalSize = const Size(400, 5200);
      await tester.pump();
      await tester.pump(const Duration(minutes: 1));
      expect(keptText(_endedCar), findsOneWidget);
    });

    testWidgets('a deadline weeks away still wakes the screen', (tester) async {
      final today = _deadlineAt.subtract(const Duration(days: 30)).toLocal();
      await _pumpDetails(tester, _carWith(_freeStatus), today: today);
      await tester.pump(maxTimerChunk);
      expect(keptText(_endedCar), findsNothing);
      await tester.pump(const Duration(days: 30) - maxTimerChunk);
      expect(keptText(_endedCar), findsOneWidget);
    });

    testWidgets('across a daylight-saving change the wait is absolute', (
      tester,
    ) async {
      // Toronto moves to daylight time at 02:00 on Sun, Mar 14, 2027. The
      // free deadline is 11:00 that day (15:00 UTC); the clock reads 12:00
      // the day before (17:00 UTC): 22 hours, not the 23 the wall clock
      // suggests.
      final details = {
        ...carDetails(),
        'pickupLocal': '2027-03-15T11:00:00',
        'dropoffLocal': '2027-03-18T11:00:00',
        'startDate': '2027-03-15',
        'endDate': '2027-03-18',
        'cancellationDeadline': '2027-03-14T11:00:00',
        'cancellationDeadlineAt': '2027-03-14T15:00:00.000Z',
        'cancellation': {
          'tier': 'free',
          'feeMinor': 0,
          'deadlineAt': '2027-03-14T15:00:00.000Z',
          'lateFeeMinor': 1500,
        },
      };
      await _pumpDetails(
        tester,
        carOfferWith(details: details),
        today: DateTime.parse('2027-03-13T17:00:00Z').toLocal(),
      );
      expect(
        keptText('Until Sun, Mar 14, 2027 · 11:00 (Toronto time)'),
        findsOneWidget,
      );
      await tester.pump(const Duration(hours: 22) - _oneMs);
      expect(
        keptText('Until Sun, Mar 14, 2027 · 11:00 (Toronto time)'),
        findsOneWidget,
      );
      await tester.pump(_oneMs);
      expect(
        keptText(
          'Free cancellation ended at Sun, Mar 14, 2027 · 11:00 (Toronto time).',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a deadline already passed when opened reads as ended', (
      tester,
    ) async {
      await _pumpDetails(
        tester,
        _carWith(_freeStatus),
        today: _deadlineAt.toLocal(),
      );
      expect(keptText(_endedCar), findsOneWidget);
    });
  });

  group('hotel details left open past the free deadline', () {
    testWidgets('the dated line is replaced by the ended sentence', (
      tester,
    ) async {
      await _pumpDetails(
        tester,
        _hotelWith({'tier': 'free', 'feeMinor': 0, 'deadlineAt': _deadline}),
      );
      expect(
        keptText('Free until Fri, Feb 5, 2027 · 09:00 (Belize time)'),
        findsOneWidget,
      );
      await tester.pump(_tenMinutes - _oneMs);
      expect(find.textContaining('ended at'), findsNothing);
      await tester.pump(_oneMs);
      expect(find.textContaining('Free until'), findsNothing);
      expect(
        keptText(
          'Free cancellation ended at Fri, Feb 5, 2027 · 09:00 (Belize time). Get a fresh quote to see the current terms.',
        ),
        findsOneWidget,
      );
    });
  });

  group('generic terms before purchase (decision 2)', () {
    testWidgets('a late car tier hides the generic terms', (tester) async {
      await _pumpDetails(
        tester,
        _carWith({
          'tier': 'late',
          'feeMinor': 1500,
          'deadlineAt': '2027-02-06T15:00:00.000Z',
          'lateFeeMinor': 1500,
        }),
        today: _deadlineAt.add(const Duration(hours: 1)).toLocal(),
      );
      expect(keptText(_genericCarTerms), findsNothing);
      expect(find.text('Free cancellation has ended'), findsOneWidget);
      expect(find.text('USD 15.00 fee'), findsOneWidget);
    });

    testWidgets('a none tier hides the generic terms and is never empty', (
      tester,
    ) async {
      // A refundable rate whose window has closed reads as the web does.
      await _pumpDetails(tester, _hotelWith({'tier': 'none'}));
      expect(find.text('Synthetic refundable terms.'), findsNothing);
      expect(find.text(closedRefundableRate), findsOneWidget);
      // A nonrefundable rate (no cancel capability): "No refund after
      // booking.", the web's sentence, under Cancellation.
      final nonrefundable = Offer.fromJson({
        ..._hotelWith({'tier': 'none'}).toJson(),
        'capabilities': ['book'],
      });
      await _pumpDetails(tester, nonrefundable);
      expect(find.text('Synthetic refundable terms.'), findsNothing);
      expect(find.text('No refund after booking.'), findsOneWidget);
      expect(find.text('Cancellation'), findsOneWidget);
    });

    testWidgets('a none tier carrying a passed deadline still reads as no '
        'refund, never an empty policy', (tester) async {
      final after = _deadlineAt.add(const Duration(seconds: 1)).toLocal();
      final nonrefundable = Offer.fromJson({
        ..._hotelWith({'tier': 'none', 'deadlineAt': _deadline}).toJson(),
        'capabilities': ['book'],
      });
      await _pumpDetails(tester, nonrefundable, today: after);
      expect(find.text('Synthetic refundable terms.'), findsNothing);
      expect(find.text('No refund after booking.'), findsOneWidget);
      expect(find.textContaining('passed at'), findsNothing);
    });

    testWidgets('a tier this build cannot name, once its deadline has '
        'passed, says the deadline passed instead of leaving the policy '
        'empty', (tester) async {
      final after = _deadlineAt.add(const Duration(seconds: 1)).toLocal();
      await _pumpDetails(
        tester,
        _hotelWith({'tier': 'future_tier', 'deadlineAt': _deadline}),
        today: after,
      );
      expect(find.text('Synthetic refundable terms.'), findsNothing);
      expect(
        find.textContaining('The cancellation deadline passed at'),
        findsOneWidget,
      );
      // Before it, the generic terms stand alone (decision 2).
      await _pumpDetails(
        tester,
        _hotelWith({'tier': 'future_tier', 'deadlineAt': _deadline}),
      );
      expect(find.text('Synthetic refundable terms.'), findsOneWidget);
      expect(find.textContaining('passed at'), findsNothing);
    });

    testWidgets('without a tier the generic terms stay', (tester) async {
      await _pumpDetails(tester, _carWith(null));
      expect(keptText(_genericCarTerms), findsOneWidget);
      expect(find.text('Until 24 hours before pick-up'), findsOneWidget);
      await _pumpDetails(tester, _hotelWith(null));
      expect(find.text('Synthetic refundable terms.'), findsOneWidget);
    });

    test('only late and none hide them', () {
      CancellationStatus tier(String value) => CancellationStatus(tier: value);
      expect(hidesGenericTerms(tier('late')), isTrue);
      expect(hidesGenericTerms(tier('none')), isTrue);
      expect(hidesGenericTerms(tier('free')), isFalse);
      expect(hidesGenericTerms(tier('fee')), isFalse);
      expect(hidesGenericTerms(tier('future_tier')), isFalse);
      expect(hidesGenericTerms(null), isFalse);
    });
  });

  group('checkout left open past the free deadline', () {
    /// The server bounds the quote's expiry at the free deadline.
    const boundedQuote = Quote(
      id: 'synthetic-car-quote',
      offerId: 'car-refundable',
      currency: 'USD',
      totalMinor: 13221,
      expiresAt: _deadline,
      terms: _genericCarTerms,
    );
    const lateQuote = Quote(
      id: 'synthetic-car-quote-2',
      offerId: 'car-refundable',
      currency: 'USD',
      totalMinor: 13221,
      expiresAt: '2027-02-05T15:15:00.000Z',
      terms: _genericCarTerms,
    );

    Future<FakeCheckoutRepository> pump(
      WidgetTester tester, {
      Quote quote = boundedQuote,
      Map<String, dynamic>? status = _freeStatus,
    }) async {
      _tall(tester);
      final session = await testSession(signedInAs: 'traveler_A');
      var quotes = 0;
      final checkout = FakeCheckoutRepository(
        onQuote: (_) async => quotes++ == 0 ? quote : lateQuote,
        cancellation: status == null
            ? null
            : CancellationStatus.fromJson(status),
      );
      final services = testServices(
        session,
        today: _tenBefore,
        checkout: checkout,
      );
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: CheckoutPage(
            session: session,
            repository: checkout,
            offer: _carWith(_freeStatus),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return checkout;
    }

    testWidgets('the quote expires at the deadline and needs a fresh one', (
      tester,
    ) async {
      final checkout = await pump(tester);
      expect(find.text('Pay USD 132.21'), findsOneWidget);
      expect(
        keptText('Free until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );

      await tester.pump(_tenMinutes - _oneMs);
      expect(find.text('Pay USD 132.21'), findsOneWidget);
      expect(find.textContaining('expired'), findsNothing);

      await tester.pump(_oneMs);
      // The existing expired-quote state: no payment, a fresh quote first.
      expect(find.text('Pay USD 132.21'), findsNothing);
      expect(
        find.text(
          'This offer expired. Request a fresh quote or choose another offer.',
        ),
        findsOneWidget,
      );
      expect(keptText(_endedCarSentence), findsOneWidget);
      expect(find.textContaining('Free until'), findsNothing);

      // The fresh quote carries the server's late tier: it renders, and the
      // generic terms do not.
      checkout.cancellation = CancellationStatus.fromJson(const {
        'tier': 'late',
        'feeMinor': 1500,
        'deadlineAt': '2027-02-06T15:00:00.000Z',
        'lateFeeMinor': 1500,
      });
      await tester.tap(find.text('Request fresh quote'));
      await tester.pump();
      await tester.pump();
      expect(checkout.quoted, hasLength(2));
      expect(keptText(_endedCarSentence), findsNothing);
      expect(find.text('Free cancellation has ended.'), findsOneWidget);
      expect(
        keptText(
          'USD 15.00 fee until pick-up at Sat, Feb 6, 2027 · 10:00 (Toronto time)',
        ),
        findsOneWidget,
      );
      expect(keptText(_genericCarTerms), findsNothing);
      expect(find.text('Pay USD 132.21'), findsOneWidget);
    });

    testWidgets('a quote without a tier expires at its own expiry', (
      tester,
    ) async {
      await pump(tester, status: null);
      // Without a tier the generic terms stay.
      expect(keptText(_genericCarTerms), findsOneWidget);
      await tester.pump(_tenMinutes - _oneMs);
      expect(find.text('Pay USD 132.21'), findsOneWidget);
      await tester.pump(_oneMs);
      expect(find.text('Pay USD 132.21'), findsNothing);
      expect(find.text('Request fresh quote'), findsOneWidget);
      // No tier was shown, so none is said to have ended.
      expect(find.textContaining('ended at'), findsNothing);
    });

    testWidgets('leaving checkout cancels the timer', (tester) async {
      await pump(tester);
      await tester.pumpWidget(const SizedBox());
      // Stop short of the deadline: a timer that dispose did not cancel is
      // still pending when the test ends, which flutter_test reports as a
      // failure ("A Timer is still pending even after the widget tree was
      // disposed").
      await tester.pump(_tenMinutes - _oneMs);
      expect(tester.takeException(), isNull);
    });
  });

  group('receipt left open past the free deadline', () {
    Trip carTripWith(Map<String, dynamic> cancellation) {
      final base = carTrip();
      return Trip.fromJson({
        ...base.toJson(),
        'details': {...base.details, 'cancellation': cancellation},
      });
    }

    Trip hotelTripWith(Map<String, dynamic> cancellation) {
      final base = trip();
      return Trip.fromJson({
        ...base.toJson(),
        'details': {
          ...base.details,
          'cancellationDeadline': '2027-02-05T09:00:00',
          'cancellationTimeZone': 'America/Belize',
          'cancellationDeadlineAt': _deadline,
          'cancellation': cancellation,
        },
      });
    }

    Future<FakeTripsRepository> pump(
      WidgetTester tester,
      Trip initial, {
      CancellationQuote? quote,
    }) async {
      _tall(tester);
      final session = await testSession(signedInAs: 'traveler_A');
      final trips = FakeTripsRepository(
        onGet: (_) async => initial,
        onCancellationQuote: quote == null ? null : (_) async => quote,
      );
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, trips: trips, today: _tenBefore),
          home: ReceiptPage(
            session: session,
            repository: trips,
            initial: initial,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return trips;
    }

    testWidgets('a car timeline ends at the deadline and the trip is read '
        'again', (tester) async {
      final trips = await pump(tester, carTripWith(_freeStatus));
      expect(trips.gets, hasLength(1));
      expect(
        keptText('Until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );
      await tester.pump(_tenMinutes - _oneMs);
      expect(keptText(_endedCar), findsNothing);
      await tester.pump(_oneMs);
      await tester.pump();
      expect(keptText(_endedCar), findsOneWidget);
      expect(find.textContaining('Until Fri, Feb 5, 2027'), findsNothing);
      expect(find.textContaining('Free until'), findsNothing);
      expect(trips.gets, hasLength(2), reason: 'reads the current tier');
    });

    testWidgets('a hotel receipt says the tier ended once', (tester) async {
      await pump(
        tester,
        hotelTripWith({'tier': 'free', 'feeMinor': 0, 'deadlineAt': _deadline}),
      );
      expect(
        keptText('Free until Fri, Feb 5, 2027 · 09:00 (Belize time)'),
        findsOneWidget,
      );
      await tester.pump(_tenMinutes);
      await tester.pump();
      expect(find.textContaining('Free until'), findsNothing);
      // On a receipt the next step is the "Refresh status" action.
      expect(
        keptText(
          'Free cancellation ended at Fri, Feb 5, 2027 · 09:00 (Belize time). Refresh status to see the current terms.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an open cancellation quote expires with its tier', (
      tester,
    ) async {
      await pump(
        tester,
        hotelTripWith({'tier': 'free', 'feeMinor': 0, 'deadlineAt': _deadline}),
        quote: const CancellationQuote(
          id: 'synthetic-cancel-quote',
          tripId: 'synthetic-trip',
          currency: 'USD',
          feeMinor: 0,
          refundMinor: 31600,
          expiresAt: _deadline,
          tier: 'free',
          deadlineAt: _deadline,
        ),
      );
      await tester.tap(find.text('Review cancellation'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Confirm cancellation'), findsOneWidget);
      await tester.pump(_tenMinutes - _oneMs);
      expect(find.text('Confirm cancellation'), findsOneWidget);
      await tester.pump(_oneMs);
      await tester.pump();
      expect(find.text('Confirm cancellation'), findsNothing);
      expect(
        find.text(
          'This cancellation quote expired. Review cancellation again to see the current fee.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('leaving the receipt cancels the timer', (tester) async {
      await pump(tester, carTripWith(_freeStatus));
      await tester.pumpWidget(const SizedBox());
      // Stop short of the deadline: a timer that dispose did not cancel is
      // still pending when the test ends, which flutter_test reports as a
      // failure ("A Timer is still pending even after the widget tree was
      // disposed").
      await tester.pump(_tenMinutes - _oneMs);
      expect(tester.takeException(), isNull);
    });
  });

  group('refundable filters follow the current tier (decision 3)', () {
    final now = _tenBefore;
    final after = _deadlineAt.add(_oneMs).toLocal();

    test('stays and flights: free or fee in force, else the capability', () {
      expect(
        refundableNow(
          _hotelWith({'tier': 'free', 'deadlineAt': _deadline}),
          now,
        ),
        isTrue,
      );
      expect(
        refundableNow(
          _hotelWith({
            'tier': 'fee',
            'feeMinor': 2500,
            'deadlineAt': _deadline,
          }),
          now,
        ),
        isTrue,
      );
      expect(
        refundableNow(_hotelWith({'tier': 'late', 'feeMinor': 2500}), now),
        isFalse,
      );
      expect(refundableNow(_hotelWith({'tier': 'none'}), now), isFalse);
      // A tier read before its deadline and checked after it is out.
      expect(
        refundableNow(
          _hotelWith({'tier': 'free', 'deadlineAt': _deadline}),
          after,
        ),
        isFalse,
      );
      // Without a tier, the cancel capability decides.
      expect(refundableNow(_hotelWith(null), now), isTrue);
      expect(
        refundableNow(
          hotelOfferWith(
            id: 'x',
            title: 'Final sale',
            capabilities: const ['book'],
          ),
          now,
        ),
        isFalse,
      );
    });

    test('cars: only a free tier still in force', () {
      expect(freeCancellationNow(_carWith(_freeStatus), now: now), isTrue);
      expect(freeCancellationNow(_carWith(_freeStatus), now: after), isFalse);
      expect(
        freeCancellationNow(
          _carWith({'tier': 'fee', 'feeMinor': 500, 'deadlineAt': _deadline}),
          now: now,
        ),
        isFalse,
      );
      expect(freeCancellationNow(_carWith(null), now: now), isTrue);
      expect(
        freeCancellationNow(carOfferWith(refundable: false), now: now),
        isFalse,
      );
    });

    // PM decision 21: stays use the server filter alone (refundable=true);
    // the app keeps every stay the server answers with.
    testWidgets('the stays filter reads "Refundable only" and shows what the '
        'server kept', (tester) async {
      _tall(tester);
      final late = Offer.fromJson({
        ..._hotelWith({'tier': 'late', 'feeMinor': 2500}).toJson(),
        'id': 'late',
        'title': 'Synthetic Late Stay',
      });
      final none = Offer.fromJson({
        ..._hotelWith({'tier': 'none'}).toJson(),
        'id': 'none',
        'title': 'Synthetic Closed Stay',
      });
      final free = _hotelWith({'tier': 'free', 'deadlineAt': _deadline});
      // The server's refundable=true answer is the free stay alone.
      final hotels = FakeHotelsRepository(
        (search) async => search.refundable ? [free] : [free, late, none],
      );
      final services = testServices(
        await testSession(),
        hotels: hotels,
        today: _tenBefore,
      );
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(
            body: HotelsPage(repository: hotels, clock: services.clock),
          ),
        ),
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
      expect(find.text('3 stays'), findsOneWidget);
      expect(find.text('Refundable'), findsNothing);
      await tester.tap(find.text('Refundable only'));
      await tester.pumpAndSettle();
      expect(hotels.searches.last.toQuery()['refundable'], 'true');
      expect(find.text('1 stay'), findsOneWidget);
      expect(find.text('Synthetic Late Stay'), findsNothing);
      expect(find.text('Synthetic Closed Stay'), findsNothing);
    });
  });

  group('deadline places', () {
    test('a missing or Etc/ zone reads local time', () {
      const at = '2027-02-05T15:00:00.000Z';
      expect(
        deadlineText({
          'cancellationDeadline': '2027-02-05T15:00:00',
          'cancellationDeadlineAt': at,
        }, at),
        'Fri, Feb 5, 2027 · 15:00 (local time)',
      );
      expect(
        deadlineText({
          'cancellationDeadline': '2027-02-05T15:00:00',
          'cancellationDeadlineAt': at,
          'cancellationTimeZone': 'Etc/UTC',
        }, at),
        'Fri, Feb 5, 2027 · 15:00 (local time)',
      );
      // Without the zone of its own, the pick-up counter's.
      expect(
        deadlineText({
          'cancellationDeadline': '2027-02-05T10:00:00',
          'cancellationDeadlineAt': at,
          'pickupZone': 'America/Toronto',
        }, at),
        'Fri, Feb 5, 2027 · 10:00 (Toronto time)',
      );
    });

    test('a flight deadline reads in the departure airport zone', () {
      const at = '2027-02-07T12:00:00.000Z';
      expect(
        deadlineText({
          'cancellationDeadline': '2027-02-07T07:00:00',
          'cancellationDeadlineAt': at,
          'segments': [
            {'origin': 'YYZ', 'departureTimeZone': 'America/Toronto'},
          ],
        }, at),
        'Sun, Feb 7, 2027 · 07:00 (Toronto time)',
      );
      expect(
        detailsZone({'timeZone': 'America/Belize', 'segments': []}),
        'America/Belize',
      );
      expect(detailsZone({'cancellationTimeZone': ''}), isNull);
      // Not a wall time for this instant: the device zone, with no place.
      expect(deadlineText(const {}, at), instantTime(at));
    });

    test('the ended sentence names free tiers and others plainly', () {
      expect(
        cancellationEndedSentence(
          const CancellationStatus(tier: 'free'),
          'Fri, Feb 5, 2027 · 10:00 (Toronto time)',
        ),
        _endedCarSentence,
      );
      expect(
        cancellationEndedSentence(
          const CancellationStatus(tier: 'fee'),
          'Fri, Feb 5, 2027 · 15:00 (Belize time)',
        ),
        'The cancellation deadline passed at Fri, Feb 5, 2027 · 15:00 (Belize time). Get a fresh quote to see the current terms.',
      );
    });
  });
}
