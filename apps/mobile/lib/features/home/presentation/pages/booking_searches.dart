import 'dart:async';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/app_config.dart';
import '../../../../core/app_router.dart';
import '../../../../core/app_services.dart';
import '../../../../core/offer_kind.dart';
import '../../../../core/recent_searches.dart';
import '../../../../core/travel_icons.dart';
import '../../../cars/presentation/pages/cars_page.dart';
import '../../../flights/presentation/pages/flights_page.dart';
import '../../../hotels/presentation/pages/hotel_pickers.dart'
    show RecentVertical;
import '../../../hotels/presentation/pages/hotels_page.dart';
import '../../data/home_boards.dart';
import '../widgets/explore_boards.dart';

/// The searches Explore keeps for as long as it lives, one per product,
/// with the boards' sample search and the traveler's recent searches. Each
/// search ticket and the results route it pushes share its search, so both
/// keep their state across Back (docs/design/mobile.md 3.2).
///
/// A search sent from any vertical's ticket (or from the ticket sheet over
/// its results, or a board row) is kept as a recent search on this device
/// (PM decisions 61 and 69): the vertical, the place, the dates (with a car
/// search's times) and the party, nothing more. A filter re-search is not a
/// new search and is not kept. Only a search that got an answer, stays or
/// none, is kept; a failed one never is (PM decision 121). It is written
/// once it has answered and Explore is covered by the results route it
/// pushed, after the push has finished ([covered], [commitRecent]), so the
/// outgoing Explore never rebuilds under the transition (PM decision 102,
/// motion review MF8).
class ExploreSearches {
  /// [boards], when given, is the shell's, shared with My Trips: its owner
  /// loads and disposes it.
  ExploreSearches(AppServices services, {HomeBoardsSource? boards})
    : _services = services,
      _owner = services.session.generation,
      _ownsBoards = boards == null,
      hotels = HotelSearchController(
        repository: services.hotels,
        clock: services.clock,
      ),
      flights = FlightSearchController(
        repository: services.flights,
        clock: services.clock,
      ),
      cars = CarSearchController(
        repository: services.cars,
        clock: services.clock,
      ),
      recents = services.recentSearches,
      boards =
          boards ??
          HomeBoardsSource(browse: services.homeBrowse, clock: services.clock),
      fares =
          boards?.fares ??
          HomeFaresSource(browse: services.homeBrowse, clock: services.clock) {
    services.session.addListener(_accountChanged);
    hotels.addListener(_hotelSent);
    flights.addListener(_flightSent);
    cars.addListener(_carSent);
    this.boards.addListener(_boardsChanged);
    unawaited(recents?.load());
    if (_ownsBoards) {
      unawaited(this.boards.load());
    } else {
      _boardsChanged();
    }
  }

  void applyDefaults(DiscoveryHome data) {
    final d = data.defaults;
    final first = data.plans.firstOrNull;
    final city = data.destinations
        .where((item) => item.id == first?.destinationId)
        .firstOrNull;
    hotels.restore(
      destination: city?.name ?? data.destinations.firstOrNull?.name ?? '',
      checkIn: DateTime.parse(first?.start ?? d.stayStart),
      checkOut: DateTime.parse(first?.end ?? d.stayEnd),
      guests: first?.guests ?? d.guests,
    );
    flights
      ..chooseAirport(outbound: true, code: d.origin)
      ..chooseAirport(outbound: false, code: d.destination)
      ..chooseDates(depart: DateTime.parse(d.flightDate));
    if (d.weekends.isNotEmpty &&
        cars.repository.counters.any((c) => c.code == d.pickup)) {
      cars.restore(
        pickup: d.pickup,
        pickupDate: DateTime.parse(d.weekends.first.start),
        dropoffDate: DateTime.parse(d.weekends.first.end),
      );
    }
  }

  final AppServices _services;
  int _owner;
  void _accountChanged() {
    if (_owner == _services.session.generation) return;
    _owner = _services.session.generation;
    // Retain the public result but never append an earlier account's
    // delayed search to the next traveler's recent history.
    _held.clear();
  }

  final bool _ownsBoards;

  final HotelSearchController hotels;
  final FlightSearchController flights;
  final CarSearchController cars;

  /// The traveler's recent searches, or null when the build keeps none.
  final RecentSearches? recents;

  /// Explore's hotel boards.
  final HomeBoardsSource boards;

  /// Explore's "Fly from Canada" board, loaded when Flights first shows.
  final HomeFaresSource fares;

  // Keep history private until a successful search is actually shown.
  // This covers fast cached answers, a sheet editing existing results,
  // Back during the transition and responses from an earlier account.
  int _presentation = 0;
  bool _shown = false;

  Future<void> openResults(
    BuildContext context,
    AppRoute<void> route,
    void Function(Future<bool> shown) hold,
  ) async {
    final presentation = ++_presentation;
    _shown = false;
    final opened = AppNavigator.open(context, route);
    hold(opened.shown);
    if (await opened.shown && presentation == _presentation) {
      _shown = true;
      commitRecent();
    }
    await opened.closed;
    if (presentation == _presentation) {
      _shown = false;
      _held.clear();
    }
  }

  /// Each vertical's last search seen ([HotelSearchController.sent] and the
  /// like), so each search is followed once.
  final _seen = <String, Object>{};

  /// Each vertical's search sent last that is not kept yet: the request it
  /// sent, the entry it would keep and whether it has answered.
  final _held = <String, ({Object sent, RecentSearch entry, bool answered})>{};

  /// Follows [vertical]'s search: a new one is held as [entry] until it
  /// answers; one that answers ([listed]: stays or none) is kept once
  /// Explore is covered, at once when it already is (a search sent from
  /// the ticket sheet over the results); one that fails is dropped. A
  /// newer search replaces one still held.
  void _follow(
    String vertical, {
    required Object? sent,
    required bool refining,
    required bool searching,
    required bool listed,
    required RecentSearch Function() entry,
  }) {
    if (sent == null) return;
    if (!identical(_seen[vertical], sent)) {
      _seen[vertical] = sent;
      // A filter re-search is not a new search.
      if (refining) return;
      _held[vertical] = (sent: sent, entry: entry(), answered: false);
    }
    final held = _held[vertical];
    if (held == null || !identical(held.sent, sent) || held.answered) return;
    if (searching) return;
    if (!listed) {
      _held.remove(vertical);
      return;
    }
    _held[vertical] = (sent: sent, entry: held.entry, answered: true);
    if (_shown) commitRecent();
  }

  /// Writes every search held that has answered.
  void commitRecent() {
    for (final vertical in _held.keys.toList()) {
      final held = _held[vertical]!;
      if (!held.answered) continue;
      _held.remove(vertical);
      unawaited(recents?.add(held.entry));
    }
  }

  void _hotelSent() => _follow(
    RecentVertical.hotel,
    sent: hotels.sent,
    refining: hotels.refining,
    searching: hotels.searching,
    listed: hotels.offers != null,
    entry: () {
      final sent = hotels.sent!;
      return RecentSearch(
        vertical: RecentVertical.hotel,
        place: sent.destination.trim(),
        start: sent.checkIn,
        end: sent.checkOut,
        party: sent.guests,
      );
    },
  );

  void _flightSent() => _follow(
    RecentVertical.flight,
    sent: flights.sent,
    refining: flights.refining,
    searching: flights.searching,
    listed: flights.offers != null,
    entry: () {
      final sent = flights.sent!;
      return RecentSearch(
        vertical: RecentVertical.flight,
        place: '${sent.origin}-${sent.destination}',
        start: sent.depart,
        end: sent.returnDate,
        party: sent.passengers,
      );
    },
  );

  void _carSent() => _follow(
    RecentVertical.car,
    sent: cars.sent,
    refining: cars.refining,
    searching: cars.searching,
    listed: cars.offers != null,
    entry: () {
      final sent = cars.sent!;
      final oneWay = sent.dropoff.code != sent.pickup.code;
      return RecentSearch(
        vertical: RecentVertical.car,
        // A one-way rental keeps both counters, as a route does.
        place: oneWay
            ? '${sent.pickup.code}-${sent.dropoff.code}'
            : sent.pickup.code,
        start: sent.pickupDate,
        end: sent.dropoffDate,
        startTime: sent.pickupTime,
        endTime: sent.dropoffTime,
      );
    },
  );

  /// The places of the sample search are the destination picker's "Places
  /// we cover"; when that search fails the picker says so and reads it
  /// again as it opens (PM decision 134 (1)).
  void _boardsChanged() {
    final loaded = boards.phase == BoardsPhase.loaded ? boards.boards : null;
    hotels.reportPlaces(
      [
        for (final place in loaded?.places ?? const <PlaceEntry>[])
          DestinationSuggestion(
            city: place.place.city,
            region: place.place.regionLine,
            stays: place.stays,
          ),
      ],
      reading: boards.phase == BoardsPhase.loading,
      failed: boards.phase == BoardsPhase.failed,
      reread: boards.load,
    );
  }

  /// Whether [vertical]'s search is running, so its ticket is locked.
  bool searching(String vertical) => switch (vertical) {
    RecentVertical.flight => flights.searching,
    RecentVertical.car => cars.searching,
    _ => hotels.searching,
  };

  /// Fills [entry]'s vertical's ticket with the whole search it keeps.
  /// Nothing is searched until the traveler asks. A ticket whose search is
  /// running is locked (mobile.md 6.4), so it is left as it is and false is
  /// returned.
  bool restore(RecentSearch entry) {
    if (searching(entry.vertical)) return false;
    switch (entry.vertical) {
      case RecentVertical.flight:
        final codes = entry.place.split('-');
        if (codes.length != 2) return false;
        flights
          ..chooseAirport(outbound: true, code: codes.first)
          ..chooseAirport(outbound: false, code: codes.last)
          ..setRoundTrip(entry.end != null)
          ..chooseDate(outbound: true, selection: entry.start);
        if (entry.end case final DateTime end) {
          flights.chooseDate(outbound: false, selection: end);
        }
        if (entry.party case final int party) flights.setPassengers(party);
      case RecentVertical.car:
        // The whole search (PM decision 125): both counters of a one-way
        // rental, both dates and both times; an entry kept before times
        // were gets the ticket's 10:00 at both ends.
        final codes = entry.place.split('-');
        cars.restore(
          pickup: codes.first,
          dropoff: codes.length == 2 ? codes.last : null,
          pickupDate: entry.start,
          dropoffDate: entry.end,
          pickupTime: entry.startTime,
          dropoffTime: entry.endTime,
        );
      default:
        hotels.restore(
          destination: entry.place,
          checkIn: entry.start,
          checkOut: entry.end,
          guests: entry.party,
        );
    }
    return true;
  }

  void dispose() {
    _presentation++;
    _held.clear();
    _services.session.removeListener(_accountChanged);
    hotels.removeListener(_hotelSent);
    flights.removeListener(_flightSent);
    cars.removeListener(_carSent);
    boards.removeListener(_boardsChanged);
    if (_ownsBoards) boards.dispose();
    if (_ownsBoards) fares.dispose();
    hotels.dispose();
    flights.dispose();
    cars.dispose();
  }
}

/// Shared search controls for the Home booking engine.
class SearchProduct {
  const SearchProduct({
    required this.kind,
    required this.label,
    required this.icon,
    required this.landmark,
    required this.build,
  });

  final OfferKind kind;
  final String label;
  final TravelIconData icon;

  /// The search form's accessibility landmark.
  final String landmark;

  /// The product's search ticket, on the search Explore keeps for it; a
  /// search it sends opens its results from [context] at once
  /// ([openResults]).
  final Widget Function(BuildContext context, ExploreSearches searches) build;
}

/// Home keeps all three forms. Guide details use the same result controllers.
List<SearchProduct> searchProducts({bool stays = staysEnabled}) => [
  for (final kind in OfferKind.values)
    if (stays || kind != OfferKind.hotel)
      switch (kind) {
        OfferKind.hotel => SearchProduct(
          kind: kind,
          label: 'Hotels',
          icon: TravelIcons.hotel,
          landmark: hotelLandmark,
          build: (context, searches) => HotelSearchForm(
            search: searches.hotels,
            onSent: () => searches.openResults(
              context,
              HotelResultsRoute(searches.hotels),
              searches.hotels.holdWhileOpening,
            ),
          ),
        ),
        OfferKind.flight => SearchProduct(
          kind: kind,
          label: 'Flights',
          icon: TravelIcons.flight,
          landmark: flightLandmark,
          build: (context, searches) => FlightSearchForm(
            search: searches.flights,
            onSent: () => searches.openResults(
              context,
              FlightResultsRoute(searches.flights),
              searches.flights.holdWhileOpening,
            ),
          ),
        ),
        OfferKind.car => SearchProduct(
          kind: kind,
          label: 'Cars',
          icon: TravelIcons.car,
          landmark: carLandmark,
          build: (context, searches) => CarSearchForm(
            search: searches.cars,
            onSent: () => searches.openResults(
              context,
              CarResultsRoute(searches.cars),
              searches.cars.holdWhileOpening,
            ),
          ),
        ),
      },
];

// Kept as a public description for clients embedding the booking controls.
const exploreLead = 'Explore';
