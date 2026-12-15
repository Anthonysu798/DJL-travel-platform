import 'package:djl_travel/features/trips/presentation/widgets/trip_timeline.dart';
import 'package:djl_travel/features/trips/presentation/view_models/trip_groups.dart';
import 'package:flutter_test/flutter_test.dart';
import 'features/trips/trip_fixtures.dart';

void main() {
  test('countdown agrees with the local day on both sides of midnight', () {
    final trip = stayTrip();
    final evening = DateTime(2027, 1, 7, 23, 59);
    final midnight = DateTime(2027, 1, 8, 0, 1);
    expect(organizerGroup(trip, evening), 'Upcoming');
    expect(daysToGo(trip, evening), 'Tomorrow');
    expect(organizerGroup(trip, midnight), 'In progress');
    expect(daysToGo(trip, midnight), 'Today');
  });
  test('timeline uses supplied local times and excludes cancelled trips', () {
    final entries = itinerary([
      fareTrip(),
      stayTrip(),
      stayTrip(status: 'cancelled'),
    ]);
    expect(entries.map((e) => e.action), [
      'Check-in',
      'Check-out',
      'Departure',
      'Arrival',
    ]);
    expect(entries.first.local, '2027-01-08T15:00');
    expect(entries.last.local, startsWith('2027-02-07T12:05'));
  });
  test('active dates do not promote cancelled or pending reservations', () {
    final day = DateTime.utc(2027, 1, 9);
    expect(organizerGroup(stayTrip(), day), 'In progress');
    expect(organizerGroup(stayTrip(status: 'cancelled'), day), 'Cancelled');
    expect(organizerGroup(stayTrip(status: 'pending'), day), 'Other bookings');
    expect(organizerGroup(stayTrip(), DateTime.utc(2027, 1, 12)), 'Past');
    expect(organizerGroup(stayTrip(), DateTime.utc(2027, 1, 7)), 'Upcoming');
  });
}
