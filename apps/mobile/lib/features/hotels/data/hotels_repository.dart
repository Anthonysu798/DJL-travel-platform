import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/foundation.dart';

import '../../../core/travel_api.dart';
import '../../../core/clock.dart';

/// A hotel search as the traveler entered it.
@immutable
class HotelSearch {
  const HotelSearch({
    required this.destination,
    required this.checkIn,
    required this.checkOut,
    required this.guests,
    this.refundable = false,
  });

  final String destination;
  final DateTime checkIn;
  final DateTime checkOut;
  final int guests;

  /// "Refundable only": the server keeps rates whose current cancellation
  /// tier is free or fee (refundable=true, the same filter as flights and the
  /// web, PM decision 21). The app applies no tier rule of its own.
  final bool refundable;

  Map<String, String> toQuery() => {
    'destination': destination.trim(),
    'startDate': calendarDate(checkIn),
    'endDate': calendarDate(checkOut),
    'guests': '$guests',
    if (refundable) 'refundable': 'true',
  };
}

/// Hotel availability. Prices and availability come from the API.
abstract interface class HotelsRepository {
  Future<List<Offer>> search(HotelSearch search);
}

class ApiHotelsRepository implements HotelsRepository {
  const ApiHotelsRepository(this._api);

  final TravelApi _api;

  @override
  Future<List<Offer>> search(HotelSearch search) async =>
      (await _api.client.hotels(search.toQuery())).items;
}
