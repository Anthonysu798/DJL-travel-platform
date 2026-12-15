import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/cancellation.dart';
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/counter_picker_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/fixtures.dart';
import '../support/finders.dart' show keptText;

/// Regression tests for a cancellation tier that was read before its own
/// deadline and is shown after that deadline has passed (a results list
/// fetched at 09:55 and a car opened at 10:02, a receipt kept open), and for
/// counter zones shown as raw IANA ids. A passed deadline is never presented
/// as a promise, and zones always read as places.

/// The free-cancellation deadline in the shared car fixture:
/// Fri, Feb 5, 2027 · 10:00 Toronto time.
const _freeDeadline = '2027-02-05T15:00:00.000Z';

/// Five minutes after [_freeDeadline], in the device zone.
final _justAfter = DateTime.parse('2027-02-05T15:05:00Z').toLocal();

/// Five minutes before [_freeDeadline], in the device zone.
final _justBefore = DateTime.parse('2027-02-05T14:55:00Z').toLocal();

const _freeStatus = {
  'tier': 'free',
  'feeMinor': 0,
  'deadlineAt': _freeDeadline,
  'lateFeeMinor': 1500,
};

Offer _carWith(Map<String, dynamic>? cancellation) =>
    carOfferWith(details: {...carDetails(), 'cancellation': ?cancellation});

void _tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 5200);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  group('cancellationStatusOf with now', () {
    test('a tier whose deadline is still ahead is kept', () {
      final status = cancellationStatusOf({
        'cancellation': _freeStatus,
      }, now: _justBefore);
      expect(status?.tier, 'free');
    });

    test('a tier whose deadline has passed is dropped', () {
      expect(
        cancellationStatusOf({'cancellation': _freeStatus}, now: _justAfter),
        isNull,
      );
      // Exactly at the deadline the free window is over.
      expect(
        cancellationStatusOf({
          'cancellation': _freeStatus,
        }, now: DateTime.parse(_freeDeadline)),
        isNull,
      );
    });

    test('tier none has no deadline and is always kept', () {
      expect(
        cancellationStatusOf({
          'cancellation': {'tier': 'none'},
        }, now: _justAfter)?.tier,
        'none',
      );
    });

    test('an unreadable deadline is never shown', () {
      expect(
        cancellationStatusOf({
          'cancellation': {'tier': 'free', 'feeMinor': 0, 'deadlineAt': 'soon'},
        }, now: _justBefore),
        isNull,
      );
    });

    test('without now the tier is read as sent', () {
      expect(cancellationStatusOf({'cancellation': _freeStatus})?.tier, 'free');
    });

    test('stillAhead compares instants, failing closed', () {
      expect(stillAhead(_freeDeadline, _justBefore), isTrue);
      expect(stillAhead(_freeDeadline, _justAfter), isFalse);
      expect(stillAhead(null, _justBefore), isFalse);
      expect(stillAhead('later', _justBefore), isFalse);
    });
  });

  group('car result card', () {
    test('a stale free tier reads as ended, never the generic promise', () {
      final offer = _carWith(_freeStatus);
      expect(
        carResultCancellation(offer, now: _justBefore),
        'Free cancellation',
      );
      // PM decision 8: no date and no fee computed on the client.
      expect(
        carResultCancellation(offer, now: _justAfter),
        'Free cancellation has ended.',
      );
    });

    test(
      'a stale fee tier reads that the deadline has passed (decision 19)',
      () {
        final offer = _carWith({
          'tier': 'fee',
          'feeMinor': 2500,
          'deadlineAt': '2027-02-05T15:00:00.000Z',
        });
        expect(
          carResultCancellation(offer, now: _justAfter),
          'The cancellation deadline has passed.',
        );
        expect(
          resultCardEnded(const CancellationStatus(tier: 'fee')),
          cancellationDeadlineHasPassed,
        );
        expect(
          resultCardEnded(const CancellationStatus(tier: 'free')),
          freeCancellationHasEnded,
        );
      },
    );

    test('a tier none whose deadlineAt has passed reads that the deadline '
        'has passed, with no date, fee or refund (PM decision 26)', () {
      const none = {
        'tier': 'none',
        'feeMinor': 13221,
        'deadlineAt': _freeDeadline,
      };
      // Before its deadline the tier reads as it is: no refund now.
      expect(
        carResultCancellation(_carWith(none), now: _justBefore),
        'No refund if cancelled now',
      );
      final after = carResultCancellation(_carWith(none), now: _justAfter);
      expect(after, 'The cancellation deadline has passed.');
      expect(after, cancellationDeadlineHasPassed);
      expect(after, isNot(contains('USD')));
      expect(after, isNot(contains('Feb')));
      expect(after.toLowerCase(), isNot(contains('free')));
      // A prepaid rate keeps its own nonrefundable line.
      final prepaid = carOfferWith(
        refundable: false,
        details: {...carDetails(), 'cancellation': none},
      );
      expect(
        carResultCancellation(prepaid, now: _justAfter),
        'Prepaid, nonrefundable',
      );
    });

    test('the filter never keeps a car on a late tier read earlier', () {
      final late = _carWith({
        'tier': 'late',
        'feeMinor': 1500,
        'deadlineAt': '2027-02-06T15:00:00.000Z',
        'lateFeeMinor': 1500,
      });
      expect(freeCancellationNow(late, now: _justAfter), isFalse);
      expect(
        const CarFilters(freeCancellation: true).apply([late], now: _justAfter),
        isEmpty,
      );
    });
  });

  group('car details opened after the free deadline', () {
    Future<void> pump(WidgetTester tester, DateTime today) async {
      _tall(tester);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession(), today: today),
          home: OfferDetails(offer: _carWith(_freeStatus)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('before the deadline the dated free step is shown', (
      tester,
    ) async {
      await pump(tester, _justBefore);
      expect(
        keptText('Until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );
    });

    testWidgets('after it, the passed deadline reads as ended', (tester) async {
      await pump(tester, _justAfter);
      expect(find.textContaining('Until Fri, Feb 5, 2027'), findsNothing);
      expect(
        keptText(
          'Free cancellation ended at Fri, Feb 5, 2027 · 10:00 (Toronto time).',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Get a fresh quote to see the current terms.'),
        findsOneWidget,
      );
    });
  });

  group('hotel details opened after the fee deadline', () {
    testWidgets('the passed fee deadline is not shown', (tester) async {
      _tall(tester);
      final offer = Offer.fromJson({
        ...hotelOffer.toJson(),
        'details': {
          ...hotelOffer.details,
          'cancellationDeadline': '2027-02-05T15:00:00',
          'cancellationTimeZone': 'America/Belize',
          'cancellationDeadlineAt': '2027-02-05T21:00:00.000Z',
          'cancellation': {
            'tier': 'fee',
            'feeMinor': 2500,
            'deadlineAt': '2027-02-05T21:00:00.000Z',
          },
        },
      });
      await tester.pumpWidget(
        TestApp(
          services: testServices(
            await testSession(),
            today: DateTime.parse('2027-02-05T21:01:00Z').toLocal(),
          ),
          home: OfferDetails(offer: offer),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('fee until'), findsNothing);
      expect(
        keptText(
          'The cancellation deadline passed at Fri, Feb 5, 2027 · 15:00 (Belize time). Get a fresh quote to see the current terms.',
        ),
        findsOneWidget,
      );
      // PM decision 8: the ended fee tier counts as late, so the generic
      // terms are hidden too.
      expect(find.text(offer.terms), findsNothing);
    });
  });

  group('checkout quote read before the free deadline', () {
    testWidgets('shows the free step as ended once that deadline has passed', (
      tester,
    ) async {
      _tall(tester);
      final session = await testSession(signedInAs: 'traveler_A');
      final services = testServices(
        session,
        today: _justAfter,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async => carQuote,
          cancellation: CancellationStatus.fromJson(_freeStatus),
        ),
      );
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: CheckoutPage(
            session: session,
            repository: services.checkout,
            offer: carOffer,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Free until'), findsNothing);
      expect(
        keptText(
          'Free cancellation ended at Fri, Feb 5, 2027 · 10:00 (Toronto time). Get a fresh quote to see the current terms.',
        ),
        findsOneWidget,
      );
    });
  });

  group('confirmed receipt kept past its deadline', () {
    Future<void> pump(WidgetTester tester, Trip trip, DateTime today) async {
      _tall(tester);
      final session = await testSession(signedInAs: 'traveler_A');
      final trips = FakeTripsRepository(onGet: (_) async => trip);
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, trips: trips, today: today),
          home: ReceiptPage(session: session, repository: trips, initial: trip),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a stale free tier is not shown as Free until', (tester) async {
      final base = carTrip();
      await pump(
        tester,
        Trip.fromJson({
          ...base.toJson(),
          'details': {...base.details, 'cancellation': _freeStatus},
        }),
        _justAfter,
      );
      expect(find.textContaining('Free until'), findsNothing);
      expect(find.textContaining('Until Fri, Feb 5, 2027'), findsNothing);
      // The car timeline says it once; the receipt does not repeat it.
      expect(
        keptText(
          'Free cancellation ended at Fri, Feb 5, 2027 · 10:00 (Toronto time).',
        ),
        findsOneWidget,
      );
      // On a receipt the next step is the "Refresh status" action.
      expect(
        find.text('Refresh status to see the current terms.'),
        findsOneWidget,
      );
      expect(find.textContaining('Get a fresh quote'), findsNothing);
    });

    testWidgets('without a tier, a passed booked deadline is not shown', (
      tester,
    ) async {
      await pump(tester, carTrip(), _justAfter);
      expect(find.text('Cancel before'), findsNothing);
      expect(find.textContaining('Fri, Feb 5, 2027'), findsNothing);
    });

    testWidgets('without a tier, a booked deadline still ahead is shown', (
      tester,
    ) async {
      await pump(tester, carTrip(), _justBefore);
      expect(find.text('Cancel before'), findsOneWidget);
      expect(
        keptText('Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );
    });
  });

  test('Etc zones name no place and read as local time', () {
    expect(zonePlace('Etc/UTC'), 'local time');
    expect(zonePlace('Etc/GMT+5'), 'local time');
    expect(zonePlace('America/Argentina/Buenos_Aires'), 'Buenos Aires time');
  });

  group('counter picker', () {
    testWidgets('names each counter zone as a place, never an IANA id', (
      tester,
    ) async {
      _tall(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: CounterPickerPage(
            title: 'Pick-up location',
            counters: rentalLocations,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('YYZ · Toronto time'), findsOneWidget);
      expect(find.textContaining('America/'), findsNothing);
      expect(find.textContaining('Europe/'), findsNothing);
    });
  });
}
