import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/offer_kind.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/validation/field_rules.dart';
import 'package:djl_travel/features/checkout/data/checkout_repository.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';

void main() {
  test('known wire values parse; unknown ones never fall through', () {
    expect(OfferKind.tryParse('hotel'), OfferKind.hotel);
    expect(OfferKind.tryParse('flight'), OfferKind.flight);
    expect(OfferKind.tryParse('car'), OfferKind.car);
    for (final unknown in ['transfer', 'Car', 'cars', 'Flight', '', null]) {
      expect(OfferKind.tryParse(unknown), isNull, reason: '$unknown');
    }
  });

  test('require fails closed with unsupported_kind', () {
    expect(
      () => OfferKind.require('transfer'),
      throwsA(
        isA<TravelFailure>().having((f) => f.code, 'code', 'unsupported_kind'),
      ),
    );
  });

  test('every kind has a registered view and unknown kinds have none', () {
    for (final kind in OfferKind.values) {
      expect(offerKindView(kind.wire)?.kind, kind);
    }
    expect(offerKindView('transfer'), isNull);
    expect(offerKindView('cars'), isNull);
  });

  test('kind views carry their own copy', () {
    expect(offerKindView('hotel')!.chooseAnotherLabel, 'Choose another room');
    expect(
      offerKindView('flight')!.chooseAnotherLabel,
      'Back to flight search',
    );
    expect(
      offerKindView('flight')!.pendingStatusLabel,
      'Ticket issuance pending',
    );
    expect(offerKindView('hotel')!.hasPayAtProperty, isTrue);
    expect(offerKindView('flight')!.hasPayAtProperty, isFalse);
    final car = offerKindView('car')!;
    expect(car.chooseAnotherLabel, 'Back to car search');
    expect(car.pendingStatusLabel, 'Rental confirmation pending');
    expect(car.hasPayAtProperty, isFalse);
    expect(car.travelerName, TravelerNameRule.leadDriver);
    expect(car.travelerLabel, 'Lead driver');
    expect(offerKindView('hotel')!.travelerName, TravelerNameRule.traveler);
    expect(offerKindView('flight')!.travelerLabel, 'Traveler');
  });

  test('car quote requests carry the rental, never a price', () {
    final car = quoteRequestFor(carOffer).toJson();
    expect(car, {
      'offerId': 'car-refundable',
      'quantity': 1,
      'startDate': '2027-02-06',
      'endDate': '2027-02-09',
      'pickup': 'YYZ',
      'dropoff': 'YYZ',
      'pickupDate': '2027-02-06',
      'pickupTime': '10:00',
      'dropoffDate': '2027-02-09',
      'dropoffTime': '10:00',
      'driverAge': '25_69',
    });
    final oneWay = quoteRequestFor(
      carOfferWith(
        details: carDetails(
          dropoff: 'YVR',
          driverAgeBand: '21_24',
          oneWayFeeMinor: 7500,
        ),
      ),
    );
    expect(oneWay.dropoff, 'YVR');
    expect(oneWay.driverAgeValue, DriverAgeBand.age21To24);
  });

  test('a car quote fails closed when the rental is incomplete', () {
    final noPickup = Map<String, dynamic>.of(carDetails())..remove('pickup');
    expect(
      () => quoteRequestFor(carOfferWith(details: noPickup)),
      throwsA(
        isA<TravelFailure>().having((f) => f.code, 'code', 'invalid_route'),
      ),
    );
    final badTime = {...carDetails(), 'dropoffLocal': '2027-02-09'};
    expect(
      () => quoteRequestFor(carOfferWith(details: badTime)),
      throwsA(
        isA<TravelFailure>().having((f) => f.code, 'code', 'invalid_dates'),
      ),
    );
  });

  test('quote requests use the party size key of the kind', () {
    final hotel = quoteRequestFor(hotelOffer).toJson();
    expect(hotel, {
      'offerId': 'mock-hotel',
      'quantity': 2,
      'startDate': '2027-02-06',
      'endDate': '2027-02-08',
    });
    final flight = quoteRequestFor(flightOffer).toJson();
    expect(flight, {
      'offerId': 'mock-flight',
      'quantity': 1,
      'startDate': '2027-02-07',
      'origin': 'YYZ',
      'destination': 'BZE',
    });
    expect(flight.containsKey('totalMinor'), isFalse);
  });

  test('a quote is never requested for an unknown kind', () {
    expect(
      () => quoteRequestFor(unknownKindOffer),
      throwsA(isA<TravelFailure>()),
    );
  });
}
