import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/foundation.dart';

import 'home_browse.dart';
import 'discovery.dart';

/// The web's licensed destination photographs, by city (apps/web/src/lib/
/// places.ts, credited in docs/design/licenses/photo-credits.md), bundled
/// under `assets/images/destinations/<name>-160.webp`. A city without one is
/// not on the places board, as on the web.
const destinationPhotos = {
  'Toronto': 'toronto',
  'Vancouver': 'vancouver',
  'Banff': 'banff',
  'Québec City': 'quebec-city',
  'Muskoka': 'muskoka',
  'Tofino': 'tofino',
  'Whistler': 'whistler',
  'New York': 'new-york',
  'London': 'london',
  'Paris': 'paris',
  'Tokyo': 'tokyo',
};

/// The bundled photograph of [city], or null.
String? destinationPhotoAsset(String city) => switch (destinationPhotos[city]) {
  final String name => 'assets/images/destinations/$name-160.webp',
  null => null,
};

/// Where an offer is, read from its subtitle the way the web reads it
/// ("Toronto, Ontario, Canada": city, region, country).
@immutable
class OfferPlace {
  const OfferPlace(this.city, this.region, this.country);

  factory OfferPlace.of(Offer offer) {
    final parts = [for (final part in offer.subtitle.split(',')) part.trim()];
    return OfferPlace(
      parts.first,
      parts.length > 2 ? parts[1] : '',
      parts.length > 1 ? parts.last : '',
    );
  }

  final String city;
  final String region;
  final String country;

  /// "Ontario, Canada", or the country alone.
  String get regionLine =>
      [region, country].where((part) => part.isNotEmpty).join(', ');

  /// "Toronto, Ontario", or the city and country without a region.
  String get cityLine => [
    city,
    if (region.isNotEmpty) region else country,
  ].where((part) => part.isNotEmpty).join(', ');
}

/// What a stay costs in all for the sample nights: the server's stay total,
/// or the online total plus the fee paid at the property.
int sampleStayTotal(Offer offer) =>
    offer.details['stayTotalMinor'] as int? ??
    offer.totalMinor + offer.propertyFeeMinor;

/// A stay of the sample search on the "Stays worth the trip" rail.
@immutable
class StayEntry {
  const StayEntry(this.offer, {this.nights = HomeSamples.stayNights});
  final int nights;

  final Offer offer;

  OfferPlace get place => OfferPlace.of(offer);
  int get totalMinor => sampleStayTotal(offer);

  /// The total divided by the sample nights, rounded as the web rounds it.
  int get perNightMinor => (totalMinor / nights).round();
}

/// A city on the "Coast to coast, and beyond" board: its stays in the
/// sample search and the lowest nightly price among them.
@immutable
class PlaceEntry {
  const PlaceEntry({
    required this.place,
    required this.stays,
    required this.fromPerNightMinor,
    required this.currency,
    required this.photoAsset,
  });

  final OfferPlace place;
  final int stays;
  final int fromPerNightMinor;
  final String currency;
  final String photoAsset;
}

/// The two hotel boards built from one sample stay search, computed as the
/// web computes them (apps/web/src/features/home/home-data.ts): the
/// photographed stays only; places grouped by city in the order they first
/// appear, each with its count and its lowest "a night" price; every count
/// in the basis lines taken from the loaded data.
@immutable
class HomeBoards {
  const HomeBoards({
    required this.stays,
    required this.places,
    required this.countries,
  });

  factory HomeBoards.from(
    List<Offer> offers, {
    DiscoveryController? discovery,
    int nights = HomeSamples.stayNights,
  }) {
    final featured = [
      for (final offer in offers)
        if (discovery != null ||
            '${offer.details['photoPath'] ?? ''}'.startsWith('/images/stays/'))
          StayEntry(offer, nights: nights.clamp(1, 30)),
    ];
    final byCity = <String, List<StayEntry>>{};
    for (final stay in featured) {
      (byCity[stay.place.city] ??= []).add(stay);
    }
    final places = [
      for (final MapEntry(key: city, value: stays) in byCity.entries)
        if ((discovery == null
                ? destinationPhotoAsset(city)
                : discovery.imageFor(city)?.url)
            case final String photo)
          PlaceEntry(
            place: stays.first.place,
            stays: stays.length,
            fromPerNightMinor: stays
                .map((stay) => stay.perNightMinor)
                .reduce((a, b) => a < b ? a : b),
            currency: stays.first.offer.currency,
            photoAsset: photo,
          ),
    ];
    return HomeBoards(
      stays: featured,
      places: places,
      countries: {for (final stay in featured) stay.place.country}.length,
    );
  }

  final List<StayEntry> stays;
  final List<PlaceEntry> places;

  /// The countries of every photographed stay (the web's count).
  final int countries;

  bool get isEmpty => stays.isEmpty;

  /// The places board's basis line, the web's words with the loaded counts:
  /// "11 cities in 5 countries. Prices are per night for the same sample
  /// dates."
  String get placesLine =>
      '${places.length} ${places.length == 1 ? 'city' : 'cities'} in '
      '$countries ${countries == 1 ? 'country' : 'countries'}. '
      'Prices are per night for the same sample dates.';
}
