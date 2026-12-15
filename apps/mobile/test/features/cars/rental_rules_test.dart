import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/cars/domain/rental_rules.dart';
import 'package:flutter_test/flutter_test.dart';

RentalLocation at(String code) => rentalLocation(code)!;

/// 2027-01-07 09:00 in Toronto.
final now = DateTime.utc(2027, 1, 7, 14);

RentalRequest request({
  String pickup = 'YYZ',
  String? dropoff,
  DateTime? pickupDate,
  String pickupTime = '10:00',
  DateTime? dropoffDate,
  String dropoffTime = '10:00',
  DriverAgeBand? driverAge = DriverAgeBand.age25To69,
}) => RentalRequest(
  pickup: at(pickup),
  dropoff: at(dropoff ?? pickup),
  pickupDate: pickupDate ?? DateTime(2027, 2, 6),
  pickupTime: pickupTime,
  dropoffDate: dropoffDate ?? DateTime(2027, 2, 9),
  dropoffTime: dropoffTime,
  driverAge: driverAge,
);

void main() {
  group('CounterZone', () {
    final toronto = at('YYZ').zone;
    final london = at('LHR').zone;
    final belize = at('BZE').zone;

    test('North American daylight time starts and ends on the 2007 rules', () {
      // 2027: second Sunday in March is the 14th, first in November the 7th.
      expect(
        toronto.offsetAt(DateTime.utc(2027, 3, 14, 6, 59)),
        const Duration(hours: -5),
      );
      expect(
        toronto.offsetAt(DateTime.utc(2027, 3, 14, 7)),
        const Duration(hours: -4),
      );
      expect(
        toronto.offsetAt(DateTime.utc(2027, 11, 7, 5, 59)),
        const Duration(hours: -4),
      );
      expect(
        toronto.offsetAt(DateTime.utc(2027, 11, 7, 6)),
        const Duration(hours: -5),
      );
      expect(
        at('YVR').zone.offsetAt(DateTime.utc(2027, 7, 1)),
        const Duration(hours: -7),
      );
    });

    test('European summer time follows the last Sundays at 01:00 UTC', () {
      expect(london.offsetAt(DateTime.utc(2027, 3, 28, 0, 59)), Duration.zero);
      expect(
        london.offsetAt(DateTime.utc(2027, 3, 28, 1)),
        const Duration(hours: 1),
      );
      expect(
        london.offsetAt(DateTime.utc(2027, 10, 31, 0, 59)),
        const Duration(hours: 1),
      );
      expect(london.offsetAt(DateTime.utc(2027, 10, 31, 1)), Duration.zero);
    });

    test('Belize keeps standard time all year', () {
      for (final month in [1, 4, 7, 10]) {
        expect(
          belize.offsetAt(DateTime.utc(2027, month, 15)),
          const Duration(hours: -6),
        );
      }
      expect(
        belize.instantOf(DateTime.utc(2027, 7, 1, 10)),
        DateTime.utc(2027, 7, 1, 16),
      );
    });

    test('Vancouver and Calgary keep UTC-7 and UTC-6 all year, as the API '
        'does', () {
      // Regression: the API (Node, tzdata 2026e) has British Columbia on
      // permanent UTC-7 and Alberta on permanent UTC-6 from November 2026.
      // The client used to apply PST/MST plus North American daylight time,
      // an hour off every winter.
      final vancouver = at('YVR').zone;
      final calgary = at('YYC').zone;
      for (final instant in [
        DateTime.utc(2026, 12, 7, 12),
        DateTime.utc(2027, 1, 15),
        DateTime.utc(2027, 3, 14, 12),
        DateTime.utc(2027, 7, 1),
        DateTime.utc(2027, 11, 7, 12),
        DateTime.utc(2028, 1, 15),
      ]) {
        expect(
          vancouver.offsetAt(instant),
          const Duration(hours: -7),
          reason: '$instant',
        );
        expect(
          calgary.offsetAt(instant),
          const Duration(hours: -6),
          reason: '$instant',
        );
      }
      expect(
        vancouver.instantOf(DateTime.utc(2027, 1, 13, 8)),
        DateTime.utc(2027, 1, 13, 15),
      );
      // No wall time is skipped in March any more.
      expect(vancouver.instantOf(DateTime.utc(2027, 3, 14, 2, 30)), isNotNull);
    });

    test('wall times convert to instants and back', () {
      final winter = toronto.instantOf(DateTime.utc(2027, 2, 6, 10))!;
      expect(winter, DateTime.utc(2027, 2, 6, 15));
      expect(toronto.wallTime(winter), DateTime.utc(2027, 2, 6, 10));
      final summer = london.instantOf(DateTime.utc(2027, 7, 1, 10))!;
      expect(summer, DateTime.utc(2027, 7, 1, 9));
    });

    test(
      'a skipped wall time has no instant; a repeated one takes the first',
      () {
        expect(toronto.instantOf(DateTime.utc(2027, 3, 14, 2, 30)), isNull);
        expect(london.instantOf(DateTime.utc(2027, 3, 28, 1, 30)), isNull);
        expect(
          toronto.instantOf(DateTime.utc(2027, 11, 7, 1, 30)),
          DateTime.utc(2027, 11, 7, 5, 30),
        );
      },
    );
  });

  group('rental locations', () {
    test('the eight counters of the spec, with their zones and countries', () {
      expect(rentalLocations.map((location) => location.code), [
        'YYZ',
        'YVR',
        'YYC',
        'YUL',
        'BZE',
        'JFK',
        'MIA',
        'LHR',
      ]);
      expect(at('YYC').zone.id, 'America/Edmonton');
      expect(at('MIA').country, 'US');
      expect(rentalLocation('LGA'), isNull);
      expect(at('YVR').matches('vancouver'), isTrue);
      expect(at('YVR').matches(' yvr '), isTrue);
      expect(at('YVR').matches('miami'), isFalse);
      expect(at('YVR').matches(''), isTrue);
    });

    test('time slots cover counter hours every 30 minutes', () {
      expect(counterTimeSlots.first, '07:00');
      expect(counterTimeSlots.last, '23:00');
      expect(counterTimeSlots, hasLength(33));
      expect(counterTimeSlots.every(RentalRules.withinCounterHours), isTrue);
    });
  });

  group('RentalRules', () {
    test('a valid round-trip request has no problems', () {
      final valid = request();
      expect(RentalRules.check(valid, now: now).isEmpty, isTrue);
      expect(valid.rentalDays, 3);
      expect(valid.oneWay, isFalse);
    });

    test('pickup must be in the future at the counter', () {
      // 09:00 in Toronto: 08:30 has passed, 09:30 has not.
      final past = request(
        pickupDate: DateTime(2027, 1, 7),
        pickupTime: '08:30',
      );
      expect(
        RentalRules.check(past, now: now).pickupWhen,
        RentalRules.futurePickup,
      );
      final soon = request(
        pickupDate: DateTime(2027, 1, 7),
        pickupTime: '09:30',
        dropoffDate: DateTime(2027, 1, 8),
      );
      expect(RentalRules.check(soon, now: now).pickupWhen, isNull);
      // The same wall time in Vancouver (two hours behind) is still ahead.
      final west = request(
        pickup: 'YVR',
        pickupDate: DateTime(2027, 1, 7),
        pickupTime: '08:30',
        dropoffDate: DateTime(2027, 1, 8),
      );
      expect(RentalRules.check(west, now: now).pickupWhen, isNull);
    });

    test('pickup must fall within counter hours 07:00–23:00', () {
      for (final time in ['06:59', '23:01', '23:30', '00:00']) {
        expect(
          RentalRules.check(request(pickupTime: time), now: now).pickupWhen,
          RentalRules.counterHours,
          reason: time,
        );
      }
      for (final time in ['07:00', '23:00']) {
        expect(
          RentalRules.check(request(pickupTime: time), now: now).pickupWhen,
          isNull,
          reason: time,
        );
      }
      expect(
        RentalRules.check(request(pickupTime: '7:00'), now: now).pickupWhen,
        RentalRules.counterHours,
      );
    });

    test('drop-off must be after pickup', () {
      final same = request(dropoffDate: DateTime(2027, 2, 6));
      expect(
        RentalRules.check(same, now: now).dropoffWhen,
        RentalRules.dropoffOrder,
      );
      final before = request(
        dropoffDate: DateTime(2027, 2, 6),
        dropoffTime: '09:30',
      );
      expect(
        RentalRules.check(before, now: now).dropoffWhen,
        RentalRules.dropoffOrder,
      );
      final malformed = request(dropoffTime: 'noon');
      expect(
        RentalRules.check(malformed, now: now).dropoffWhen,
        RentalRules.dropoffOrder,
      );
    });

    test('a rental lasts 1 to 30 started days', () {
      final thirty = request(dropoffDate: DateTime(2027, 3, 8));
      expect(thirty.rentalDays, 30);
      expect(RentalRules.check(thirty, now: now).dropoffWhen, isNull);
      final oneMinuteOver = request(
        dropoffDate: DateTime(2027, 3, 8),
        dropoffTime: '10:01',
      );
      expect(oneMinuteOver.rentalDays, 31);
      expect(
        RentalRules.check(oneMinuteOver, now: now).dropoffWhen,
        RentalRules.rentalLength,
      );
      final short = request(
        dropoffDate: DateTime(2027, 2, 6),
        dropoffTime: '12:00',
      );
      expect(short.rentalDays, 1);
      expect(RentalRules.check(short, now: now).isEmpty, isTrue);
    });

    test('rental days match the API for western Canadian counters', () {
      // Each of these was checked against the live API, which accepts it.
      // Toronto 10:00 (UTC-5) to Vancouver 08:00 (UTC-7) three days later
      // is exactly 72 hours: 3 days, not 4.
      final westbound = request(
        dropoff: 'YVR',
        pickupDate: DateTime(2027, 1, 10),
        dropoffDate: DateTime(2027, 1, 13),
        dropoffTime: '08:00',
      );
      expect(westbound.rentalDays, 3);
      // 30 days in Vancouver or Calgary across early November is exactly
      // 720 hours: allowed, not refused as 31 days.
      for (final counter in ['YVR', 'YYC']) {
        final autumn = request(
          pickup: counter,
          pickupDate: DateTime(2027, 10, 10),
          dropoffDate: DateTime(2027, 11, 9),
        );
        expect(autumn.rentalDays, 30, reason: counter);
        expect(
          RentalRules.check(autumn, now: now).isEmpty,
          isTrue,
          reason: counter,
        );
      }
      // Toronto 10:00 to Vancouver 08:00 thirty days later is 720 hours.
      final longWest = request(
        dropoff: 'YVR',
        pickupDate: DateTime(2027, 1, 10),
        dropoffDate: DateTime(2027, 2, 9),
        dropoffTime: '08:00',
      );
      expect(RentalRules.check(longWest, now: now).isEmpty, isTrue);
      // ...and the same rental one hour later is refused, as the API does.
      final tooLong = request(
        pickup: 'YVR',
        pickupDate: DateTime(2027, 3, 10),
        dropoffDate: DateTime(2027, 4, 9),
        dropoffTime: '11:00',
      );
      expect(
        RentalRules.check(tooLong, now: now).dropoffWhen,
        RentalRules.rentalLength,
      );
    });

    test('rental days count real elapsed time across zones', () {
      // Toronto 10:00 to Vancouver 10:00 three days later is 74 hours.
      final westbound = request(dropoff: 'YVR');
      expect(westbound.oneWay, isTrue);
      expect(westbound.rentalDays, 4);
      // Vancouver 10:00 to Toronto 12:00 the next day is 24 hours.
      final eastbound = request(
        pickup: 'YVR',
        dropoff: 'YYZ',
        dropoffDate: DateTime(2027, 2, 7),
        dropoffTime: '12:00',
      );
      expect(eastbound.rentalDays, 1);
    });

    test('a one-way rental stays in the pickup country', () {
      expect(
        RentalRules.check(request(dropoff: 'YUL'), now: now).dropoff,
        isNull,
      );
      expect(
        RentalRules.check(request(dropoff: 'JFK'), now: now).dropoff,
        RentalRules.sameCountry,
      );
      expect(
        RentalRules.check(
          request(pickup: 'MIA', dropoff: 'JFK'),
          now: now,
        ).dropoff,
        isNull,
      );
      expect(
        RentalRules.check(
          request(pickup: 'LHR', dropoff: 'BZE'),
          now: now,
        ).dropoff,
        RentalRules.sameCountry,
      );
    });

    test('dates stay within the 18-month booking horizon', () {
      // Today in UTC-12 is 2027-01-07; the horizon is 550 days later.
      final last = DateTime(2028, 7, 10);
      final edge = request(
        pickupDate: last,
        dropoffDate: DateTime(2028, 7, 12),
      );
      expect(RentalRules.check(edge, now: now).pickupWhen, isNull);
      final beyond = request(
        pickupDate: DateTime(2028, 7, 11),
        dropoffDate: DateTime(2028, 7, 12),
      );
      expect(
        RentalRules.check(beyond, now: now).pickupWhen,
        RentalRules.horizon,
      );
    });

    test('a skipped wall time is reported as a clock change', () {
      // 02:30 is outside counter hours for pickup, so only drop-off can hit
      // the spring-forward gap.
      final gap = request(
        pickupDate: DateTime(2027, 3, 12),
        dropoffDate: DateTime(2027, 3, 14),
        dropoffTime: '02:30',
      );
      expect(
        RentalRules.check(gap, now: now).dropoffWhen,
        RentalRules.clockChange,
      );
      expect(gap.rentalDays, isNull);
    });

    test('the driver age band is required; under 21 is never offered', () {
      expect(
        RentalRules.check(request(driverAge: null), now: now).driverAge,
        RentalRules.driverAge,
      );
      for (final band in DriverAgeBand.values) {
        expect(
          RentalRules.check(request(driverAge: band), now: now).driverAge,
          isNull,
        );
      }
    });

    test('every problem is reported at once', () {
      final problems = RentalRules.check(
        request(
          dropoff: 'JFK',
          pickupTime: '06:00',
          dropoffDate: DateTime(2027, 2, 1),
          driverAge: null,
        ),
        now: now,
      );
      expect(problems.dropoff, RentalRules.sameCountry);
      expect(problems.pickupWhen, RentalRules.counterHours);
      expect(problems.dropoffWhen, RentalRules.dropoffOrder);
      expect(problems.driverAge, RentalRules.driverAge);
      expect(problems.isEmpty, isFalse);
    });

    test('today at the counter follows the counter zone', () {
      final lateUtc = DateTime.utc(2027, 1, 8, 3);
      expect(
        RentalRules.counterToday(at('YYZ'), lateUtc),
        DateTime(2027, 1, 7),
      );
      expect(
        RentalRules.counterToday(at('LHR'), lateUtc),
        DateTime(2027, 1, 8),
      );
    });

    test('parseClock accepts only HH:MM', () {
      expect(parseClock('07:30'), (7, 30));
      expect(parseClock('23:59'), (23, 59));
      for (final bad in ['24:00', '7:30', '07:60', '', '07:30:00']) {
        expect(parseClock(bad), isNull, reason: bad);
      }
    });
  });

  group('RentalRequest.toQuery', () {
    test('a round trip omits the drop-off; the server defaults it', () {
      expect(request().toQuery(), {
        'pickup': 'YYZ',
        'pickupDate': '2027-02-06',
        'pickupTime': '10:00',
        'dropoffDate': '2027-02-09',
        'dropoffTime': '10:00',
        'driverAge': '25_69',
      });
    });

    test('a one-way rental names the drop-off and the age band', () {
      final query = request(
        dropoff: 'YVR',
        driverAge: DriverAgeBand.age21To24,
      ).toQuery();
      expect(query['dropoff'], 'YVR');
      expect(query['driverAge'], '21_24');
      expect(query.keys, isNot(contains('totalMinor')));
    });

    test('"Free cancellation only" is sent as refundable=true, and only '
        'when it is on (PM decision 30)', () {
      expect(request().refundable, isFalse);
      expect(request().toQuery().keys, isNot(contains('refundable')));
      final free = RentalRequest(
        pickup: at('YYZ'),
        dropoff: at('YYZ'),
        pickupDate: DateTime(2027, 2, 6),
        pickupTime: '10:00',
        dropoffDate: DateTime(2027, 2, 9),
        dropoffTime: '10:00',
        driverAge: DriverAgeBand.age25To69,
        refundable: true,
      );
      expect(free.toQuery()['refundable'], 'true');
      expect(free.toQuery().length, request().toQuery().length + 1);
    });
  });
}
