import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/foundation.dart';

import '../../../core/clock.dart';
import '../../../core/app_config.dart';
import '../../../core/travel_api.dart';

/// An airport the traveler can pick.
@immutable
class Airport {
  const Airport(this.code, this.name, {this.city});

  final String? city;

  final String code;
  final String name;

  bool matches(String query) {
    final needle = query.trim().toLowerCase();
    return needle.isEmpty || '$code $name'.toLowerCase().contains(needle);
  }
}

/// A flight search as the traveler entered it.
@immutable
class FlightSearch {
  const FlightSearch({
    required this.origin,
    required this.destination,
    required this.depart,
    required this.passengers,
    this.returnDate,
    this.cabin,
    this.refundable = false,
  });

  final String origin;
  final String destination;
  final DateTime depart;
  final DateTime? returnDate;
  final int passengers;

  /// A cabin filter, or null for any cabin.
  final String? cabin;

  /// "Refundable only": the server keeps fares whose current cancellation
  /// tier is free or fee (refundable=true, the same filter as the web).
  final bool refundable;

  Map<String, String> toQuery() => {
    'origin': origin,
    'destination': destination,
    'startDate': calendarDate(depart),
    if (returnDate case final DateTime value) 'endDate': calendarDate(value),
    'guests': '$passengers',
    if (cabin case final String value) 'cabin': value,
    if (refundable) 'refundable': 'true',
  };
}

/// Flight availability and the airports this build offers.
abstract interface class FlightsRepository {
  /// Airports the synthetic catalog serves. A live adapter replaces this with
  /// an API location lookup without changing the screens.
  List<Airport> get airports;

  Future<List<Offer>> search(FlightSearch search);
}

/// The airports the local mock catalog serves: every airport of the API's
/// flight catalog (services/api/src/integrations/travel/shared/airports.mjs),
/// which the Explore boards' six sample routes and the flight fixtures
/// use, each with its name (PM decision 125). The ticket, the airport
/// picker and the boards read this one list, and its names are the web's
/// own airport list word for word (`airportOptions` in
/// apps/web/src/features/hotels/search-form.tsx: "YUL — Montréal" is
/// named "Montréal"), pinned by a parity test (PM decision 129 (3)). An
/// offer, checkout and a receipt keep showing the label the server sends
/// for the same airport. The first six keep their order, so the picker
/// lists them where it always has.
const syntheticAirports = [
  Airport('YYZ', 'Toronto Pearson'),
  Airport('BZE', 'Belize City'),
  Airport('JFK', 'New York Kennedy'),
  Airport('LGA', 'New York LaGuardia'),
  Airport('MIA', 'Miami'),
  Airport('YUL', 'Montréal'),
  Airport('YVR', 'Vancouver'),
  Airport('YYC', 'Calgary'),
  Airport('LHR', 'London Heathrow'),
  Airport('CDG', 'Paris Charles de Gaulle'),
  Airport('HND', 'Tokyo Haneda'),
];

class ApiFlightsRepository implements FlightsRepository {
  ApiFlightsRepository(this._api, {AssetBundle? assets})
    : _assets = assets ?? rootBundle;
  final AssetBundle _assets;

  // The directory is shared with the web app. It contains place names
  // and codes only. Availability and every price come from DJL.
  List<Airport>? _directory;
  Future<void>? _loading;
  Future<void> loadDirectory() => _loading ??= _readDirectory();

  Future<void> _readDirectory() async {
    final data = await _assets.loadString('assets/duffel-airports.json');
    _directory = await compute(parseAirports, data);
  }

  final TravelApi _api;

  @override
  List<Airport> get airports =>
      _directory ?? (providerSandbox ? const [] : syntheticAirports);

  @override
  Future<List<Offer>> search(FlightSearch search) =>
      fetchFares(_api, search.toQuery());
}

/// Both discovery and search require a current supplier quote window.
/// Synthetic catalog flights have no expiry and cannot be shown here.
Future<List<Offer>> fetchFares(TravelApi api, Map<String, String> query) async {
  final items = (await api.client.flights(query)).items;
  if (!providerSandbox || items.isEmpty) return items;
  final now = DateTime.now();
  final current = items.where((offer) {
    final expiry = offer.details['expiresAt'];
    return expiry is String &&
        (DateTime.tryParse(expiry)?.isAfter(now) ?? false);
  }).toList();
  if (current.isEmpty) throw const TravelFailure('provider_unavailable');
  return current;
}

List<Airport> parseAirports(String data) {
  final all = <String, Airport>{};
  for (final item in (jsonDecode(data) as List).cast<Map<String, dynamic>>()) {
    final code = item['code'] as String;
    final name = item['name'] as String;
    final city = item['city'] as String? ?? '';
    final label =
        city.isEmpty || name.toLowerCase().contains(city.toLowerCase())
        ? name
        : '$city · $name';
    all[code] = Airport(code, label, city: city.isEmpty ? null : city);
  }
  return [
    for (final code in ['YYZ', 'YVR', 'YUL', 'YYC', 'JFK', 'LHR', 'HND', 'CDG'])
      ?all.remove(code),
    ...all.values,
  ];
}

/// Prioritize exact three-letter codes over incidental name matches.
List<Airport> matchingAirports(List<Airport> airports, String query) {
  final term = query.trim().toUpperCase();
  final results = airports.where((a) => a.matches(term)).take(60).toList();
  if (term.length == 3) {
    final exact = airports.where((a) => a.code == term).firstOrNull;
    if (exact != null) {
      results.remove(exact);
      results.insert(0, exact);
    }
  }
  return results;
}
