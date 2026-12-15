/// What a trip stub on My Trips shows, read from contract fields only
/// (docs/design/mobile.md 6.12, "Product truth for the stubs"): stays read
/// their dates, nights, destination and room; flights their first leg's
/// codes, duration, stops and cabin; cars their counter codes and rental
/// days. A kind this build cannot show has no route row.
library;

import 'package:djl_contracts/djl_contracts.dart';

import '../../../../core/offer_kind.dart';
import '../../../../core/travel_format.dart';
import 'trip_groups.dart';

/// The route row, meta line and money-stub caption of one trip stub.
class TripStubFacts {
  const TripStubFacts({
    this.from,
    this.to,
    this.span,
    this.codes = false,
    this.detail,
    this.meta,
  });

  /// The route's two anchors ("Jan 8" and "Jan 10", or "YYZ" and "BZE") and
  /// the span on its capsule ("2 nights", "4 h 55 min", "3 days").
  final String? from;
  final String? to;
  final String? span;

  /// Whether the anchors are airport or counter codes (set larger).
  final bool codes;

  /// The meta line under the route ("Depart 08:10 · Nonstop · Economy").
  final String? detail;

  /// What the money stub says beside the total ("Toronto · Lake View King",
  /// "Trip total").
  final String? meta;

  bool get hasRoute => from != null && to != null && span != null;

  /// The facts for [trip], by its kind.
  factory TripStubFacts.of(Trip trip) =>
      switch (OfferKind.tryParse(trip.kind)) {
        OfferKind.hotel => _stay(trip.details),
        OfferKind.flight => _flight(trip.details),
        OfferKind.car => _rental(trip.details),
        null => const TripStubFacts(),
      };

  static TripStubFacts _stay(Map<String, dynamic> details) {
    final start = parseTripDate(
      _text(details['startDate'] ?? details['checkIn']),
    );
    final end = parseTripDate(_text(details['endDate'] ?? details['checkOut']));
    final nights = details['nights'] is int
        ? details['nights'] as int
        : start != null && end != null
        ? end.difference(start).inDays
        : null;
    final meta = [
      _text(details['destination']),
      _text(details['room']),
    ].whereType<String>().join(' · ');
    return TripStubFacts(
      from: start == null ? null : monthDay(start),
      to: end == null ? null : monthDay(end),
      span: nights == null || nights < 1
          ? null
          : '$nights ${nights == 1 ? 'night' : 'nights'}',
      meta: meta.isEmpty ? null : meta,
    );
  }

  static TripStubFacts _flight(Map<String, dynamic> details) {
    final segments = details['segments'];
    final leg = segments is List && segments.isNotEmpty && segments.first is Map
        ? segments.first as Map
        : const {};
    final minutes = leg['durationMinutes'];
    final stops = leg['stops'];
    final stopText = switch (stops) {
      0 => 'Nonstop',
      1 when leg['layover'] is String => '1 stop · ${leg['layover']}',
      final int n when n > 0 => '$n ${n == 1 ? 'stop' : 'stops'}',
      _ => null,
    };
    final departs = _clock(leg['departureLocal']);
    final detail = [
      if (departs != null) 'Depart $departs',
      ?stopText,
      ?_text(details['cabin']),
    ].join(' · ');
    return TripStubFacts(
      from: _text(leg['origin']) ?? _text(details['origin']),
      to: _text(leg['destination']) ?? _text(details['destination']),
      span: minutes is int && minutes > 0 ? durationText(minutes) : null,
      codes: true,
      detail: detail.isEmpty ? null : detail,
      meta: 'Trip total',
    );
  }

  static TripStubFacts _rental(Map<String, dynamic> details) {
    final days = details['rentalDays'];
    final pickUp = _clock(details['pickupLocal']);
    final detail = [
      if (pickUp != null) 'Pick-up $pickUp',
      ?_text(details['supplier']),
    ].join(' · ');
    return TripStubFacts(
      from: _text(details['pickup']),
      to: _text(details['dropoff']),
      span: days is int && days > 0
          ? '$days ${days == 1 ? 'day' : 'days'}'
          : null,
      codes: true,
      detail: detail.isEmpty ? null : detail,
      meta: 'Rental total',
    );
  }

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  /// "08:10" from a local wall time ("2027-02-07T08:10:00-05:00").
  static String? _clock(Object? local) {
    if (local is! String) return null;
    final match = RegExp(r'T(\d{2}):(\d{2})').firstMatch(local);
    return match == null ? null : '${match.group(1)}:${match.group(2)}';
  }
}

/// A `YYYY-MM-DD` calendar date (or the date part of a local timestamp) as
/// a UTC calendar day, or null when [text] is not one.
DateTime? parseTripDate(String? text) {
  if (text == null) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
  if (match == null) return null;
  final (year, month, day) = (
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  return DateTime.utc(year, month, day);
}

/// "Jan 8" for a calendar day (the stub's date anchors).
String monthDay(DateTime day) => shortDay(day).split(', ').last;

/// The date gutter of one trip: "Jan", "8", "Fri", and the same day as one
/// line ("Fri, Jan 8") for very large text. Empty for a trip without a
/// start date ("Other bookings").
typedef TripDay = ({String month, String day, String weekday, String line});

TripDay tripDay(Trip trip) {
  final start = parseTripDate(tripStartDate(trip));
  if (start == null) return (month: '', day: '', weekday: '', line: '');
  final line = shortDay(start);
  final parts = line.split(', ');
  final monthAndDay = parts.last.split(' ');
  return (
    month: monthAndDay.first,
    day: monthAndDay.last,
    weekday: parts.first,
    line: line,
  );
}
