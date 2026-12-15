// The words, groups and stub facts My Trips and the receipt are built from
// (docs/design/mobile.md 6.11 and 6.12).
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/trips/presentation/view_models/trip_groups.dart';
import 'package:djl_travel/features/trips/presentation/view_models/trip_labels.dart';
import 'package:djl_travel/features/trips/presentation/view_models/trip_stub_facts.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart'
    show TripSectionsState;
import 'package:djl_travel/ui/money.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';
import 'trip_fixtures.dart';

Trip _with(Trip base, Map<String, dynamic> changes) =>
    Trip.fromJson({...base.toJson(), ...changes});

Trip _details(Trip base, Map<String, dynamic> details) =>
    _with(base, {'details': details});

void main() {
  group('trip labels', () {
    test('every status reads in its exact words and tone', () {
      final expected = {
        'confirmed': ('Booking confirmed', DjlTone.success),
        'ticketed': ('Ticket issued', DjlTone.success),
        'pending': ('Booking confirmation pending', DjlTone.warning),
        'held': ('Booking under review', DjlTone.warning),
        'cancellation_pending': ('Cancellation pending', DjlTone.warning),
        'declined': ('Booking declined', DjlTone.error),
        'recovery_required': ('Booking needs attention', DjlTone.error),
        'cancelled': ('Booking cancelled', DjlTone.neutral),
        'archived': ('Booking status unavailable', DjlTone.neutral),
      };
      for (final MapEntry(key: status, value: (words, tone))
          in expected.entries) {
        final booking = trip(status: status);
        expect(tripStatus(booking), words, reason: status);
        expect(tripStatusTone(booking), tone, reason: status);
        expect(
          tripConfirmed(booking),
          status == 'confirmed' || status == 'ticketed',
        );
      }
      // A pending booking takes its kind's own label.
      expect(
        tripStatus(trip(kind: 'flight', status: 'pending')),
        'Ticket issuance pending',
      );
      expect(
        tripStatus(rentalTrip(status: 'pending')),
        'Rental confirmation pending',
      );
      expect(
        tripStatus(trip(kind: 'transfer', status: 'pending')),
        'Booking confirmation pending',
      );
    });

    test('every payment reads in its exact words and tone', () {
      final expected = {
        ('captured', 'confirmed'): ('Paid', DjlTone.success),
        ('authorized', 'pending'): ('Authorized', DjlTone.neutral),
        ('declined', 'declined'): ('Declined', DjlTone.error),
        ('voided', 'declined'): ('Authorization released', DjlTone.neutral),
        ('refunded', 'cancelled'): ('Refunded', DjlTone.neutral),
        ('not_started', 'declined'): ('No payment collected', DjlTone.neutral),
        ('not_started', 'held'): ('Pending', DjlTone.neutral),
        ('unknown', 'confirmed'): ('Awaiting update', DjlTone.neutral),
      };
      for (final MapEntry(key: (payment, status), value: (words, tone))
          in expected.entries) {
        final booking = trip(status: status, paymentStatus: payment);
        expect(paymentLabel(booking), words, reason: payment);
        expect(paymentTone(booking), tone, reason: payment);
      }
      expect(paymentDone(trip(paymentStatus: 'captured')), isTrue);
      expect(paymentDone(trip(paymentStatus: 'authorized')), isTrue);
      expect(paymentDone(trip(paymentStatus: 'not_started')), isFalse);
    });

    test('the refund state reads only what the server reports', () {
      expect(
        refundLabel(rentalTrip(refundStatus: 'pending')),
        'Refund pending',
      );
      expect(refundTone(rentalTrip(refundStatus: 'pending')), DjlTone.warning);
      expect(
        refundLabel(rentalTrip(refundStatus: 'settled')),
        'Refund settled',
      );
      expect(refundTone(rentalTrip(refundStatus: 'settled')), DjlTone.success);
      expect(refundLabel(rentalTrip()), isNull);
      expect(refundLabel(rentalTrip(refundStatus: 'estimated')), isNull);
    });

    test('the receipt tells the kind to strike a closed booking and that a '
        'pending one is unconfirmed; a live one is neither', () {
      final expected = {
        'cancelled': const TripSectionsState(cancelled: true),
        'declined': const TripSectionsState(cancelled: true),
        'failed': const TripSectionsState(cancelled: true),
        'pending': const TripSectionsState(pending: true),
        'held': const TripSectionsState(pending: true),
        'confirmed': TripSectionsState.live,
        'ticketed': TripSectionsState.live,
        // Struck as soon as the trip is cancelled (PM decision 120).
        'cancellation_pending': const TripSectionsState(cancelled: true),
        'recovery_required': TripSectionsState.live,
        'archived': TripSectionsState.live,
      };
      for (final MapEntry(key: status, value: state) in expected.entries) {
        expect(tripSectionsState(trip(status: status)), state, reason: status);
      }
    });
  });

  group('My Trips groups (the web rule, PM decision 61)', () {
    // Thu, Jan 7, 2027, 09:00 on the device; the web compares start dates
    // with the UTC date.
    final now = DateTime(2027, 1, 7, 9);

    test('closed, upcoming, past and other, each trip once', () {
      final ledger = TripLedger.of(ledgerTrips(), now);
      expect(ledger.groups.keys, [
        TripGroup.upcoming,
        TripGroup.past,
        TripGroup.closed,
      ]);
      expect(ledger.groups[TripGroup.upcoming]!.map((t) => t.title), [
        'The Harbourfront',
        'Synthetic Air 101',
        'Yorkville Court',
      ]);
      expect(
        ledger.groups[TripGroup.past]!.single.title,
        'Coal Harbour Suites',
      );
      expect(ledger.groups[TripGroup.closed]!.single.kind, 'car');
      expect(ledger.next?.title, 'The Harbourfront');
      expect(ledger.isEmpty, isFalse);
      expect(TripGroup.values.map((group) => group.label), [
        'Upcoming',
        'Past',
        'Cancelled and declined',
        'Other bookings',
      ]);
    });

    test('the day turns over at midnight UTC, as on the web', () {
      // 02:00 UTC on Fri, Jan 8 is still Thu, Jan 7 in the Americas.
      final instant = DateTime.utc(2027, 1, 8, 2);
      final friday = stayTrip(id: 'friday', startDate: '2027-01-08');
      final thursday = stayTrip(id: 'thursday', startDate: '2027-01-07');
      for (final now in [instant, instant.toLocal()]) {
        final ledger = TripLedger.of([thursday, friday], now);
        expect(ledger.groups[TripGroup.upcoming]!.single.id, 'friday');
        expect(ledger.groups[TripGroup.past]!.single.id, 'thursday');
      }
    });

    test('cancelled, failed and declined are closed whatever their date', () {
      final ledger = TripLedger.of([
        stayTrip(id: 'cancelled', status: 'cancelled', startDate: '2027-04-01'),
        stayTrip(id: 'failed', status: 'failed', startDate: '2027-05-01'),
        stayTrip(id: 'declined', status: 'declined', startDate: '2026-01-01'),
        stayTrip(id: 'undated', status: 'declined', startDate: ''),
        stayTrip(
          id: 'cancelling',
          status: 'cancellation_pending',
          startDate: '2027-02-01',
        ),
      ], now);
      expect(ledger.groups[TripGroup.closed]!.map((t) => t.id), [
        'failed',
        'cancelled',
        'declined',
        'undated',
      ]);
      // A cancellation still on its way keeps its date group.
      expect(ledger.groups[TripGroup.upcoming]!.single.id, 'cancelling');
      expect(ledger.next?.id, 'cancelling');
    });

    test('a trip without a start date is listed under Other bookings', () {
      final undated = trip(id: 'undated');
      final ledger = TripLedger.of([undated, trip(id: 'second')], now);
      expect(ledger.groups.keys.single, TripGroup.other);
      expect(ledger.groups[TripGroup.other]!.map((t) => t.id), [
        'undated',
        'second',
      ]);
      expect(ledger.next, isNull);
      expect(tripStartDate(undated), '');
      expect(TripLedger.of(const [], now).isEmpty, isTrue);
    });

    test('ties keep the server order', () {
      final ledger = TripLedger.of([
        stayTrip(id: 'b', startDate: '2027-02-01'),
        stayTrip(id: 'a', startDate: '2027-02-01'),
        stayTrip(id: 'c', startDate: '2027-01-20'),
      ], now);
      expect(ledger.groups[TripGroup.upcoming]!.map((t) => t.id), [
        'c',
        'b',
        'a',
      ]);
    });

    test('a later page joins the list once, keeping each trip in place', () {
      final first = [stayTrip(id: 'one'), fareTrip(id: 'two')];
      final again = stayTrip(id: 'one', status: 'cancelled', version: 2);
      final merged = mergeTrips(first, [again, rentalTrip(id: 'three')]);
      expect(merged.map((t) => t.id), ['one', 'two', 'three']);
      expect(merged.first.status, 'cancelled');
    });
  });

  group('trip stub facts', () {
    test('a stay reads its dates, nights, destination and room', () {
      final facts = TripStubFacts.of(stayTrip());
      expect(facts.from, 'Jan 8');
      expect(facts.to, 'Jan 10');
      expect(facts.span, '2 nights');
      expect(facts.codes, isFalse);
      expect(facts.detail, isNull);
      expect(facts.meta, 'Toronto · Lake View King');
      expect(facts.hasRoute, isTrue);
    });

    test('a stay without nights counts them from its dates', () {
      final base = stayTrip();
      final facts = TripStubFacts.of(
        _details(base, {
          ...base.details,
          'nights': null,
          'endDate': '2027-01-09',
        }),
      );
      expect(facts.span, '1 night');
      final bare = TripStubFacts.of(trip());
      expect(bare.hasRoute, isFalse);
      expect(bare.meta, isNull);
    });

    test('a flight reads its first leg', () {
      final facts = TripStubFacts.of(fareTrip());
      expect(facts.from, 'YYZ');
      expect(facts.to, 'BZE');
      expect(facts.span, '4 h 55 min');
      expect(facts.codes, isTrue);
      expect(facts.detail, 'Depart 08:10 · Nonstop · Economy');
      expect(facts.meta, 'Trip total');
      expect(
        TripStubFacts.of(fareTrip(stops: 1)).detail,
        'Depart 08:10 · 1 stop · MIA · Economy',
      );
      final twoStops = fareTrip();
      final legs = twoStops.details['segments'] as List;
      final leg = {...legs.first as Map<String, dynamic>, 'stops': 2};
      expect(
        TripStubFacts.of(
          _details(twoStops, {
            ...twoStops.details,
            'segments': [leg],
          }),
        ).detail,
        'Depart 08:10 · 2 stops · Economy',
      );
    });

    test('a flight without segments falls back to its route', () {
      final facts = TripStubFacts.of(
        _details(fareTrip(), {'origin': 'YYZ', 'destination': 'BZE'}),
      );
      expect(facts.from, 'YYZ');
      expect(facts.to, 'BZE');
      expect(facts.span, isNull);
      expect(facts.hasRoute, isFalse);
      expect(facts.detail, isNull);
    });

    test('a rental reads its counters and days', () {
      final facts = TripStubFacts.of(rentalTrip());
      expect(facts.from, 'YYZ');
      expect(facts.to, 'YYZ');
      expect(facts.span, '3 days');
      expect(facts.detail, 'Pick-up 10:00 · Maple Drive');
      expect(facts.meta, 'Rental total');
      final oneDay = rentalTrip();
      expect(
        TripStubFacts.of(
          _details(oneDay, {...oneDay.details, 'rentalDays': 1}),
        ).span,
        '1 day',
      );
      expect(TripStubFacts.of(_details(oneDay, const {})).detail, isNull);
    });

    test('a kind this build cannot show has no route row', () {
      final facts = TripStubFacts.of(transferTrip());
      expect(facts.hasRoute, isFalse);
      expect(facts.meta, isNull);
    });

    test('the date gutter reads the start date, or nothing', () {
      final day = tripDay(stayTrip());
      expect(day.month, 'Jan');
      expect(day.day, '8');
      expect(day.weekday, 'Fri');
      expect(day.line, 'Fri, Jan 8');
      expect(tripDay(trip()).line, '');
      expect(parseTripDate('2027-13-01'), isNull);
      expect(parseTripDate('soon'), isNull);
      expect(parseTripDate(null), isNull);
      expect(monthDay(DateTime.utc(2027, 3, 12)), 'Mar 12');
    });
  });
}
