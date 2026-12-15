// Synthetic fares shaped like the API's flight offers (services/api travel
// kinds flight.mjs): segment codes and labels, local wall times and zones,
// dayOffset, durationMinutes, stops, layover and layoverMinutes. For the
// flights package's own tests and goldens; the shared fixtures stay in
// test/support/fixtures.dart.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/flights/data/flights_repository.dart';

Map<String, dynamic> _segment({
  required String from,
  required String to,
  required String depart,
  required String arrive,
  required int minutes,
  int dayOffset = 0,
  String? layover,
  int? layoverMinutes,
}) => {
  'origin': from,
  'destination': to,
  'originLabel': _label(from),
  'destinationLabel': _label(to),
  'departureLocal': depart,
  'arrivalLocal': arrive,
  'departureTimeZone': _zone(from),
  'arrivalTimeZone': _zone(to),
  'dayOffset': dayOffset,
  'durationMinutes': minutes,
  'stops': layover == null ? 0 : 1,
  'layover': ?layover,
  'layoverMinutes': ?layoverMinutes,
};

String _label(String code) =>
    syntheticAirports.firstWhere((airport) => airport.code == code).name;

String _zone(String code) => switch (code) {
  'BZE' => 'America/Belize',
  'YYZ' => 'America/Toronto',
  'YUL' => 'America/Toronto',
  'MIA' => 'America/New_York',
  _ => 'America/New_York',
};

/// A fare from YYZ to BZE on 2027-02-07 (and back on [returnDate]): the
/// overnight one stops in MIA and lands the next day.
Offer fare({
  required String id,
  required String carrier,
  required String cabin,
  required int baseMinor,
  required int taxMinor,
  bool refundable = true,
  bool overnight = false,
  String? returnDate,
  int passengers = 1,
  Map<String, dynamic>? cancellation,
  List<String> capabilities = const ['book', 'cancel'],
}) {
  final segments = [
    overnight
        ? _segment(
            from: 'YYZ',
            to: 'BZE',
            depart: '2027-02-07T22:30:00',
            arrive: '2027-02-08T06:15:00',
            minutes: 525,
            dayOffset: 1,
            layover: 'MIA',
            layoverMinutes: 95,
          )
        : _segment(
            from: 'YYZ',
            to: 'BZE',
            depart: '2027-02-07T09:30:00',
            arrive: '2027-02-07T13:15:00',
            minutes: 285,
          ),
    if (returnDate != null)
      _segment(
        from: 'BZE',
        to: 'YYZ',
        depart: '${returnDate}T10:40:00',
        arrive: '${returnDate}T16:45:00',
        minutes: 305,
      ),
  ];
  final total = baseMinor + taxMinor;
  return Offer(
    id: id,
    kind: 'flight',
    title: carrier,
    subtitle: 'Toronto Pearson · Belize City',
    currency: 'USD',
    totalMinor: total,
    baseMinor: baseMinor,
    taxMinor: taxMinor,
    propertyFeeMinor: 0,
    unitMinor: total ~/ (segments.length * passengers),
    terms: 'Fare rules apply. Changes are not offered online.',
    capabilities: capabilities,
    details: {
      'startDate': '2027-02-07',
      'endDate': ?returnDate,
      'origin': 'YYZ',
      'destination': 'BZE',
      'passengers': passengers,
      'carrier': carrier,
      'cabin': cabin,
      'baggage': refundable
          ? 'Cabin bag and one checked bag'
          : 'Cabin bag only',
      'durationMinutes': segments.first['durationMinutes'],
      'segments': segments,
      'cancellation': ?cancellation,
    },
  );
}

/// Three one-way fares: a nonstop, an overnight one-stop and a premium.
final oneWayFares = [
  fare(
    id: 'flight-direct',
    carrier: 'Coastal Airways',
    cabin: 'Economy Light',
    baseMinor: 42000,
    taxMinor: 6150,
    refundable: false,
  ),
  fare(
    id: 'flight-overnight',
    carrier: 'Air Meridian',
    cabin: 'Economy',
    baseMinor: 38200,
    taxMinor: 5650,
    overnight: true,
  ),
  fare(
    id: 'flight-premium',
    carrier: 'Air Meridian',
    cabin: 'Premium Economy',
    baseMinor: 53500,
    taxMinor: 7950,
  ),
];

/// The overnight fare as a round trip, back on 2027-02-14.
final roundTripFare = fare(
  id: 'flight-overnight-return',
  carrier: 'Air Meridian',
  cabin: 'Economy',
  baseMinor: 76400,
  taxMinor: 11300,
  overnight: true,
  returnDate: '2027-02-14',
  cancellation: const {
    'tier': 'fee',
    'feeMinor': 7500,
    'deadlineAt': '2027-02-06T03:30:00.000Z',
  },
);

/// The nonstop fare with a free cancellation tier, for fare detail.
final directFare = fare(
  id: 'flight-direct-free',
  carrier: 'Coastal Airways',
  cabin: 'Economy',
  baseMinor: 42000,
  taxMinor: 6150,
  cancellation: const {
    'tier': 'free',
    'feeMinor': 0,
    'deadlineAt': '2027-02-06T14:30:00.000Z',
  },
);

/// The lost connection, as the API client reports it.
const offline = TravelFailure('offline', uncertain: true);

/// A 429 with a Retry-After of [seconds].
TravelFailure rateLimited(String seconds) => TravelFailure.fromResponse(429, {
  'error': {'code': 'RATE_LIMITED', 'message': 'x'},
}, retryAfter: seconds);

/// The server refusing the filter itself (a 4xx: no Retry).
final refused = TravelFailure.fromResponse(400, {
  'error': {
    'code': 'INVALID_QUERY',
    'message': 'Choose nonstop or up to one stop.',
    'field': 'refundable',
  },
});
