// Explore's board data (PM decision 61, DESIGN.md Live Numbers Rule): the
// web home's fixed sample searches on the existing endpoints, and the boards
// computed from them as the web computes them.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/home/data/home_boards.dart';
import 'package:djl_travel/features/home/data/home_browse.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';
import 'fake_home_browse.dart';

TravelApi _api(FakeTransport transport) => TravelApi(
  origin: Uri.parse('http://127.0.0.1:4300'),
  transport: transport.call,
);

Map<String, dynamic> _page(List<Offer> offers) => {
  'items': [for (final offer in offers) offer.toJson()],
  'nextCursor': null,
};

Offer _fare(String id, int total, {bool bookable = true}) => Offer.fromJson({
  ...flightOffer.toJson(),
  'id': id,
  'totalMinor': total,
  'capabilities': bookable ? ['book'] : <String>[],
});

void main() {
  group('the web sample searches', () {
    test('stays: Feb 6 to Feb 8, 2027, two guests, no destination', () async {
      final transport = FakeTransport()
        ..on('GET', '/v1/hotels', (_) => _page(sampleCatalog()));
      final stays = await ApiHomeBrowse(_api(transport)).sampleStays();
      expect(stays, hasLength(sampleCatalog().length));
      expect(transport.requests.single.uri.queryParameters, {
        'startDate': '2027-02-06',
        'endDate': '2027-02-08',
        'guests': '2',
        'limit': '50',
      });
    });

    test('fares: the six web routes, one way, economy, one traveler on '
        'Feb 6, 2027, the lowest bookable fare of each', () async {
      final transport = FakeTransport()
        ..on('GET', '/v1/flights', (request) {
          final query = request.uri.queryParameters;
          return switch ('${query['origin']}-${query['destination']}') {
            'YYZ-YVR' => _page([
              _fare('a', 50000),
              _fare('b', 40000),
              _fare('c', 30000, bookable: false),
            ]),
            'YYZ-LHR' => _page(const []),
            'YUL-CDG' => throw const TravelFailure('offline', uncertain: true),
            _ => _page([_fare('${query['destination']}', 45000)]),
          };
        });
      final fares = await ApiHomeBrowse(_api(transport)).sampleFares();
      expect([for (final fare in fares) fare.id], ['b', 'HND', 'JFK', 'YYC']);
      expect(
        [
          for (final request in transport.requests)
            '${request.uri.queryParameters['origin']}-'
                '${request.uri.queryParameters['destination']}',
        ],
        ['YYZ-YVR', 'YYZ-LHR', 'YUL-CDG', 'YVR-HND', 'YYZ-JFK', 'YVR-YYC'],
      );
      expect(transport.requests.first.uri.queryParameters, {
        'origin': 'YYZ',
        'destination': 'YVR',
        'startDate': '2027-02-06',
        'journey': 'one-way',
        'guests': '1',
        'cabin': 'economy',
      });
    });

    test('fares: when every route fails, the failure comes back', () async {
      final transport = FakeTransport()
        ..on(
          'GET',
          '/v1/flights',
          (_) => throw const TravelFailure('offline', uncertain: true),
        );
      await expectLater(
        ApiHomeBrowse(_api(transport)).sampleFares(),
        throwsA(isA<TravelFailure>()),
      );
    });

    test('the lines name the dates and party in the web words', () {
      expect(
        HomeSamples.staysLine,
        'Totals for Feb 6, 2027 to Feb 8, 2027, two guests, taxes included.',
      );
      expect(
        HomeSamples.faresLine,
        'One-way economy fares on Feb 6, 2027 for one traveler, taxes '
        'included.',
      );
      expect(HomeSamples.webDate(DateTime(2027, 12, 25)), 'Dec 25, 2027');
    });

    test('a sample whose day is behind today has passed', () {
      expect(HomeSamples.staysPassed(DateTime(2027, 2, 6, 23, 59)), isFalse);
      expect(HomeSamples.staysPassed(DateTime(2027, 2, 7)), isTrue);
      expect(HomeSamples.faresPassed(DateTime(2027, 1, 7, 9)), isFalse);
      expect(HomeSamples.faresPassed(DateTime(2027, 2, 7)), isTrue);
    });

    test('the lowest bookable offer, or none', () {
      expect(lowestBookable(const []), isNull);
      expect(lowestBookable([_fare('x', 10, bookable: false)]), isNull);
      expect(lowestBookable([_fare('x', 20), _fare('y', 10)])!.id, 'y');
    });

    test('the live services read the boards from the session API', () async {
      final services = AppServices.live(await testSession());
      expect(services.homeBrowse, isA<ApiHomeBrowse>());
      final given = FakeHomeBrowse();
      expect(
        AppServices.live(await testSession(), homeBrowse: given).homeBrowse,
        same(given),
      );
    });
  });

  group('the boards', () {
    test('photographed stays only, places grouped by city in order, with '
        'the lowest "a night" price and the web\'s counts', () {
      final boards = HomeBoards.from(sampleCatalog());
      expect(boards.isEmpty, isFalse);
      expect(
        [for (final stay in boards.stays) stay.offer.id],
        ['stay-harbourfront', 'stay-yorkville', 'stay-banff', 'stay-london'],
      );
      expect(
        [for (final place in boards.places) place.place.city],
        ['Toronto', 'Banff', 'London'],
      );
      final toronto = boards.places.first;
      expect(toronto.stays, 2);
      // min(48600, 42700) / 2 nights.
      expect(toronto.fromPerNightMinor, 21350);
      expect(toronto.photoAsset, 'assets/images/destinations/toronto-160.webp');
      expect(toronto.place.regionLine, 'Ontario, Canada');
      expect(boards.places.last.place.regionLine, 'United Kingdom');
      expect(boards.countries, 2);
      expect(
        boards.placesLine,
        '3 cities in 2 countries. Prices are per night for the same sample '
        'dates.',
      );
      // The stay total includes the fee paid at the property.
      final banff = boards.stays[2];
      expect(banff.totalMinor, 62800);
      expect(banff.perNightMinor, 31400);
      expect(banff.place.cityLine, 'Banff, Alberta');
      expect(boards.stays.last.place.cityLine, 'London, United Kingdom');
    });

    test('a city without a licensed photograph is not a place; one city and '
        'one country read in the singular', () {
      final boards = HomeBoards.from([
        sampleStay(
          id: 'x',
          title: 'Synthetic Inn',
          subtitle: 'Halifax, Nova Scotia, Canada',
          photo: 'harbourfront',
          totalMinor: 30001,
        ),
        sampleCatalog().first,
      ]);
      expect(boards.stays, hasLength(2));
      expect(
        [for (final place in boards.places) place.place.city],
        ['Toronto'],
      );
      expect(boards.stays.first.perNightMinor, 15001);
      expect(
        boards.placesLine,
        '1 city in 1 country. Prices are per night for the same sample dates.',
      );
    });

    test('an unphotographed catalog makes no boards', () {
      expect(HomeBoards.from(const [hotelOffer]).isEmpty, isTrue);
      expect(HomeBoards.from(const []).places, isEmpty);
      expect(destinationPhotoAsset('Atlantis'), isNull);
      expect(sampleStayTotal(hotelOffer), hotelOffer.totalMinor);
      final place = OfferPlace.of(hotelOffer);
      expect(place.city, 'Belize City');
      expect(place.country, '');
      expect(place.cityLine, 'Belize City');
    });
  });
}
