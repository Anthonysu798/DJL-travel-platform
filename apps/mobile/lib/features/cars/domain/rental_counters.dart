import 'package:flutter/foundation.dart';

/// Daylight-saving rule for a counter's time zone.
enum DaylightRule {
  /// No daylight-saving time (for example America/Belize, and from November
  /// 2026 America/Vancouver and America/Edmonton).
  none,

  /// United States and Canada: from 02:00 local on the second Sunday in March
  /// to 02:00 local on the first Sunday in November.
  northAmerica,

  /// European Union and United Kingdom: from 01:00 UTC on the last Sunday in
  /// March to 01:00 UTC on the last Sunday in October.
  europe,
}

/// The IANA zones of the rental counters, reduced to their standard offset
/// and daylight rule, so the app can reason about counter-local wall times
/// without a time zone database. The rules match the API's time zone data
/// (tzdata 2026e) for every date the API accepts: a pickup in the future and
/// no more than 18 months ahead. The server stays authoritative.
@immutable
class CounterZone {
  const CounterZone(this.id, this.standardOffset, this.daylight);

  /// IANA zone id, as the API sends it.
  final String id;
  final Duration standardOffset;
  final DaylightRule daylight;

  /// The UTC offset in effect at [instant].
  Duration offsetAt(DateTime instant) {
    final utc = instant.toUtc();
    return _inDaylight(utc)
        ? standardOffset + const Duration(hours: 1)
        : standardOffset;
  }

  bool _inDaylight(DateTime utc) {
    switch (daylight) {
      case DaylightRule.none:
        return false;
      case DaylightRule.northAmerica:
        final start = _nthSunday(utc.year, DateTime.march, 2);
        final end = _nthSunday(utc.year, DateTime.november, 1);
        // 02:00 standard time, then 02:00 daylight time, expressed in UTC.
        final startsAt = DateTime.utc(
          start.year,
          start.month,
          start.day,
          2,
        ).subtract(standardOffset);
        final endsAt = DateTime.utc(
          end.year,
          end.month,
          end.day,
          2,
        ).subtract(standardOffset + const Duration(hours: 1));
        return !utc.isBefore(startsAt) && utc.isBefore(endsAt);
      case DaylightRule.europe:
        final start = _lastSunday(utc.year, DateTime.march);
        final end = _lastSunday(utc.year, DateTime.october);
        final startsAt = DateTime.utc(start.year, start.month, start.day, 1);
        final endsAt = DateTime.utc(end.year, end.month, end.day, 1);
        return !utc.isBefore(startsAt) && utc.isBefore(endsAt);
    }
  }

  /// The wall-clock time at [instant] in this zone, as a UTC-flagged
  /// [DateTime] whose fields are the local date and time.
  DateTime wallTime(DateTime instant) {
    final utc = instant.toUtc();
    return utc.add(offsetAt(utc));
  }

  /// The instant of the local wall time [local] (its fields are read as
  /// counter-local), or null when that wall time does not exist because the
  /// clocks jump forward. A repeated hour resolves to the first occurrence.
  DateTime? instantOf(DateTime local) {
    final wall = DateTime.utc(
      local.year,
      local.month,
      local.day,
      local.hour,
      local.minute,
    );
    for (final offset in [
      standardOffset + const Duration(hours: 1),
      standardOffset,
    ]) {
      if (daylight == DaylightRule.none && offset != standardOffset) continue;
      final candidate = wall.subtract(offset);
      if (offsetAt(candidate) == offset) return candidate;
    }
    return null;
  }

  static DateTime _nthSunday(int year, int month, int n) {
    final first = DateTime.utc(year, month);
    final toSunday = (DateTime.sunday - first.weekday) % 7;
    return DateTime.utc(year, month, 1 + toSunday + 7 * (n - 1));
  }

  static DateTime _lastSunday(int year, int month) {
    final last = DateTime.utc(year, month + 1, 0);
    return DateTime.utc(year, month, last.day - (last.weekday % 7));
  }
}

const _toronto = CounterZone(
  'America/Toronto',
  Duration(hours: -5),
  DaylightRule.northAmerica,
);
// British Columbia and Alberta stay on UTC-7 and UTC-6 all year from
// 1 November 2026 in tzdata 2026e, which the API uses. Earlier dates are
// outside what the API accepts, so a fixed offset is exact here.
const _vancouver = CounterZone(
  'America/Vancouver',
  Duration(hours: -7),
  DaylightRule.none,
);
const _edmonton = CounterZone(
  'America/Edmonton',
  Duration(hours: -6),
  DaylightRule.none,
);
const _belize = CounterZone(
  'America/Belize',
  Duration(hours: -6),
  DaylightRule.none,
);
const _newYork = CounterZone(
  'America/New_York',
  Duration(hours: -5),
  DaylightRule.northAmerica,
);
const _london = CounterZone(
  'Europe/London',
  Duration.zero,
  DaylightRule.europe,
);

/// A rental counter the traveler can pick up from or return to.
@immutable
class RentalLocation {
  const RentalLocation(this.code, this.label, this.zone, this.country);

  final String code;
  final String label;
  final CounterZone zone;

  /// ISO country code. A one-way rental must stay in one country.
  final String country;

  bool matches(String query) {
    final needle = query.trim().toLowerCase();
    return needle.isEmpty || '$code $label'.toLowerCase().contains(needle);
  }
}

/// The counters the synthetic catalog serves (car-rentals-spec "Locations").
const rentalLocations = [
  RentalLocation('YYZ', 'Toronto Pearson Airport', _toronto, 'CA'),
  RentalLocation('YVR', 'Vancouver International Airport', _vancouver, 'CA'),
  RentalLocation('YYC', 'Calgary International Airport', _edmonton, 'CA'),
  RentalLocation('YUL', 'Montréal-Trudeau Airport', _toronto, 'CA'),
  RentalLocation('BZE', 'Belize City Airport', _belize, 'BZ'),
  RentalLocation('JFK', 'New York JFK Airport', _newYork, 'US'),
  RentalLocation('MIA', 'Miami International Airport', _newYork, 'US'),
  RentalLocation('LHR', 'London Heathrow Airport', _london, 'GB'),
];

/// The counter for [code], or null for a code this build does not know.
RentalLocation? rentalLocation(String code) {
  for (final counter in rentalLocations) {
    if (counter.code == code) return counter;
  }
  return null;
}

/// Counter opening hours, in counter-local time (inclusive).
const counterOpens = (hour: 7, minute: 0);
const counterCloses = (hour: 23, minute: 0);

/// The pickup and drop-off times the pickers offer: every 30 minutes within
/// counter hours, as `HH:MM`.
final List<String> counterTimeSlots = [
  for (
    var minutes = counterOpens.hour * 60;
    minutes <= counterCloses.hour * 60 + counterCloses.minute;
    minutes += 30
  )
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}',
];
