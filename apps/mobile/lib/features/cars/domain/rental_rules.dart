import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/foundation.dart';

import '../../../core/clock.dart';
import 'rental_counters.dart';

/// A rental request as the traveler entered it. Dates are calendar days and
/// times are `HH:MM`, both read as counter-local wall time.
@immutable
class RentalRequest {
  const RentalRequest({
    required this.pickup,
    required this.dropoff,
    required this.pickupDate,
    required this.pickupTime,
    required this.dropoffDate,
    required this.dropoffTime,
    required this.driverAge,
    this.refundable = false,
  });

  final RentalLocation pickup;
  final RentalLocation dropoff;
  final DateTime pickupDate;
  final String pickupTime;
  final DateTime dropoffDate;
  final String dropoffTime;
  final DriverAgeBand? driverAge;

  /// "Free cancellation only", sent as refundable=true: the server keeps the
  /// rates whose cancellation tier is free at the request instant (PM
  /// decisions 3 and 30, the same filter as the web's cars list).
  final bool refundable;

  bool get oneWay => pickup.code != dropoff.code;

  /// The pickup instant, or null when the wall time does not exist.
  DateTime? get pickupAt =>
      pickup.zone.instantOf(_wall(pickupDate, pickupTime));
  DateTime? get dropoffAt =>
      dropoff.zone.instantOf(_wall(dropoffDate, dropoffTime));

  /// Started 24-hour periods between pickup and drop-off (72h = 3,
  /// 72h01m = 4), or null when either instant is unknown.
  int? get rentalDays {
    final start = pickupAt;
    final end = dropoffAt;
    if (start == null || end == null) return null;
    final minutes = end.difference(start).inMinutes;
    return (minutes / Duration.minutesPerDay).ceil();
  }

  /// The `GET /v1/cars` query. Drop-off is sent only for a one-way rental;
  /// the server defaults it to the pickup counter.
  Map<String, String> toQuery() => {
    'pickup': pickup.code,
    if (oneWay) 'dropoff': dropoff.code,
    'pickupDate': calendarDate(pickupDate),
    'pickupTime': pickupTime,
    'dropoffDate': calendarDate(dropoffDate),
    'dropoffTime': dropoffTime,
    'driverAge': (driverAge ?? DriverAgeBand.age25To69).value,
    if (refundable) 'refundable': 'true',
  };

  static DateTime _wall(DateTime date, String time) {
    final (hour, minute) = parseClock(time) ?? (0, 0);
    return DateTime.utc(date.year, date.month, date.day, hour, minute);
  }
}

/// `HH:MM` as (hour, minute), or null when malformed.
(int, int)? parseClock(String value) {
  final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(value);
  if (match == null) return null;
  return (int.parse(match.group(1)!), int.parse(match.group(2)!));
}

/// Inline messages for one rental search, keyed by the control they belong
/// under. Empty when the request may be sent.
@immutable
class RentalProblems {
  const RentalProblems({
    this.dropoff,
    this.pickupWhen,
    this.dropoffWhen,
    this.driverAge,
  });

  /// Under the drop-off counter.
  final String? dropoff;

  /// Under the pickup date and time.
  final String? pickupWhen;

  /// Under the drop-off date and time.
  final String? dropoffWhen;

  /// Under the driver age band.
  final String? driverAge;

  bool get isEmpty =>
      dropoff == null &&
      pickupWhen == null &&
      dropoffWhen == null &&
      driverAge == null;
}

/// Car search rules that mirror the API (services/api kinds/car.mjs and
/// validation/dates.mjs) with its wording. They only save a round trip; the
/// server rebuilds and re-checks every request.
abstract final class RentalRules {
  static const maxRentalDays = 30;

  /// Booking horizon: the API's 550 days (about 18 months) from today in the
  /// last time zone to reach a date (UTC-12).
  static const maxAheadDays = 550;

  static const sameCountry = 'Return the car in the same country as pick-up.';
  static const counterHours =
      'Pick-up counters are open 07:00–23:00 local time.';
  static const futurePickup = 'Choose a pick-up time in the future.';
  static const horizon = 'Choose dates within the next 18 months.';
  static const dropoffOrder = 'Choose a drop-off after pick-up.';
  static const rentalLength = 'Choose a rental of 1 to 30 days.';
  static const clockChange =
      'This local time does not exist because of a clock change. Choose another time.';
  static const driverAge =
      'Drivers must be 21 or older. Choose an age band of 21–24, 25–69 or 70+.';

  /// Every problem with [request] at instant [now].
  static RentalProblems check(RentalRequest request, {required DateTime now}) {
    final dropoff = request.pickup.country == request.dropoff.country
        ? null
        : sameCountry;
    final age = request.driverAge == null ? driverAge : null;

    String? pickupWhen;
    String? dropoffWhen;
    final pickupClock = parseClock(request.pickupTime);
    final pickupAt = request.pickupAt;
    final dropoffAt = request.dropoffAt;
    final horizonDay = _horizonDay(now);
    if (pickupClock == null || !withinCounterHours(request.pickupTime)) {
      pickupWhen = counterHours;
    } else if (pickupAt == null) {
      pickupWhen = clockChange;
    } else if (!pickupAt.isAfter(now)) {
      pickupWhen = futurePickup;
    } else if (_day(request.pickupDate).isAfter(horizonDay)) {
      pickupWhen = horizon;
    }

    if (parseClock(request.dropoffTime) == null) {
      dropoffWhen = dropoffOrder;
    } else if (dropoffAt == null) {
      dropoffWhen = clockChange;
    } else if (_day(
      request.dropoffDate,
    ).isAfter(horizonDay.add(const Duration(days: maxRentalDays + 1)))) {
      dropoffWhen = horizon;
    } else if (pickupAt != null && !dropoffAt.isAfter(pickupAt)) {
      dropoffWhen = dropoffOrder;
    } else if ((request.rentalDays ?? 0) > maxRentalDays) {
      dropoffWhen = rentalLength;
    }
    return RentalProblems(
      dropoff: dropoff,
      pickupWhen: pickupWhen,
      dropoffWhen: dropoffWhen,
      driverAge: age,
    );
  }

  /// Whether `HH:MM` [time] is within counter hours (07:00–23:00 inclusive).
  static bool withinCounterHours(String time) {
    final clock = parseClock(time);
    if (clock == null) return false;
    final minutes = clock.$1 * 60 + clock.$2;
    return minutes >= counterOpens.hour * 60 + counterOpens.minute &&
        minutes <= counterCloses.hour * 60 + counterCloses.minute;
  }

  /// Today's calendar day at the counter at instant [now].
  static DateTime counterToday(RentalLocation counter, DateTime now) {
    final wall = counter.zone.wallTime(now);
    return DateTime(wall.year, wall.month, wall.day);
  }

  static DateTime _horizonDay(DateTime now) {
    final latest = now.toUtc().subtract(const Duration(hours: 12));
    return DateTime.utc(
      latest.year,
      latest.month,
      latest.day,
    ).add(const Duration(days: maxAheadDays));
  }

  static DateTime _day(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);
}
