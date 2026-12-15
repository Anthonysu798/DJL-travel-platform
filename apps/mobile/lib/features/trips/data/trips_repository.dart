import 'package:djl_contracts/djl_contracts.dart';

import '../../../core/travel_api.dart';

/// The signed-in traveler's bookings and cancellations.
abstract interface class TripsRepository {
  /// One page of trips, newest first. Pass the previous page's `nextCursor`
  /// to continue.
  Future<TripPage> list({String? cursor});

  Future<Trip> get(String id);

  /// A server-priced cancellation quote bound to the trip's current version.
  Future<CancellationQuote> cancellationQuote(String tripId);

  /// Cancels using a quote from [cancellationQuote].
  Future<Trip> cancel(String tripId, String quoteId);
}

class ApiTripsRepository implements TripsRepository {
  const ApiTripsRepository(this._api);

  final TravelApi _api;

  @override
  Future<TripPage> list({String? cursor}) =>
      _api.client.trips({'cursor': ?cursor});

  @override
  Future<Trip> get(String id) => _api.client.trip(id);

  @override
  Future<CancellationQuote> cancellationQuote(String tripId) =>
      _api.client.cancellationQuote(tripId, const Empty());

  @override
  Future<Trip> cancel(String tripId, String quoteId) =>
      _api.client.cancel(tripId, Cancel(quoteId: quoteId));
}
