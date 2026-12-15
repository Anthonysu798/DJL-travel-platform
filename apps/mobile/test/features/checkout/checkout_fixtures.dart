// Synthetic offers and quotes for the checkout goldens and state tests: the
// stay, fare and rental the approved comps draw (docs/design/mobile.md 6.10),
// in the shapes the API sends. No real people, properties or payment data.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';

/// 13:59 UTC on Wednesday, Dec 9, 2026: 08:59 in Toronto.
const compExpiry = '2026-12-09T13:59:00Z';

/// Half an hour before [compExpiry], on the device's clock.
final compNow = DateTime.utc(2026, 12, 9, 13, 30).toLocal();

/// The fee tier the comps show: USD 25.00 until Thu, Jan 7, 2027 · 15:00 in
/// Toronto.
const compFeeTier = {
  'tier': 'fee',
  'feeMinor': 2500,
  'deadlineAt': '2027-01-07T20:00:00.000Z',
};

/// The comp's stay: two nights at a Toronto waterfront hotel for one guest.
Offer compStay({
  int totalMinor = 48600,
  int propertyFeeMinor = 0,
  Map<String, dynamic> extra = const {},
}) => Offer(
  id: 'comp-harbourfront',
  kind: 'hotel',
  title: 'The Harbourfront',
  subtitle: 'Toronto',
  currency: 'USD',
  totalMinor: totalMinor,
  baseMinor: 43000,
  taxMinor: 5600,
  propertyFeeMinor: propertyFeeMinor,
  unitMinor: 24300,
  terms: 'A USD 25.00 fee applies to cancel before check-in.',
  capabilities: const ['book', 'cancel'],
  details: {
    'startDate': '2027-01-08',
    'endDate': '2027-01-10',
    'checkIn': '2027-01-08',
    'checkOut': '2027-01-10',
    'localCheckInTime': '15:00',
    'localCheckOutTime': '11:00',
    'timeZone': 'America/Toronto',
    'nights': 2,
    'guests': 1,
    'room': 'Lake View King',
    'photoPath': '/images/stays/harbourfront.webp',
    'cancellationDeadline': '2027-01-07T15:00:00',
    'cancellationTimeZone': 'America/Toronto',
    'cancellationDeadlineAt': '2027-01-07T20:00:00.000Z',
    'cancellation': compFeeTier,
    ...extra,
  },
);

/// The stay's quote, held until [compExpiry].
Quote compStayQuote({int totalMinor = 48600, String expiresAt = compExpiry}) =>
    Quote(
      id: 'comp-quote',
      offerId: 'comp-harbourfront',
      currency: 'USD',
      totalMinor: totalMinor,
      expiresAt: expiresAt,
      terms: 'A USD 25.00 fee applies to cancel before check-in.',
    );

/// A one-way fare from Toronto to Belize City.
const compFare = Offer(
  id: 'comp-fare',
  kind: 'flight',
  title: 'Maple Air · Economy',
  subtitle: 'Toronto Pearson · Belize City',
  currency: 'USD',
  totalMinor: 43850,
  baseMinor: 39850,
  taxMinor: 4000,
  propertyFeeMinor: 0,
  unitMinor: 43850,
  terms: 'Changes and refunds follow the fare rules.',
  capabilities: ['book'],
  details: {
    'startDate': '2027-01-09',
    'origin': 'YYZ',
    'destination': 'BZE',
    'passengers': 1,
    'cabin': 'Economy',
    'baggage': 'Cabin bag',
    'segments': [
      {
        'origin': 'YYZ',
        'destination': 'BZE',
        'departureLocal': '2027-01-09T08:10:00-05:00',
        'arrivalLocal': '2027-01-09T12:05:00-06:00',
        'departureTimeZone': 'America/Toronto',
        'stops': 0,
        'durationMinutes': 295,
      },
    ],
  },
);

const compFareQuote = Quote(
  id: 'comp-fare-quote',
  offerId: 'comp-fare',
  currency: 'USD',
  totalMinor: 43850,
  expiresAt: compExpiry,
  terms: 'Changes and refunds follow the fare rules.',
);

/// A 409 or other refusal as the API words it.
TravelFailure refusal(
  int status,
  String code, {
  String? field,
  String? message,
  String? retryAfter,
}) => TravelFailure.fromResponse(status, {
  'error': {'code': code, 'message': message ?? 'x', 'field': ?field},
}, retryAfter: retryAfter);
