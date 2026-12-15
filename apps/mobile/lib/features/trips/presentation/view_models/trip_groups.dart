/// My Trips as a ledger (docs/design/mobile.md 6.12): each trip listed once,
/// in the group the web would place it in (PM decision 61, item 6).
library;

import 'package:djl_contracts/djl_contracts.dart';

import '../../../../core/clock.dart';
import 'trip_labels.dart';

/// The groups of My Trips, in screen order. Headers carry no counts.
enum TripGroup {
  upcoming('Upcoming'),
  past('Past'),
  closed('Cancelled and declined'),
  other('Other bookings');

  const TripGroup(this.label);

  final String label;
}

/// [current] with [page] added, each trip listed once. A trip that arrives
/// again (a later page after a new booking shifted the cursor, or a reload)
/// keeps its place and takes the newer copy.
List<Trip> mergeTrips(List<Trip> current, Iterable<Trip> page) {
  final byId = <String, Trip>{for (final trip in current) trip.id: trip};
  for (final trip in page) {
    byId[trip.id] = trip;
  }
  return byId.values.toList();
}

/// The trip's start date as the API sends it (`details.startDate`), or the
/// empty string, the same reading as the web's `text(details, "startDate")`.
String tripStartDate(Trip trip) {
  final value = trip.details['startDate'];
  return value is String ? value : '';
}

/// The trips of one screen, grouped with the web's rule
/// (apps/web/src/app/account/page.tsx), so both clients place a trip in the
/// same group:
///
/// * a cancelled, failed or declined booking is closed ("Cancelled and
///   declined");
/// * any other booking is upcoming when its start date is today or later,
///   compared as the web compares it: the `YYYY-MM-DD` text against today's
///   UTC date;
/// * one that started before today is past;
/// * one without a start date is listed under "Other bookings", never
///   dropped.
///
/// Upcoming runs soonest first, past and closed most recent first, other in
/// the server's order. The first upcoming trip is the next one.
class TripLedger {
  TripLedger._(this.groups);

  factory TripLedger.of(Iterable<Trip> trips, DateTime now) {
    final today = calendarDate(now.toUtc());
    final groups = {for (final group in TripGroup.values) group: <Trip>[]};
    for (final trip in trips) {
      final start = tripStartDate(trip);
      final group = closedTripStatuses.contains(trip.status)
          ? TripGroup.closed
          : start.isEmpty
          ? TripGroup.other
          : start.compareTo(today) >= 0
          ? TripGroup.upcoming
          : TripGroup.past;
      groups[group]!.add(trip);
    }
    _sortByStart(groups[TripGroup.upcoming]!, ascending: true);
    _sortByStart(groups[TripGroup.past]!, ascending: false);
    _sortByStart(groups[TripGroup.closed]!, ascending: false);
    return TripLedger._({
      for (final entry in groups.entries)
        if (entry.value.isNotEmpty) entry.key: List.unmodifiable(entry.value),
    });
  }

  /// The groups that have trips, in screen order.
  final Map<TripGroup, List<Trip>> groups;

  /// The next trip: the soonest upcoming one, which alone carries the Lemon
  /// disc.
  Trip? get next => groups[TripGroup.upcoming]?.first;

  bool get isEmpty => groups.isEmpty;

  /// A stable sort by start date; trips without one keep their order after
  /// the dated ones.
  static void _sortByStart(List<Trip> trips, {required bool ascending}) {
    final order = {for (final (i, trip) in trips.indexed) trip.id: i};
    trips.sort((a, b) {
      final (x, y) = (tripStartDate(a), tripStartDate(b));
      if (x.isEmpty != y.isEmpty) return x.isEmpty ? 1 : -1;
      final byDate = ascending ? x.compareTo(y) : y.compareTo(x);
      return byDate != 0 ? byDate : order[a.id]!.compareTo(order[b.id]!);
    });
  }
}

/// How far off the trip's start is, from its own date and the clock: "Today",
/// "Tomorrow" or "In 29 days"; null for a trip without a start date or one
/// that has begun.
String? daysToGo(Trip trip, DateTime now) {
  final start = DateTime.tryParse(tripStartDate(trip));
  final today = DateTime.tryParse(calendarDate(now.toLocal()));
  if (start == null || today == null) return null;
  final days = DateTime.utc(
    start.year,
    start.month,
    start.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  if (days < 0) return null;
  return switch (days) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => 'In $days days',
  };
}

/// Match only confirmed travel to date windows. Unresolved states retain their
/// real status and never become completed journeys by the passage of time.
String organizerGroup(Trip trip, DateTime now) {
  if (trip.status == 'cancelled') return 'Cancelled';
  if (!{'confirmed', 'ticketed'}.contains(trip.status)) return 'Other bookings';
  final start = tripStartDate(trip);
  if (DateTime.tryParse(start) == null) return 'Other bookings';
  final day = calendarDate(now.toLocal());
  final end = trip.details['endDate']?.toString() ?? start;
  if (start.compareTo(day) > 0) return 'Upcoming';
  return end.compareTo(day) >= 0 ? 'In progress' : 'Past';
}

bool matchesReservation(Trip trip, String query) {
  final fields = [
    trip.title,
    tripStatus(trip),
    trip.kind,
    for (final k in [
      'destination',
      'origin',
      'pickup',
      'dropoff',
      'startDate',
      'endDate',
      'room',
      'flightNumber',
      'carrier',
    ])
      trip.details[k] ?? '',
  ];
  return fields.join(' ').toLowerCase().contains(query.trim().toLowerCase());
}
