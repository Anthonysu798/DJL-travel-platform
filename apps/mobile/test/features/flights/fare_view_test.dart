// How a flight offer is read for its card and its detail (fare_view.dart),
// and the search controller's additions for the redesigned ticket.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/widgets/fare_view.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/fixtures.dart';
import 'flight_fixtures.dart';

void main() {
  group('wallTime', () {
    test('reads a local wall time with or without its offset', () {
      final plain = wallTime('2027-02-07T22:30:00')!;
      expect(plain.clock, '22:30');
      expect(plain.day, DateTime(2027, 2, 7));
      final offset = wallTime('2027-02-07T08:10:00-05:00')!;
      expect(offset.clock, '08:10');
      expect(offset.day, DateTime(2027, 2, 7));
    });

    test('reads an instant in the device zone', () {
      final instant = wallTime('2027-02-07T12:00:00Z')!;
      final local = DateTime.utc(2027, 2, 7, 12).toLocal();
      expect(instant.day.day, local.day);
      expect(instant.clock, startsWith(local.hour.toString().padLeft(2, '0')));
    });

    test('denied: anything that is not a timestamp', () {
      expect(wallTime(null), isNull);
      expect(wallTime(42), isNull);
      expect(wallTime('2027-02-07'), isNull);
      expect(wallTime('2027-13-07T10:00'), isNull);
      expect(wallTime('2027-02-00T10:00'), isNull);
      expect(wallTime('soonZ'), isNull);
    });
  });

  group('stops', () {
    test('nonstop, one stop with its airport, more stops', () {
      expect(stopsSentence(const {'stops': 0}), 'Nonstop');
      expect(stopsSentence(const {}), 'Nonstop');
      expect(
        stopsSentence(const {'stops': 1, 'layover': 'MIA'}),
        '1 stop · MIA',
      );
      expect(stopsSentence(const {'stops': 2}), '2 stops');
      expect(stopCodes(const {'stops': 1, 'layover': 'MIA'}), ['MIA']);
    });

    test('denied: no dot without a stop or without its airport', () {
      expect(stopCodes(const {'stops': 0, 'layover': 'MIA'}), isEmpty);
      expect(stopCodes(const {'stops': 1}), isEmpty);
      expect(stopCodes(const {'stops': 1, 'layover': ' '}), isEmpty);
    });

    test('a next-day arrival follows dayOffset', () {
      expect(arrivesNextDay(const {'dayOffset': 1}), isTrue);
      expect(arrivesNextDay(const {'dayOffset': 0}), isFalse);
      expect(arrivesNextDay(const {}), isFalse);
    });
  });

  group('legs', () {
    test('one leg per segment with times, as the card draws it', () {
      final legs = fareLegs(roundTripFare);
      expect(legs, hasLength(2));
      expect(legs.first.departTime, '22:30');
      expect(legs.first.departCode, 'YYZ');
      expect(legs.first.departDate, 'Sun, Feb 7');
      expect(legs.first.arriveTime, '06:15');
      expect(legs.first.arriveDate, 'Mon, Feb 8');
      expect(legs.first.duration, '8 h 45 min');
      expect(legs.first.nextDay, isTrue);
      expect(legs.last.stops, 'Nonstop');
      expect(legs.last.nextDay, isFalse);
    });

    test('denied: a segment without local times is left out, and a missing '
        'duration is not invented', () {
      final offer = Offer.fromJson({
        ...flightOffer.toJson(),
        'details': {
          ...flightOffer.details,
          'segments': [
            {'origin': 'YYZ', 'destination': 'BZE', 'stops': 0},
            {
              'origin': 'BZE',
              'destination': 'YYZ',
              'departureLocal': '2027-02-14T10:40:00',
              'arrivalLocal': '2027-02-14T16:45:00',
              'stops': 0,
            },
          ],
        },
      });
      final legs = fareLegs(offer);
      expect(legs, hasLength(1));
      expect(legs.single.departCode, 'BZE');
      expect(legs.single.duration, isEmpty);
      expect(fareCardLabel(offer), startsWith('Return, 10:40 Sun, Feb 14'));
    });

    test('leg labels keep their exact words', () {
      expect(
        legLabel(0, const {'origin': 'YYZ', 'destination': 'BZE'}),
        'Outbound · YYZ to BZE',
      );
      expect(
        legLabel(1, const {'origin': 'BZE', 'destination': 'YYZ'}),
        'Return · BZE to YYZ',
      );
    });
  });

  group('lines', () {
    test('the fare line joins the fare name and baggage it has', () {
      expect(fareLine(flightOffer), 'Economy · Cabin bag');
      final bare = Offer.fromJson({
        ...flightOffer.toJson(),
        'details': {'cabin': 'Business'},
      });
      expect(fareLine(bare), 'Business');
    });

    test('the stub caption names the trip type and the party', () {
      expect(fareStubCaption(directFare), 'One way · 1 passenger');
      expect(fareStubCaption(roundTripFare), 'Round trip · 1 passenger');
      expect(
        fareStubCaption(
          fare(
            id: 'party',
            carrier: 'Air Meridian',
            cabin: 'Economy',
            baseMinor: 1000,
            taxMinor: 100,
            passengers: 3,
          ),
        ),
        'One way · 3 passengers',
      );
      expect(isRoundTrip(flightOffer), isFalse);
      expect(isRoundTrip(roundTripFare), isTrue);
    });
  });

  group('FlightSearchController additions', () {
    late FlightSearchController search;
    setUp(() {
      search = FlightSearchController(
        repository: FakeFlightsRepository(),
        clock: () => DateTime(2027, 1, 7, 9),
      );
    });
    tearDown(() => search.dispose());

    test('the booking horizon is 550 days; a return within 365', () {
      expect(search.lastDepartDay, DateTime(2028, 7, 10));
      expect(search.lastReturnDay(DateTime(2027, 2, 7)), DateTime(2028, 2, 7));
    });

    test('the party reads passengers and cabin', () {
      expect(search.partyLabel, '1 passenger · Any cabin');
      search
        ..setPassengers(2)
        ..setCabin('Business');
      expect(search.partyLabel, '2 passengers · Business');
      expect(FlightSearchController.passengersLabel(1), '1 passenger');
    });

    test('swapping the airports exchanges the ends and tells listeners', () {
      var told = 0;
      search.addListener(() => told++);
      search.swapAirports();
      expect((search.origin, search.destination), ('BZE', 'YYZ'));
      expect(told, 1);
    });

    test('dates chosen together: a return makes it a round trip', () {
      search.chooseDates(
        depart: DateTime(2027, 3, 1),
        returnDate: DateTime(2027, 3, 8),
      );
      expect(search.roundTrip, isTrue);
      expect(search.depart, DateTime(2027, 3, 1));
      expect(search.returnDate, DateTime(2027, 3, 8));
    });

    test('a departure alone keeps the trip type and moves a return that is '
        'no longer after it', () {
      search.chooseDates(depart: DateTime(2027, 3, 20));
      expect(search.roundTrip, isFalse);
      expect(search.returnDate, DateTime(2027, 3, 21));
      search.chooseDates(depart: DateTime(2027, 3, 1));
      expect(search.returnDate, DateTime(2027, 3, 21));
    });

    test('a failed new search says whether it was the connection and '
        'whether Retry may help', () async {
      final flights = FakeFlightsRepository((_) async => throw offline);
      final failing = FlightSearchController(
        repository: flights,
        clock: () => DateTime(2027, 1, 7, 9),
      );
      addTearDown(failing.dispose);
      await failing.search();
      expect(failing.messageOffline, isTrue);
      expect(failing.messageRetryable, isTrue);
      flights.handler = (_) async => throw refused;
      await failing.search();
      expect(failing.messageOffline, isFalse);
      expect(failing.messageRetryable, isFalse);
      flights.handler = (_) async => const [];
      await failing.search();
      expect(failing.message, isNull);
      expect(failing.messageRetryable, isFalse);
    });
  });
}
