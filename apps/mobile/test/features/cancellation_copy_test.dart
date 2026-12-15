import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/cars/data/cars_repository.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_kind_view.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/shared/widgets/retry_wait.dart';
import 'package:djl_travel/core/retry_gate.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/finders.dart' as finders;
import '../support/fixtures.dart';

/// Matches any raw IANA zone id, ISO calendar date or "(UTC)" label: none of
/// them may reach a traveler.
final _rawCopy = RegExp(r'[A-Z][a-z]+/[A-Za-z_]+|\d{4}-\d{2}-\d{2}|\(UTC\)');

List<String> _allText(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(find.byType(Text)))
    text.data ?? text.textSpan?.toPlainText() ?? '',
];

void _expectNoRawCopy(WidgetTester tester) {
  for (final text in _allText(tester)) {
    expect(_rawCopy.hasMatch(text), isFalse, reason: text);
  }
}

void main() {
  group('travel format', () {
    test('calendar dates read as human dates', () {
      expect(humanDate('2027-02-06'), 'Sat, Feb 6, 2027');
      expect(humanDate('2026-12-31'), 'Thu, Dec 31, 2026');
      expect(humanDate('2028-02-29'), 'Tue, Feb 29, 2028');
      expect(humanDay(DateTime(2027, 2, 14, 23, 30)), 'Sun, Feb 14, 2027');
    });

    test('text that is not a date is returned as sent', () {
      expect(humanDate('soon'), 'soon');
      expect(humanDate('2027-13-01'), '2027-13-01');
      expect(formatLocalTime('later'), 'later');
    });

    test('wall times are human, 24-hour and never show the offset', () {
      expect(
        formatLocalTime('2027-02-06T10:00:00'),
        'Sat, Feb 6, 2027 · 10:00',
      );
      expect(formatLocalTime('2027-02-07T18:05'), 'Sun, Feb 7, 2027 · 18:05');
      expect(
        formatLocalTime('2027-02-07T08:10:00-05:00'),
        'Sun, Feb 7, 2027 · 08:10',
      );
      expect(formatLocalTime('2027-02-06'), 'Sat, Feb 6, 2027');
    });

    test('UTC instants show in the device zone, with no zone label', () {
      const instant = '2027-01-07T15:15:00Z';
      final local = DateTime.parse(instant).toLocal();
      final expected =
          '${humanDay(local)} · ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
      expect(instantTime(instant), expected);
      expect(formatLocalTime(instant), expected);
      expect(instantTime(instant), isNot(contains('UTC')));
      expect(instantTime('not an instant'), 'not an instant');
    });

    test('zones read as places', () {
      expect(zonePlace('America/Toronto'), 'Toronto time');
      expect(zonePlace('America/Argentina/Buenos_Aires'), 'Buenos Aires time');
      expect(zonePlace('Europe/London'), 'London time');
      expect(zonePlace(null), 'local time');
      expect(zonePlace('UTC'), 'local time');
      expect(zonePlace('America/'), 'local time');
    });

    test('money always carries its ISO currency code', () {
      expect(money(1500, 'USD'), 'USD 15.00');
      expect(money(20000, 'CAD'), 'CAD 200.00');
      expect(money(5, 'USD'), 'USD 0.05');
    });
  });

  group('pick-up copy', () {
    test('the server spelling "pickup" is shown as "pick-up"', () {
      expect(
        pickUpCopy('Choose a pickup location.'),
        'Choose a pick-up location.',
      );
      expect(
        pickUpCopy('Pickup counters are open 07:00–23:00 local time.'),
        'Pick-up counters are open 07:00–23:00 local time.',
      );
      expect(pickUpCopy('pickupDate'), 'pickupDate');
    });

    test('old and new server spellings are both trusted, as pick-up', () {
      for (final message in [
        'Choose a supported pickup location.',
        'Choose a supported pick-up location.',
      ]) {
        final failure = TravelFailure.fromResponse(400, {
          'error': {'code': 'INVALID_ROUTE', 'message': message},
        });
        expect(failure.message, 'Choose a supported pick-up location.');
      }
      final untrusted = TravelFailure.fromResponse(400, {
        'error': {'code': 'INVALID_ROUTE', 'message': 'pickup at evil.test'},
      });
      expect(untrusted.message, isNot(contains('evil')));
    });
  });

  group('cancellationStatusOf', () {
    test('reads a well-formed tier and refuses malformed ones', () {
      expect(
        cancellationStatusOf({
          'cancellation': {'tier': 'late', 'feeMinor': 1500},
        })?.tierValue,
        CancellationTier.late,
      );
      for (final details in <Object?>[
        null,
        'details',
        <String, dynamic>{},
        {'cancellation': 'free'},
        {
          'cancellation': {'tier': 1},
        },
        {
          'cancellation': {'tier': 'free', 'feeMinor': 'zero'},
        },
      ]) {
        expect(cancellationStatusOf(details), isNull, reason: '$details');
      }
    });

    test('a malformed tier never hides the car details', () {
      final car = carDetailsOf({
        ...carDetails(),
        'cancellation': {'tier': 4},
      });
      expect(car, isNotNull);
      expect(car!.vehicleName, 'Kia Rio or similar');
    });
  });

  group('car result cancellation', () {
    Offer withTier(Map<String, dynamic>? tier, {bool refundable = true}) =>
        carOfferWith(
          refundable: refundable,
          details: {
            ...carDetails(refundable: refundable),
            'cancellation': ?tier,
          },
        );

    test('each server tier has its own line; no tier states the terms', () {
      expect(
        carResultCancellation(withTier({'tier': 'free', 'feeMinor': 0})),
        'Free cancellation',
      );
      expect(
        carResultCancellation(
          withTier({'tier': 'late', 'feeMinor': 1500, 'lateFeeMinor': 1500}),
        ),
        'Free cancellation has ended · USD 15.00 to cancel',
      );
      expect(
        carResultCancellation(withTier({'tier': 'none'})),
        'No refund if cancelled now',
      );
      expect(
        carResultCancellation(withTier(null)),
        'Free cancellation until 24 hours before pick-up',
      );
      expect(
        carResultCancellation(withTier({'tier': 'none'}, refundable: false)),
        'Prepaid, nonrefundable',
      );
    });

    test('the free cancellation filter follows the server tier', () {
      expect(freeCancellationNow(withTier({'tier': 'free'})), isTrue);
      expect(freeCancellationNow(withTier(null)), isTrue);
      expect(freeCancellationNow(withTier({'tier': 'late'})), isFalse);
      expect(freeCancellationNow(withTier({'tier': 'none'})), isFalse);
      expect(
        freeCancellationNow(withTier({'tier': 'free'}, refundable: false)),
        isFalse,
      );
      final filtered = const CarFilters(freeCancellation: true).apply([
        withTier({'tier': 'late'}),
        withTier({'tier': 'free'}),
      ]);
      expect(filtered, hasLength(1));
    });

    testWidgets('a late-tier result card makes no free promise', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CarResult(
              offer: withTier({
                'tier': 'late',
                'feeMinor': 1500,
                'lateFeeMinor': 1500,
              }),
              onTap: () {},
            ),
          ),
        ),
      );
      expect(
        finders.keptText('Free cancellation has ended · USD 15.00 to cancel'),
        findsOneWidget,
      );
      expect(find.text('Free cancellation'), findsNothing);
    });
  });

  group('hotel and flight offers', () {
    Future<void> pumpDetails(WidgetTester tester, Offer offer) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 2600);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession()),
          home: OfferDetails(offer: offer),
        ),
      );
      await tester.pumpAndSettle();
    }

    Offer hotelWith({Map<String, dynamic>? cancellation, bool dated = true}) =>
        Offer.fromJson({
          ...hotelOffer.toJson(),
          'details': {
            ...hotelOffer.details,
            'timeZone': 'America/Belize',
            'localCheckInTime': '15:00',
            'localCheckOutTime': '11:00',
            if (dated) ...{
              'cancellationDeadline': '2027-02-05T15:00:00',
              'cancellationTimeZone': 'America/Belize',
              'cancellationDeadlineAt': '2027-02-05T21:00:00.000Z',
            },
            'cancellation': ?cancellation,
          },
        });

    testWidgets('stay dates are human with the property place', (tester) async {
      await pumpDetails(tester, hotelWith());
      expect(finders.spoken('Sat, Feb 6, 2027 · 15:00'), findsOneWidget);
      expect(finders.spoken('Mon, Feb 8, 2027 · 11:00'), findsOneWidget);
      expect(find.text('Belize time'), findsOneWidget);
      _expectNoRawCopy(tester);
    });

    testWidgets('tier fee: the fee until the deadline in hotel time', (
      tester,
    ) async {
      await pumpDetails(
        tester,
        hotelWith(
          cancellation: {
            'tier': 'fee',
            'feeMinor': 2500,
            'deadlineAt': '2027-02-05T21:00:00.000Z',
          },
        ),
      );
      expect(find.text('Cancellation'), findsOneWidget);
      expect(
        finders.keptText(
          'USD 25.00 fee until Fri, Feb 5, 2027 · 15:00 (Belize time)',
        ),
        findsOneWidget,
      );
      expect(find.text('Cancel before'), findsNothing);
      _expectNoRawCopy(tester);
    });

    testWidgets('tier free: free until the deadline', (tester) async {
      await pumpDetails(
        tester,
        hotelWith(
          cancellation: {
            'tier': 'free',
            'feeMinor': 0,
            'deadlineAt': '2027-02-05T21:00:00.000Z',
          },
        ),
      );
      expect(
        finders.keptText('Free until Fri, Feb 5, 2027 · 15:00 (Belize time)'),
        findsOneWidget,
      );
    });

    testWidgets('tier none after the deadline: no dated promise', (
      tester,
    ) async {
      await pumpDetails(
        tester,
        hotelWith(cancellation: {'tier': 'none'}, dated: false),
      );
      expect(find.text(closedRefundableRate), findsOneWidget);
      expect(find.textContaining('until'), findsNothing);
    });

    testWidgets('tier late: the fee and that free cancellation has ended', (
      tester,
    ) async {
      await pumpDetails(
        tester,
        hotelWith(
          cancellation: {
            'tier': 'late',
            'feeMinor': 2500,
            'deadlineAt': '2027-02-06T21:00:00.000Z',
          },
          dated: false,
        ),
      );
      expect(find.text('Free cancellation has ended.'), findsOneWidget);
      expect(find.textContaining('USD 25.00 fee until'), findsOneWidget);
      expect(find.textContaining('Free until'), findsNothing);
    });

    testWidgets('without a server tier only the terms are shown, never a '
        'deadline that may have passed', (tester) async {
      await pumpDetails(tester, hotelWith());
      expect(find.text(hotelOffer.terms), findsOneWidget);
      expect(find.text('Cancel before'), findsNothing);
      expect(find.text('Cancellation'), findsNothing);
      expect(find.textContaining('Fri, Feb 5'), findsNothing);
    });

    testWidgets('an unknown tier is not guessed', (tester) async {
      await pumpDetails(
        tester,
        hotelWith(cancellation: {'tier': 'partial', 'feeMinor': 100}),
      );
      expect(find.text('Cancellation'), findsNothing);
    });

    testWidgets('flight times are human and zones are places', (tester) async {
      final flight = Offer.fromJson({
        ...flightOffer.toJson(),
        'details': {
          ...flightOffer.details,
          'segments': [
            {
              ...(flightOffer.details['segments'] as List).single
                  as Map<String, dynamic>,
              'departureTimeZone': 'America/Toronto',
              'arrivalTimeZone': 'America/Belize',
            },
          ],
        },
      });
      await pumpDetails(tester, flight);
      expect(finders.spoken('Depart Sun, Feb 7, 2027 · 08:10'), findsOneWidget);
      expect(finders.spoken('Arrive Sun, Feb 7, 2027 · 12:05'), findsOneWidget);
      expect(find.text('Toronto time'), findsOneWidget);
      expect(find.text('Belize time'), findsOneWidget);
      _expectNoRawCopy(tester);
    });

    test('the default deadline falls back to the device zone', () {
      const view = HotelKindView();
      final local = DateTime.parse('2027-02-05T21:00:00Z').toLocal();
      expect(
        view.cancellationDeadline(const {}, 'fee', '2027-02-05T21:00:00Z'),
        startsWith(humanDay(local)),
      );
      expect(const FlightKindView().icon, isNotNull);
    });
  });

  group('car trip receipt', () {
    Future<void> pumpReceipt(WidgetTester tester, Trip trip) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 2600);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final session = await testSession(signedInAs: 'traveler_A');
      final trips = FakeTripsRepository(onGet: (_) async => trip);
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, trips: trips),
          home: ReceiptPage(session: session, repository: trips, initial: trip),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final status in ['pending', 'held']) {
      testWidgets('a $status rental hides the cancellation timeline', (
        tester,
      ) async {
        final base = carTrip(status: status);
        await pumpReceipt(
          tester,
          Trip.fromJson({
            ...base.toJson(),
            'details': {
              ...base.details,
              'cancellation': {
                'tier': 'free',
                'feeMinor': 0,
                'deadlineAt': '2027-02-05T15:00:00.000Z',
                'lateFeeMinor': 1500,
              },
            },
          }),
        );
        // The Cancellation document keeps its slot with the terms (PM
        // decision 120): its heading once; the timeline stays hidden.
        expect(find.text('Cancellation'), findsOneWidget);
        expect(find.text('Free cancellation'), findsNothing);
        expect(find.text('Cancelling now'), findsNothing);
        expect(find.text('USD 15.00 fee'), findsNothing);
        // The rental itself is still described.
        expect(find.text('Deposit held at the counter'), findsOneWidget);
        _expectNoRawCopy(tester);
      });
    }

    testWidgets('a confirmed rental shows its timeline in counter time', (
      tester,
    ) async {
      final base = carTrip();
      await pumpReceipt(
        tester,
        Trip.fromJson({
          ...base.toJson(),
          'details': {
            ...base.details,
            'cancellation': {
              'tier': 'free',
              'feeMinor': 0,
              'deadlineAt': '2027-02-05T15:00:00.000Z',
              'lateFeeMinor': 1500,
            },
          },
        }),
      );
      expect(find.text('Cancellation'), findsOneWidget);
      expect(
        finders.keptText('Until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );
      expect(
        finders.keptText('Free until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );
      _expectNoRawCopy(tester);
    });
  });

  group('Retry-After beside a second control', () {
    testWidgets('a quiet copy is readable but never a live region', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final gate = RetryGate()..hold(const Duration(seconds: 3));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [RetryWait(gate, announce: false), RetryWait(gate)],
            ),
          ),
        ),
      );
      List<SemanticsNode> nodes() => [
        for (final element in find.bySemanticsLabel(retryWaitLabel).evaluate())
          tester.getSemantics(find.byWidget(element.widget)),
      ];
      expect(nodes(), hasLength(2));
      for (final node in nodes()) {
        expect(node.label, retryWaitLabel);
        expect(node.value, 'Try again in 3 seconds.');
      }
      expect(
        nodes()
            .where((n) => n.getSemanticsData().flagsCollection.isLiveRegion)
            .length,
        1,
      );
      await tester.pump(const Duration(seconds: 1));
      // The live label never changes, so it is announced only once.
      for (final node in nodes()) {
        expect(node.label, retryWaitLabel);
        expect(node.value, 'Try again in 2 seconds.');
      }
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const ValueKey('retry-wait-quiet')), findsNothing);
      gate.dispose();
      semantics.dispose();
    });
  });
}
