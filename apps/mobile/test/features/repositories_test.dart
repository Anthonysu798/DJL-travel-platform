import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/account/data/account_repository.dart';
import 'package:djl_travel/features/checkout/data/checkout_repository.dart';
import 'package:djl_travel/features/flights/data/flights_repository.dart';
import 'package:djl_travel/features/hotels/data/hotels_repository.dart';
import 'package:djl_travel/features/trips/data/trips_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fixtures.dart';

/// Each repository method: the request it sends on success, and that
/// uncertain (5xx/offline) and denied (401/403) outcomes reach the caller
/// unchanged so screens and purchase recovery can react.
void main() {
  late FakeTransport transport;
  late TravelApi api;

  setUp(() {
    transport = FakeTransport();
    api = TravelApi(
      origin: Uri.parse('http://127.0.0.1:4300'),
      transport: transport.call,
    );
  });

  const uncertain = [
    TravelFailure('offline', uncertain: true),
    TravelFailure('unavailable', status: 503, uncertain: true),
  ];
  const denied = [
    TravelFailure('unauthorized', status: 401),
    TravelFailure('forbidden', status: 403),
  ];

  /// Runs [call] once per failure in [uncertain] and [denied], each time
  /// with [path] answering that failure, and checks it is rethrown intact.
  Future<void> expectFailuresPassThrough(
    String method,
    String path,
    Future<Object?> Function() call,
  ) async {
    for (final failure in [...uncertain, ...denied]) {
      transport.on(method, path, (_) => throw failure);
      await expectLater(
        call(),
        throwsA(
          isA<TravelFailure>()
              .having((f) => f.code, 'code', failure.code)
              .having((f) => f.uncertain, 'uncertain', failure.uncertain)
              .having((f) => f.denied, 'denied', failure.denied),
        ),
      );
    }
  }

  group('HotelsRepository', () {
    test('search sends the trimmed destination, dates and guests', () async {
      transport.on(
        'GET',
        '/v1/hotels',
        (_) => {
          'items': [hotelOffer.toJson()],
          'nextCursor': null,
        },
      );
      final offers = await ApiHotelsRepository(api).search(
        HotelSearch(
          destination: '  Belize City ',
          checkIn: DateTime(2027, 2, 6),
          checkOut: DateTime(2027, 2, 8),
          guests: 2,
        ),
      );
      expect(offers.single.id, hotelOffer.id);
      expect(transport.requests.single.uri.queryParameters, {
        'destination': 'Belize City',
        'startDate': '2027-02-06',
        'endDate': '2027-02-08',
        'guests': '2',
      });
    });

    test('search failures pass through', () async {
      await expectFailuresPassThrough(
        'GET',
        '/v1/hotels',
        () => ApiHotelsRepository(api).search(
          HotelSearch(
            destination: 'Belize',
            checkIn: DateTime(2027, 2, 6),
            checkOut: DateTime(2027, 2, 8),
            guests: 1,
          ),
        ),
      );
    });
  });

  group('FlightsRepository', () {
    final oneWay = FlightSearch(
      origin: 'YYZ',
      destination: 'BZE',
      depart: DateTime(2027, 2, 7),
      passengers: 1,
    );

    test('one-way search omits the return date and cabin', () async {
      transport.on(
        'GET',
        '/v1/flights',
        (_) => {
          'items': [flightOffer.toJson()],
          'nextCursor': null,
        },
      );
      final offers = await ApiFlightsRepository(api).search(oneWay);
      expect(offers.single.kind, 'flight');
      expect(transport.requests.single.uri.queryParameters, {
        'origin': 'YYZ',
        'destination': 'BZE',
        'startDate': '2027-02-07',
        'guests': '1',
      });
    });

    test('round trip search includes the return date and cabin', () {
      final query = FlightSearch(
        origin: 'LGA',
        destination: 'BZE',
        depart: DateTime(2027, 2, 7),
        returnDate: DateTime(2027, 2, 14),
        passengers: 3,
        cabin: 'Business',
      ).toQuery();
      expect(query['endDate'], '2027-02-14');
      expect(query['cabin'], 'Business');
      expect(query['guests'], '3');
    });

    test('airports come from the repository and match by code or name', () {
      final airports = ApiFlightsRepository(api).airports;
      expect(airports.map((a) => a.code), contains('LGA'));
      expect(airports.where((a) => a.matches('new york')).map((a) => a.code), [
        'JFK',
        'LGA',
      ]);
      expect(airports.where((a) => a.matches('yul')).single.code, 'YUL');
    });

    test('search failures pass through', () async {
      await expectFailuresPassThrough(
        'GET',
        '/v1/flights',
        () => ApiFlightsRepository(api).search(oneWay),
      );
    });
  });

  group('CheckoutRepository', () {
    test('quote posts the kind-specific request without prices', () async {
      transport.on('POST', '/v1/quotes', (_) => hotelQuote.toJson());
      final priced = await ApiCheckoutRepository(api).quote(hotelOffer);
      expect(priced.quote.id, hotelQuote.id);
      // A 1.2.1 response carries no cancellation tier.
      expect(priced.cancellation, isNull);
      final body = transport.requests.single.body!;
      expect(body['offerId'], 'mock-hotel');
      expect(body['quantity'], 2);
      expect(body.keys, isNot(contains('totalMinor')));
    });

    test(
      'quote keeps the 1.2.2 details.cancellation the server computed',
      () async {
        transport.on(
          'POST',
          '/v1/quotes',
          (_) => {
            ...carQuote.toJson(),
            'details': {
              'cancellation': {
                'tier': 'late',
                'feeMinor': 1500,
                'deadlineAt': '2027-02-06T15:00:00.000Z',
                'lateFeeMinor': 1500,
              },
            },
          },
        );
        final priced = await ApiCheckoutRepository(api).quote(carOffer);
        expect(priced.quote.totalMinor, carQuote.totalMinor);
        expect(priced.cancellation?.tierValue, CancellationTier.late);
        expect(priced.cancellation?.feeMinor, 1500);
      },
    );

    test('a malformed quote cancellation is ignored, not trusted', () async {
      for (final details in <Object?>[
        {'cancellation': 'free'},
        {
          'cancellation': {'tier': 3},
        },
        'details',
      ]) {
        transport.on(
          'POST',
          '/v1/quotes',
          (_) => {...hotelQuote.toJson(), 'details': details},
        );
        final priced = await ApiCheckoutRepository(api).quote(hotelOffer);
        expect(priced.cancellation, isNull, reason: '$details');
        expect(priced.quote.id, hotelQuote.id);
      }
    });

    test('quote for an unknown kind sends nothing', () async {
      await expectLater(
        ApiCheckoutRepository(api).quote(unknownKindOffer),
        throwsA(
          isA<TravelFailure>().having(
            (f) => f.code,
            'code',
            'unsupported_kind',
          ),
        ),
      );
      expect(transport.requests, isEmpty);
    });

    test('savedDetails reads the account', () async {
      transport.on(
        'GET',
        '/v1/account',
        (_) => {
          'saved': true,
          'name': 'Example Traveler',
          'email': 'traveler@example.com',
        },
      );
      final saved = await ApiCheckoutRepository(api).savedDetails();
      expect(saved.name, 'Example Traveler');
    });

    test('quote and saved-detail failures pass through', () async {
      await expectFailuresPassThrough(
        'POST',
        '/v1/quotes',
        () => ApiCheckoutRepository(api).quote(hotelOffer),
      );
      await expectFailuresPassThrough(
        'GET',
        '/v1/account',
        () => ApiCheckoutRepository(api).savedDetails(),
      );
    });
  });

  group('TripsRepository', () {
    test('list passes the cursor only when continuing', () async {
      transport.on(
        'GET',
        '/v1/trips',
        (_) => {
          'items': [trip().toJson()],
          'nextCursor': 'next-page',
        },
      );
      final repo = ApiTripsRepository(api);
      final first = await repo.list();
      expect(first.nextCursor, 'next-page');
      await repo.list(cursor: 'next-page');
      expect(transport.requests[0].uri.queryParameters, isEmpty);
      expect(transport.requests[1].uri.queryParameters, {
        'cursor': 'next-page',
      });
    });

    test('get, cancellation quote and cancel hit the trip routes', () async {
      transport
        ..on('GET', '/v1/trips/trip%2F1', (_) => trip(id: 'trip/1').toJson())
        ..on(
          'POST',
          '/v1/trips/trip%2F1/cancellation-quote',
          (_) => {
            'id': 'cq-1',
            'tripId': 'trip/1',
            'currency': 'USD',
            'feeMinor': 2500,
            'refundMinor': 29100,
            'expiresAt': '2027-01-01T00:00:00Z',
            'tier': 'fee',
            'deadlineAt': '2027-02-05T21:00:00.000Z',
          },
        )
        ..on('POST', '/v1/trips/trip%2F1/cancel', (request) {
          expect(request.body, {'quoteId': 'cq-1'});
          return trip(id: 'trip/1', status: 'cancelled').toJson();
        });
      final repo = ApiTripsRepository(api);
      expect((await repo.get('trip/1')).id, 'trip/1');
      final quote = await repo.cancellationQuote('trip/1');
      expect(quote.refundMinor, 29100);
      expect(quote.tierValue, CancellationTier.fee);
      expect(quote.deadlineAt, '2027-02-05T21:00:00.000Z');
      expect(quote.lateFeeMinor, isNull);
      expect((await repo.cancel('trip/1', quote.id)).status, 'cancelled');
    });

    test('trip failures pass through', () async {
      final repo = ApiTripsRepository(api);
      await expectFailuresPassThrough('GET', '/v1/trips', () => repo.list());
      await expectFailuresPassThrough(
        'GET',
        '/v1/trips/t1',
        () => repo.get('t1'),
      );
      await expectFailuresPassThrough(
        'POST',
        '/v1/trips/t1/cancellation-quote',
        () => repo.cancellationQuote('t1'),
      );
      await expectFailuresPassThrough(
        'POST',
        '/v1/trips/t1/cancel',
        () => repo.cancel('t1', 'cq'),
      );
    });
  });

  group('AccountRepository', () {
    test('save sends consent with trimmed details; remove withdraws', () async {
      final bodies = <Map<String, dynamic>?>[];
      transport.on('PUT', '/v1/account', (request) {
        bodies.add(request.body);
        return request.body!['saved'] == true
            ? request.body!
            : {'saved': false};
      });
      final repo = ApiAccountRepository(api);
      final saved = await repo.save(
        name: ' Example Traveler ',
        email: ' traveler@example.com ',
      );
      expect(saved.saved, isTrue);
      final removed = await repo.remove();
      expect(removed.saved, isFalse);
      expect(bodies, [
        {
          'saved': true,
          'name': 'Example Traveler',
          'email': 'traveler@example.com',
        },
        {'saved': false},
      ]);
    });

    test('load, save and remove failures pass through', () async {
      final repo = ApiAccountRepository(api);
      await expectFailuresPassThrough('GET', '/v1/account', repo.load);
      await expectFailuresPassThrough(
        'PUT',
        '/v1/account',
        () => repo.save(name: 'Al', email: 'a@b.co'),
      );
      await expectFailuresPassThrough('PUT', '/v1/account', repo.remove);
    });
  });

  test(
    'a 401 for the current token through any repository ends the session',
    () async {
      var expired = 0;
      api
        ..token = 'synthetic-token'
        ..onUnauthorized = () => expired++;
      transport.on(
        'GET',
        '/v1/trips',
        (_) => throw const TravelFailure('unauthorized', status: 401),
      );
      await expectLater(
        ApiTripsRepository(api).list(),
        throwsA(isA<TravelFailure>()),
      );
      expect(expired, 1);

      // A 403 is a denial, not an expired session.
      transport.on(
        'GET',
        '/v1/trips',
        (_) => throw const TravelFailure('forbidden', status: 403),
      );
      await expectLater(
        ApiTripsRepository(api).list(),
        throwsA(isA<TravelFailure>()),
      );
      expect(expired, 1);
      expect(Session.fromJson(sessionJson('traveler_A')).audience, 'traveler');
    },
  );
}
