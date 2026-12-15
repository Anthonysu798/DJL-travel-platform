import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import '../features/home/data/discovery.dart';
import 'travel_assets.dart';

import '../features/account/data/account_repository.dart';
import '../features/cars/data/cars_repository.dart';
import '../features/checkout/data/card_payments.dart';
import '../features/checkout/data/checkout_repository.dart';
import '../features/flights/data/flights_repository.dart';
import '../features/home/data/home_browse.dart';
import '../features/hotels/data/hotels_repository.dart';
import '../features/trips/data/trips_repository.dart';
import 'clock.dart';
import 'deadline_watch.dart';
import 'recent_searches.dart';
import 'traveler_session.dart';

/// The source of Explore's boards (docs/design/mobile.md 6.4, PM decision
/// 61): the web home's fixed sample searches on the existing hotel and
/// flight endpoints, so both clients show the same numbers for the same
/// named dates and party. A board whose search fails, or whose sample dates
/// have passed, hides.
abstract interface class HomeBrowse {
  /// The stays for the web's sample hotel search (Feb 6 to Feb 8, 2027, two
  /// guests).
  Future<List<Offer>> sampleStays();

  /// The lowest bookable fares for the web's sample routes (one way,
  /// economy, one traveler on Feb 6, 2027).
  Future<List<Offer>> sampleFares();
}

/// Everything a screen may depend on. Tests replace any repository with a
/// fake; production wires the API-backed implementations.
class AppServices {
  const AppServices({
    required this.session,
    required this.hotels,
    required this.flights,
    required this.cars,
    required this.checkout,
    required this.trips,
    required this.account,
    this.clock = systemClock,
    this.showDemoProfiles = false,
    this.showEnvironmentBadge = false,
    this.homeBrowse,
    this.recentSearches,
    this.cardPayments,
    this.discovery,
    this.namespace,
    AssetBundle? assets,
  }) : _assets = assets;

  final DiscoveryController? discovery;
  final AssetBundle? _assets;
  AssetBundle get assets => _assets ?? rootBundle;
  String? get assetPackage =>
      assets is TravelAssets ? TravelAssets.package : null;
  final String? namespace;
  String preferenceKey(String key) =>
      namespace == null ? key : '$namespace.$key';

  /// The API-backed services. Explore's boards read the web's sample
  /// searches through the session's API ([ApiHomeBrowse]) unless the build
  /// passes another [homeBrowse]; recent searches stay on this device and
  /// clear on every sign-out (PM decisions 61 and 69).
  factory AppServices.live(
    TravelerSession session, {
    Clock clock = systemClock,
    bool showDemoProfiles = false,
    bool showEnvironmentBadge = false,
    HomeBrowse? homeBrowse,
    CardPayments? cardPayments,
    bool enableDiscovery = false,
    AssetBundle? assets,
    String? namespace,
  }) {
    final api = session.api;
    final recents = RecentSearches(
      clock: clock,
      storage: session.storage,
      clearOnSignOut: session,
      installCheck: session.installCheck,
    );
    final discovery = enableDiscovery
        ? DiscoveryController(
            session: session,
            recents: recents,
            clock: clock,
            preferenceKey: (key) => namespace == null ? key : '$namespace.$key',
          )
        : null;
    return AppServices(
      session: session,
      hotels: ApiHotelsRepository(api),
      flights: ApiFlightsRepository(api, assets: assets),
      cars: ApiCarsRepository(api),
      checkout: ApiCheckoutRepository(api),
      trips: ApiTripsRepository(api),
      account: ApiAccountRepository(api),
      clock: clock,
      showDemoProfiles: showDemoProfiles,
      showEnvironmentBadge: showEnvironmentBadge,
      homeBrowse: homeBrowse ?? ApiHomeBrowse(api, discovery: discovery),
      discovery: discovery,
      assets: assets,
      namespace: namespace,
      cardPayments: cardPayments,
      // Behind the session's first-run check, which clears the whole secure
      // store after a fresh install (PM decisions 102 and 132 (1)).
      recentSearches: recents,
    );
  }

  final TravelerSession session;
  final HotelsRepository hotels;
  final FlightsRepository flights;
  final CarsRepository cars;
  final CheckoutRepository checkout;
  final TripsRepository trips;
  final AccountRepository account;
  final Clock clock;

  /// Synthetic Traveler A/B shortcuts. Never true in release builds.
  final bool showDemoProfiles;

  /// The "Local demo" capsule on Explore's brand row. Never true in release
  /// builds.
  final bool showEnvironmentBadge;

  /// Explore's boards. Null hides them (tests, and builds without a source).
  final HomeBrowse? homeBrowse;

  /// The traveler's recent searches on this device (PM decision 61). Null
  /// keeps none.
  final RecentSearches? recentSearches;

  /// Card entry for checkout (Stripe mode, contract v1.2.5). Null keeps the
  /// mock payment options with no request made: every test and fake backend.
  /// The app passes the Stripe implementation (main.dart), which reads the
  /// mode from GET /v1/payment-config and shows the mock options in mock
  /// mode.
  final CardPayments? cardPayments;
}

/// The current time on the app's clock ([AppServices.clock]), or the system
/// clock outside the app scope. Screens read it when they are built, to stop
/// showing a cancellation deadline that has passed since it was fetched. Under
/// a [DeadlineWatch] it is never earlier than a deadline the watch has waited
/// for, and the screen rebuilds when that deadline passes.
DateTime nowIn(BuildContext context) =>
    effectiveNow(context, clockIn(context)());

/// The app's clock, or the system clock outside the app scope.
Clock clockIn(BuildContext context) =>
    AppScope.maybeOf(context)?.clock ?? systemClock;

/// Makes [AppServices] available to the router and the home shell.
class AppScope extends InheritedWidget {
  const AppScope({required this.services, required super.child, super.key});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this context.');
    return scope!.services;
  }

  /// The services in scope, or null above the app (a widget shown alone).
  static AppServices? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()?.services;

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
