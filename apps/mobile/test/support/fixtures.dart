import 'package:djl_contracts/djl_contracts.dart';

/// Synthetic catalog and booking records. No real people or payment data.
const hotelOffer = Offer(
  id: 'mock-hotel',
  kind: 'hotel',
  title: 'Synthetic Harbour Stay',
  subtitle: 'Belize City',
  currency: 'USD',
  totalMinor: 31600,
  baseMinor: 28000,
  taxMinor: 3600,
  propertyFeeMinor: 0,
  unitMinor: 15800,
  terms: 'Synthetic refundable terms.',
  capabilities: ['book', 'cancel'],
  details: {
    'startDate': '2027-02-06',
    'endDate': '2027-02-08',
    'guests': 2,
    'nights': 2,
    'checkIn': '2027-02-06',
    'checkOut': '2027-02-08',
    'room': 'Synthetic garden room',
  },
);

const flightOffer = Offer(
  id: 'mock-flight',
  kind: 'flight',
  title: 'Synthetic Air 101',
  subtitle: 'Toronto Pearson · Belize City',
  currency: 'USD',
  totalMinor: 44500,
  baseMinor: 40500,
  taxMinor: 4000,
  propertyFeeMinor: 0,
  unitMinor: 44500,
  terms: 'Synthetic fare rules.',
  capabilities: ['book'],
  details: {
    'startDate': '2027-02-07',
    'origin': 'YYZ',
    'destination': 'BZE',
    'passengers': 1,
    'cabin': 'Economy',
    'baggage': 'Cabin bag',
    'segments': [
      {
        'origin': 'YYZ',
        'destination': 'BZE',
        'departureLocal': '2027-02-07T08:10:00-05:00',
        'arrivalLocal': '2027-02-07T12:05:00-06:00',
        'stops': 0,
        'durationMinutes': 295,
      },
    ],
  },
);

/// An offer of a kind this build does not know (for example a future airport
/// transfer).
const unknownKindOffer = Offer(
  id: 'mock-unknown',
  kind: 'transfer',
  title: 'Synthetic Airport Transfer',
  subtitle: 'Belize City',
  currency: 'USD',
  totalMinor: 9900,
  baseMinor: 9000,
  taxMinor: 900,
  propertyFeeMinor: 0,
  unitMinor: 4950,
  terms: 'Synthetic rental terms.',
  capabilities: ['book', 'cancel'],
  details: {'segments': <Object>[], 'passengers': 1},
);

const hotelQuote = Quote(
  id: 'synthetic-quote',
  offerId: 'mock-hotel',
  currency: 'USD',
  totalMinor: 31600,
  expiresAt: '2027-01-01T00:00:00Z',
  terms: 'Synthetic refundable terms.',
);

Trip trip({
  String id = 'synthetic-trip',
  String kind = 'hotel',
  String status = 'confirmed',
  String paymentStatus = 'captured',
  List<String> capabilities = const ['book', 'cancel'],
  int version = 1,
}) => Trip(
  id: id,
  kind: kind,
  title: kind == 'hotel' ? 'Synthetic Harbour Stay' : 'Synthetic trip',
  status: status,
  supplierStatus: status == 'confirmed' ? 'accepted' : 'pending',
  paymentStatus: paymentStatus,
  riskStatus: 'allow',
  currency: 'USD',
  totalMinor: 31600,
  refundedMinor: 0,
  version: version,
  terms: 'Synthetic refundable terms.',
  details: {'capabilities': capabilities, 'guests': 2},
);

Map<String, dynamic> sessionJson(String alias) => {
  'token': 'synthetic-session-$alias',
  'alias': alias,
  'role': 'traveler',
  'audience': 'traveler',
};

Offer hotelOfferWith({
  required String id,
  required String title,
  List<String> capabilities = const ['book', 'cancel'],
}) => Offer(
  id: id,
  kind: 'hotel',
  title: title,
  subtitle: hotelOffer.subtitle,
  currency: 'USD',
  totalMinor: 29900,
  baseMinor: 26900,
  taxMinor: 3000,
  propertyFeeMinor: 0,
  unitMinor: 14950,
  terms: 'Synthetic nonrefundable terms.',
  capabilities: capabilities,
  details: hotelOffer.details,
);

/// Car details as the API sends them for a refundable economy rental at
/// Toronto Pearson (synthetic supplier, docs/integrations/car-rentals-spec.md).
Map<String, dynamic> carDetails({
  String pickup = 'YYZ',
  String dropoff = 'YYZ',
  String vehicleClass = 'economy',
  String vehicleName = 'Kia Rio or similar',
  String transmission = 'automatic',
  String supplier = 'Maple Drive',
  int seats = 4,
  int bags = 1,
  bool refundable = true,
  String mileage = 'unlimited',
  String driverAgeBand = '25_69',
  int youngDriverFeeMinor = 0,
  int oneWayFeeMinor = 0,
  String counter = 'in_terminal',
}) => {
  'pickup': pickup,
  'dropoff': dropoff,
  'pickupLabel': 'Toronto Pearson Airport',
  'dropoffLabel': dropoff == 'YYZ'
      ? 'Toronto Pearson Airport'
      : 'Vancouver International Airport',
  'pickupLocal': '2027-02-06T10:00:00',
  'dropoffLocal': '2027-02-09T10:00:00',
  'pickupZone': 'America/Toronto',
  'dropoffZone': dropoff == 'YYZ' ? 'America/Toronto' : 'America/Vancouver',
  'startDate': '2027-02-06',
  'endDate': '2027-02-09',
  'rentalDays': 3,
  'vehicleClass': vehicleClass,
  'vehicleName': vehicleName,
  'seats': seats,
  'bags': bags,
  'doors': 4,
  'transmission': transmission,
  'fuelPolicy': 'full_to_full',
  'airConditioning': true,
  'mileage': mileage,
  'includedKm': mileage == 'limited' ? 600 : null,
  'extraKmMinor': mileage == 'limited' ? 35 : 0,
  'counter': counter,
  'supplier': supplier,
  'supplierCode': 'maple_drive',
  'driverAgeBand': driverAgeBand,
  'drivers': 1,
  'depositMinor': 20000,
  'depositCurrency': 'CAD',
  'youngDriverFeeMinor': youngDriverFeeMinor,
  'oneWayFeeMinor': oneWayFeeMinor,
  'baseMinor': 11700,
  'taxMinor': 1521,
  'feeMinor': youngDriverFeeMinor + oneWayFeeMinor,
  'pickupInstructions':
      'The rental counter is inside the arrivals hall. Bring the lead driver\'s licence and a card for the deposit.',
  if (refundable) ...{
    'lateCancellationFeeMinor': 1500,
    'cancellationDeadline': '2027-02-05T10:00:00',
    'cancellationTimeZone': 'America/Toronto',
    'cancellationDeadlineAt': '2027-02-05T15:00:00.000Z',
  },
};

Offer carOfferWith({
  String id = 'car-refundable',
  String title = 'Kia Rio or similar',
  int totalMinor = 13221,
  bool refundable = true,
  List<String>? capabilities,
  Map<String, dynamic>? details,
}) => Offer(
  id: id,
  kind: 'car',
  title: title,
  subtitle: 'Maple Drive · Toronto Pearson Airport',
  currency: 'USD',
  totalMinor: totalMinor,
  baseMinor: 11700,
  taxMinor: 1521,
  propertyFeeMinor: 0,
  unitMinor: 3900,
  terms: refundable
      ? 'Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs USD 15.00.'
      : 'This prepaid rate is nonrefundable.',
  capabilities:
      capabilities ??
      (refundable
          ? const ['book', 'receipt', 'cancel', 'refund']
          : const ['book', 'receipt']),
  refundable: refundable,
  details: details ?? carDetails(refundable: refundable),
);

final carOffer = carOfferWith();

const carQuote = Quote(
  id: 'synthetic-car-quote',
  offerId: 'car-refundable',
  currency: 'USD',
  totalMinor: 13221,
  expiresAt: '2027-01-07T15:15:00Z',
  terms:
      'Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs USD 15.00.',
);

Trip carTrip({
  String id = 'synthetic-car-trip',
  String status = 'confirmed',
  bool refundable = true,
  int version = 1,
  String? refundStatus,
}) => Trip(
  id: id,
  kind: 'car',
  title: 'Kia Rio or similar',
  status: status,
  supplierStatus: status == 'confirmed' ? 'accepted' : 'unknown',
  paymentStatus: 'captured',
  riskStatus: status == 'held' ? 'hold' : 'allow',
  currency: 'USD',
  totalMinor: 13221,
  refundedMinor: 0,
  version: version,
  terms: 'Synthetic rental terms.',
  details: {
    ...carDetails(refundable: refundable),
    'capabilities': refundable
        ? const ['book', 'receipt', 'cancel', 'refund']
        : const ['book', 'receipt'],
    'passengerName': 'Synthetic Driver',
    'refundStatus': ?refundStatus,
  },
);
