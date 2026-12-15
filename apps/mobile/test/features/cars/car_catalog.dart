// Synthetic rental cars for the P3 tests and goldens (fixtures.dart stays
// frozen; new car fixtures live here). Every name, supplier and price is
// invented.
import 'package:djl_contracts/djl_contracts.dart';

import '../../support/fixtures.dart';

/// 2027-01-07 09:00 in Toronto: the cars screens' clock.
final carsNow = DateTime.utc(2027, 1, 7, 14);

/// The free tier a 1.2.2 server sends for the default rental (pick-up Sat,
/// Feb 6, 2027 10:00 Toronto; free until 24 hours before).
const freeTier = {
  'tier': 'free',
  'feeMinor': 0,
  'deadlineAt': '2027-02-05T15:00:00.000Z',
  'lateFeeMinor': 1500,
};

/// The late tier inside the last 24 hours before pick-up.
const lateTier = {
  'tier': 'late',
  'feeMinor': 1500,
  'deadlineAt': '2027-02-06T15:00:00.000Z',
  'lateFeeMinor': 1500,
};

/// The economy rental with the server's free tier.
final freeEconomy = carOfferWith(
  details: {...carDetails(), 'cancellation': freeTier},
);

/// A prepaid compact with a manual gearbox.
final prepaidManual = carOfferWith(
  id: 'car-manual-compact',
  title: 'Volkswagen Golf or similar',
  totalMinor: 12882,
  refundable: false,
  details: carDetails(
    vehicleClass: 'compact',
    vehicleName: 'Volkswagen Golf or similar',
    transmission: 'manual',
    supplier: 'Harbour Car Hire',
    seats: 5,
    bags: 2,
    refundable: false,
  ),
);

/// A seven-seat minivan at the shuttle lot.
final shuttleMinivan = carOfferWith(
  id: 'car-minivan',
  title: 'Chrysler Pacifica or similar',
  totalMinor: 27798,
  details: {
    ...carDetails(
      vehicleClass: 'minivan',
      vehicleName: 'Chrysler Pacifica or similar',
      seats: 7,
      bags: 4,
      counter: 'shuttle',
    ),
    'cancellation': freeTier,
  },
);

/// A premium car with limited mileage, inside the late tier.
final lateFeePremium = carOfferWith(
  id: 'car-premium',
  title: 'BMW 3 Series or similar',
  totalMinor: 33561,
  details: {
    ...carDetails(
      vehicleClass: 'premium',
      vehicleName: 'BMW 3 Series or similar',
      supplier: 'Harbour Car Hire',
      seats: 5,
      bags: 3,
      mileage: 'limited',
    ),
    'cancellation': lateTier,
  }..removeWhere((key, _) => key.startsWith('cancellationDeadline')),
);

/// A one-way rental with the young driver and one-way fees. As the API
/// prices it, the offer's pre-tax price is the rental plus both fees, the
/// 13% sales tax is on all of it, and the total adds up: USD 117.00 + 75.00
/// + 75.00 + 34.71 = USD 301.71.
final oneWayYoungDriver = Offer.fromJson({
  ...carOfferWith(
    id: 'car-one-way',
    details: {
      ...carDetails(
        dropoff: 'YVR',
        driverAgeBand: '21_24',
        youngDriverFeeMinor: 7500,
        oneWayFeeMinor: 7500,
      ),
      'taxMinor': 3471,
      'cancellation': freeTier,
    },
  ).toJson(),
  'baseMinor': 11700 + 15000,
  'taxMinor': 3471,
  'totalMinor': 11700 + 15000 + 3471,
});

/// The four cars a default search lists.
final List<Offer> carCatalog = [
  freeEconomy,
  prepaidManual,
  shuttleMinivan,
  lateFeePremium,
];
