import 'package:djl_contracts/djl_contracts.dart';

import '../../../core/travel_api.dart';
import '../domain/rental_counters.dart';
import '../domain/rental_rules.dart';

/// Rental car availability and the counters this build offers.
abstract interface class CarsRepository {
  /// Counters the synthetic catalog serves. A live adapter replaces this with
  /// an API location lookup without changing the screens.
  List<RentalLocation> get counters;

  /// One page of offers for [request]. Pass the previous page's nextCursor
  /// as [cursor] to continue the same search.
  Future<OfferPage> search(RentalRequest request, {String? cursor});
}

class ApiCarsRepository implements CarsRepository {
  const ApiCarsRepository(this._api);

  final TravelApi _api;

  @override
  List<RentalLocation> get counters => rentalLocations;

  @override
  Future<OfferPage> search(RentalRequest request, {String? cursor}) =>
      _api.client.cars({...request.toQuery(), 'cursor': ?cursor});
}

/// The typed car details of [details] (an offer's or a trip's), or null when
/// they are missing or malformed. Screens fail closed on null.
///
/// The optional cancellation tier (contract 1.2.2) is read separately with
/// cancellationStatusOf, so a malformed tier alone never hides the rental.
CarDetails? carDetailsOf(Map<String, dynamic> details) {
  for (final candidate in [
    details,
    if (details.containsKey('cancellation'))
      {...details}..remove('cancellation'),
  ]) {
    try {
      return CarDetails.fromJson(candidate);
    } on Object {
      continue;
    }
  }
  return null;
}
