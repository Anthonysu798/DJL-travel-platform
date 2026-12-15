// The flight search controller's "Refundable only" guards (PM decisions 25
// and 47), at the controller itself: the chip on screen also holds while a
// re-search runs, so these prove the rule does not rest on the chip alone.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import 'flight_fixtures.dart';

void main() {
  late FakeFlightsRepository flights;
  late FlightSearchController search;

  setUp(() async {
    flights = FakeFlightsRepository((_) async => oneWayFares);
    search = FlightSearchController(
      repository: flights,
      clock: () => DateTime(2027, 1, 7, 9),
    );
    await search.search();
  });
  tearDown(() => search.dispose());

  test(
    'supplier cabin codes match their labels without merging fare families',
    () {
      search.offers = [
        for (final code in [
          'economy',
          'economy_light',
          'premium_economy',
          'business',
        ])
          fare(
            id: 'flight-$code',
            carrier: 'Test',
            cabin: code,
            baseMinor: 100,
            taxMinor: 10,
          ),
      ];
      for (final label in [
        'Economy',
        'Economy Light',
        'Premium Economy',
        'Business',
      ]) {
        search.setCabin(label);
        expect(
          search.visible!.single.details['cabin'],
          label.toLowerCase().replaceAll(' ', '_'),
        );
      }
    },
  );

  test(
    'nearby days keep the route and passenger count and never push back a return',
    () async {
      search.setRoundTrip(true);
      search.setPassengers(2);
      final back = search.returnDate;
      final count = flights.searches.length;
      await search.searchDay(search.today.subtract(const Duration(days: 1)));
      await search.searchDay(back);
      expect(flights.searches, hasLength(count));
      final day = DateTime(2027, 2, 8);
      await search.searchDay(day);
      final sent = flights.searches.last;
      expect(sent.depart, day);
      expect(sent.returnDate, back);
      expect(sent.passengers, 2);
      expect(sent.origin, 'YYZ');
      expect(sent.destination, 'BZE');
    },
  );

  test(
    'clearing restrictions requests all cabins and keeps the price sort',
    () async {
      search
        ..setLowestFirst(true)
        ..setNonstop(true)
        ..setCabin('Business');
      expect(search.visible, isEmpty);
      await search.clearRestrictions();
      expect(search.hasRestrictions, isFalse);
      expect(search.lowestFirst, isTrue);
      expect(flights.searches.last.cabin, isNull);
      expect(search.visible, hasLength(3));
    },
  );

  test('allowed: a toggle with fares listed searches again with '
      'refundable=true and lists what it answers', () async {
    search.toggleRefundable(true);
    expect(search.refining, isTrue);
    await pumpEventQueue();
    expect(flights.searches, hasLength(2));
    expect(flights.searches.last.toQuery()['refundable'], 'true');
    expect(search.refundable, isTrue);
    expect(search.listedRefundable, isTrue);
    expect(search.refining, isFalse);
  });

  test('denied: a toggle while the re-search runs is ignored: one search, '
      'and the chip keeps the value it is searching for', () async {
    final pending = Completer<List<Offer>>();
    flights.handler = (_) => pending.future;
    search.toggleRefundable(true);
    expect(search.refining, isTrue);
    search.toggleRefundable(false);
    expect(search.refundable, isTrue);
    expect(flights.searches, hasLength(2));
    pending.complete(oneWayFares);
    await pumpEventQueue();
    expect(search.refundable, isTrue);
    expect(search.listedRefundable, isTrue);
    expect(flights.searches, hasLength(2));
  });

  test('denied: a toggle while a Retry-After wait runs is ignored', () async {
    flights.handler = (_) async => throw rateLimited('30');
    search.toggleRefundable(true);
    await pumpEventQueue();
    // The failed re-search put the chip back and holds every search.
    expect(search.refundable, isFalse);
    expect(search.retry.waiting, isTrue);
    expect(flights.searches, hasLength(2));
    search.toggleRefundable(true);
    expect(search.refundable, isFalse);
    expect(flights.searches, hasLength(2));
  });
}
