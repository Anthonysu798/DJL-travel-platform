import 'package:djl_travel/core/travel_navigation.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;

import '../features/account/presentation/pages/saved_details_page.dart';
import '../features/account/presentation/pages/sign_in_page.dart';
import '../features/account/presentation/pages/travel_support_page.dart';
import '../features/account/presentation/widgets/form_sheet_route.dart';
import '../features/cars/domain/rental_counters.dart';
import '../features/cars/presentation/pages/car_results_page.dart';
import '../features/cars/presentation/pages/car_search_controller.dart';
import '../features/cars/presentation/pages/counter_picker_page.dart';
import '../features/cars/presentation/widgets/car_details.dart';
import '../features/checkout/presentation/pages/checkout_page.dart';
import '../features/flights/data/flights_repository.dart';
import '../features/flights/presentation/pages/airport_picker_page.dart';
import '../features/flights/presentation/pages/fare_details_page.dart';
import '../features/flights/presentation/pages/flight_results_page.dart';
import '../features/flights/presentation/pages/flight_search_controller.dart';
import '../features/hotels/presentation/pages/hotel_results_page.dart';
import '../features/hotels/presentation/pages/hotel_search_controller.dart';
import '../features/hotels/presentation/widgets/hotel_kind_view.dart';
import '../features/trips/presentation/pages/receipt_page.dart';
import '../shared/widgets/offer_details.dart';
import '../ui/notices.dart';
import '../ui/shell/shell.dart';
import 'app_services.dart';
import 'offer_kind.dart';

/// A screen the app can open, with its typed arguments. [T] is the value the
/// screen returns when it closes.
sealed class AppRoute<T> {
  const AppRoute();

  /// Stable path, reserved for deep links.
  String get path;

  /// Whether the route opens inside the current section, so the section bar
  /// stays under it (Explore's results, docs/design/mobile.md 3.1). Every
  /// other screen opens above the shell: the bar hides from detail onward
  /// and under every sheet.
  bool get staysInSection => false;

  Route<T> _materialRoute(RouteSettings settings, WidgetBuilder builder) =>
      MaterialPageRoute<T>(settings: settings, builder: builder);
}

/// The stays a hotel search answered (mobile.md 3.2). It carries the search
/// Explore owns, so a deep link to the path alone opens the Unavailable page.
class HotelResultsRoute extends AppRoute<void> {
  const HotelResultsRoute(this.search);
  final HotelSearchController search;

  static const pathName = '/hotels/results';
  @override
  String get path => pathName;
  @override
  bool get staysInSection => true;
}

/// The fares a flight search answered.
class FlightResultsRoute extends AppRoute<void> {
  const FlightResultsRoute(this.search);
  final FlightSearchController search;

  static const pathName = '/flights/results';
  @override
  String get path => pathName;
  @override
  bool get staysInSection => true;
}

/// The cars a rental search answered.
class CarResultsRoute extends AppRoute<void> {
  const CarResultsRoute(this.search);
  final CarSearchController search;

  static const pathName = '/cars/results';
  @override
  String get path => pathName;
  @override
  bool get staysInSection => true;
}

/// The paths of the results routes, where "Back to results" and "Choose
/// another …" return (PM decision 61).
const resultsPaths = {
  HotelResultsRoute.pathName,
  FlightResultsRoute.pathName,
  CarResultsRoute.pathName,
};

/// An offer's detail, opened as its kind's redesigned page from every entry
/// point (PM decision 88): the stub-ending hotel detail, the fare detail or
/// the vehicle detail. A kind this build cannot show keeps the generic
/// details, which fail closed.
class OfferDetailsRoute extends AppRoute<void> {
  const OfferDetailsRoute(this.offer);
  final Offer offer;
  @override
  String get path => '/offer';
}

class CheckoutRoute extends AppRoute<void> {
  const CheckoutRoute(this.offer);
  final Offer offer;

  static const pathName = '/checkout';
  @override
  String get path => pathName;
}

class ReceiptRoute extends AppRoute<void> {
  const ReceiptRoute(this.trip);
  final Trip trip;

  static const pathName = '/trips/receipt';
  @override
  String get path => pathName;
}

/// Sign in or create an account, presented over the current screen, never
/// as a gate (mobile.md 6.2): the iOS large-detent sheet or the Android
/// full-screen dialog, opening in [mode] and closing with `true` once a
/// session opens.
class SignInRoute extends AppRoute<bool> {
  const SignInRoute({this.mode = AuthMode.signIn});

  /// Sign in, or create an account (the invitation's text action).
  final AuthMode mode;

  @override
  String get path => '/sign-in';

  @override
  Route<bool> _materialRoute(RouteSettings settings, WidgetBuilder builder) =>
      DjlFormSheetRoute<bool>(settings: settings, builder: builder);
}

/// The saved traveler details, a page pushed from Account (mobile.md 6.14).
class SavedDetailsRoute extends AppRoute<void> {
  const SavedDetailsRoute();
  @override
  String get path => '/account/details';
}

/// Travel support (PM decision 61): a Read screen built only from the
/// existing booking-help copy, whose topics open My Trips.
class TravelSupportRoute extends AppRoute<void> {
  const TravelSupportRoute();
  @override
  String get path => '/support';
}

/// Returns the chosen airport code. The airport already chosen at the other
/// end of the trip, if any, is [unavailable]: listed, disabled, with its
/// reason ("Your departure" / "Your arrival", PM decision 88). Presented as
/// the iOS large-detent sheet and the Android full-screen dialog (mobile.md
/// 3.3).
class AirportPickerRoute extends AppRoute<String> {
  const AirportPickerRoute({
    required this.title,
    required this.airports,
    this.unavailable,
  });
  final String title;
  final List<Airport> airports;
  final ({String code, String reason})? unavailable;
  @override
  String get path => '/flights/airports';

  @override
  Route<String> _materialRoute(RouteSettings settings, WidgetBuilder builder) =>
      DjlFormSheetRoute<String>(settings: settings, builder: builder);
}

/// Returns the chosen rental counter code. Presented as the iOS large-detent
/// sheet and the Android full-screen dialog (PM decision 88, mobile.md 3.3).
class CounterPickerRoute extends AppRoute<String> {
  const CounterPickerRoute({required this.title, required this.counters});
  final String title;
  final List<RentalLocation> counters;
  @override
  String get path => '/cars/counters';

  @override
  Route<String> _materialRoute(RouteSettings settings, WidgetBuilder builder) =>
      DjlFormSheetRoute<String>(settings: settings, builder: builder);
}

/// Builds every pushed screen from [AppScope], so screens receive their
/// repositories through their constructors.
abstract final class AppRouter {
  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    final route = settings.arguments;
    if (route is! AppRoute || route.path != settings.name) return null;
    return route._materialRoute(
      settings,
      (context) => _page(route, AppScope.of(context)),
    );
  }

  /// Unknown or malformed routes, such as a deep link this build does not
  /// support, open a safe page instead of guessing a destination.
  static Route<dynamic> onUnknownRoute(RouteSettings settings) =>
      MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const UnavailablePage(),
      );

  static Widget _page(AppRoute route, AppServices services) => switch (route) {
    HotelResultsRoute(:final search) => HotelResultsPage(search: search),
    FlightResultsRoute(:final search) => FlightResultsPage(search: search),
    CarResultsRoute(:final search) => CarResultsPage(search: search),
    OfferDetailsRoute(:final offer) => switch (OfferKind.tryParse(offer.kind)) {
      OfferKind.hotel => hotelOfferDetails(offer),
      OfferKind.flight => FareDetailsPage(offer: offer),
      OfferKind.car => CarOfferDetails(offer: offer),
      null => OfferDetails(offer: offer),
    },
    CheckoutRoute(:final offer) => CheckoutPage(
      session: services.session,
      repository: services.checkout,
      offer: offer,
      showDemoProfiles: services.showDemoProfiles,
      cardPayments: services.cardPayments,
    ),
    ReceiptRoute(:final trip) => ReceiptPage(
      session: services.session,
      repository: services.trips,
      initial: trip,
    ),
    SignInRoute(:final mode) => SignInPage(
      session: services.session,
      showDemoProfiles: services.showDemoProfiles,
      initialMode: mode,
    ),
    AirportPickerRoute(:final title, :final airports, :final unavailable) =>
      AirportPickerPage(
        title: title,
        airports: airports,
        unavailable: unavailable,
      ),
    CounterPickerRoute(:final title, :final counters) => CounterPickerPage(
      title: title,
      counters: counters,
    ),
    SavedDetailsRoute() => SavedDetailsPage(
      session: services.session,
      repository: services.account,
    ),
    TravelSupportRoute() => const TravelSupportPage(),
  };
}

/// Opens [AppRoute]s through the router.
abstract final class AppNavigator {
  /// Opens [route]: a results route inside the current section (the section
  /// bar stays), every other route above the shell on the app's root
  /// navigator (the bar hides from detail onward).
  static Future<T?> push<T>(BuildContext context, AppRoute<T> route) =>
      (route.staysInSection ? Navigator.of(context) : travelNavigator(context))
          .pushNamed<T>(route.path, arguments: route);

  /// Opens [route] as [push] does and reports two moments: [shown]
  /// completes once the push transition has finished, so the new page fully
  /// covers the one under it (true), or once the page closed before it got
  /// there (false); [closed] completes with the value the screen returns
  /// when it closes. Explore writes a recent search on [shown], so the page
  /// going away never rebuilds while it is still on screen (PM decision
  /// 102).
  static ({Future<bool> shown, Future<T?> closed}) open<T>(
    BuildContext context,
    AppRoute<T> route,
  ) {
    final navigator = (route.staysInSection
        ? Navigator.of(context)
        : travelNavigator(context));
    final page =
        AppRouter.onGenerateRoute(
              RouteSettings(name: route.path, arguments: route),
            )!
            as Route<T>;
    final closed = navigator.push<T>(page);
    return (shown: shownOf(page), closed: closed);
  }

  /// Completes with true once [route] has finished its entrance and fully
  /// covers the page under it (at once when it already has), or with false
  /// when it leaves first or is on no navigator. It looks after each frame,
  /// since a route's animation reads complete during the first, offstage
  /// frame of its push, while the hero flights are measured.
  static Future<bool> shownOf(Route<dynamic> route) {
    final shown = Completer<bool>();
    void check([Duration? _]) {
      if (route.navigator == null || !route.isActive) {
        shown.complete(false);
        return;
      }
      final arriving =
          route is TransitionRoute &&
          (!(route.animation?.isCompleted ?? false) ||
              (route is ModalRoute && route.offstage));
      if (!arriving) {
        shown.complete(true);
        return;
      }
      SchedulerBinding.instance.addPostFrameCallback(check);
    }

    check();
    return shown.future;
  }

  /// The checkout route each navigator holds per offer id, so checkout opens
  /// at most once per offer (PM decision 20).
  static final _checkouts = Expando<Map<String, Route<void>>>('checkouts');

  /// Opens checkout for [offer], single-flight: a tap while a checkout for
  /// the same offer is being pushed or is already on the stack (a double tap
  /// on Android, a second "Review final quote") is ignored, so two live
  /// checkouts never stack and a second purchase is never one Back away.
  /// Returns whether a checkout was opened.
  static bool openCheckout(BuildContext context, Offer offer) {
    final navigator = travelNavigator(context);
    final open = _checkouts[navigator] ??= <String, Route<void>>{};
    final current = open[offer.id];
    // A route that was created but is not yet installed has no navigator:
    // its push is still pending, so it counts as open too.
    if (current != null && (current.isActive || current.navigator == null)) {
      return false;
    }
    final route = CheckoutRoute(offer);
    final material =
        AppRouter.onGenerateRoute(
              RouteSettings(name: route.path, arguments: route),
            )!
            as Route<void>;
    open[offer.id] = material;
    unawaited(
      navigator.push(material).whenComplete(() {
        if (identical(open[offer.id], material)) open.remove(offer.id);
      }),
    );
    return true;
  }

  /// Shows the receipt for a purchase made in checkout ([context] is the
  /// checkout page's) and takes checkout off the stack (PM decisions 20 and
  /// 125 (4)): Back from the receipt returns to the offer details, never to
  /// a checkout that could quote or pay again.
  ///
  /// The purchasing checkout, every route above it (its price details or
  /// sign-in sheet, open or still closing) and every checkout right beneath
  /// it are removed as the receipt is pushed. A removed route stays drawn,
  /// frozen (PM decision 106), until the receipt has covered it; then it is
  /// disposed. Once the receipt is shown, any checkout route still on the
  /// navigator is removed as well.
  static Future<void> showReceipt(BuildContext context, Trip trip) {
    final navigator = travelNavigator(context);
    final checkout = ModalRoute.of(context);
    final receipt =
        AppRouter.onGenerateRoute(
              RouteSettings(
                name: ReceiptRoute.pathName,
                arguments: ReceiptRoute(trip),
              ),
            )!
            as Route<void>;
    // Routes are offered from the top down; returning false removes one. A
    // closing sheet above checkout must not end the removal early.
    var below = checkout == null || checkout.navigator != navigator;
    final closed = navigator.pushAndRemoveUntil<void>(receipt, (route) {
      if (identical(route, checkout)) {
        below = true;
        return false;
      }
      return below && route.settings.name != CheckoutRoute.pathName;
    });
    unawaited(
      shownOf(receipt).then((shown) {
        if (!shown) return;
        for (final route in [checkout, ...?_checkouts[navigator]?.values]) {
          if (route != null &&
              route.isActive &&
              identical(route.navigator, navigator)) {
            navigator.removeRoute(route);
          }
        }
      }),
    );
    return closed;
  }

  /// "Back to results" and "Choose another …" (PM decision 61): closes every
  /// screen above the nearest results route, so the traveler is back on the
  /// list with its filters kept. An offer opened from elsewhere (an Explore
  /// board, a deep link) returns to the root instead. In the app the results
  /// live inside Explore, under the screens opened above the shell, so
  /// returning to the shell shows them.
  static void backToResults(BuildContext context) =>
      travelNavigator(context).popUntil(
        (route) => route.isFirst || resultsPaths.contains(route.settings.name),
      );

  /// The checkout's "Back to results" and "Choose another …" call this name;
  /// it is [backToResults].
  static void popToHome(BuildContext context) => backToResults(context);

  /// The home shell's "show My Trips" callback, per navigator.
  static final _myTrips = Expando<VoidCallback>('myTrips');

  /// The home shell's "show Explore" callback, per navigator.
  static final _explore = Expando<VoidCallback>('explore');

  /// Registers how the home shell on [navigator] selects its Explore tab
  /// ([show] null unregisters it).
  static void registerExplore(NavigatorState navigator, VoidCallback? show) =>
      _explore[navigator] = show;

  /// The Explore callback registered for [navigator], if any.
  static VoidCallback? exploreOf(NavigatorState navigator) =>
      _explore[navigator];

  /// Registers how the home shell on [navigator] selects its My Trips tab
  /// ([show] null unregisters it).
  static void registerMyTrips(NavigatorState navigator, VoidCallback? show) =>
      _myTrips[navigator] = show;

  /// The My Trips callback registered for [navigator], if any.
  static VoidCallback? myTripsOf(NavigatorState navigator) =>
      _myTrips[navigator];

  /// Closes every pushed screen and opens the My Trips tab, where a booking
  /// made with a purchase key is listed and a pending one can be retried
  /// with the same key (PM decision 24). Without a home shell (a screen shown
  /// alone) it only returns home.
  static void openMyTrips(BuildContext context) {
    final navigator = travelNavigator(context);
    navigator.popUntil((route) => route.isFirst);
    _myTrips[navigator]?.call();
  }
}

/// An unknown route, or a path whose arguments do not match it (mobile.md
/// 6.16): the title "Unavailable", one neutral notice, and Back as the only
/// way out.
class UnavailablePage extends StatelessWidget {
  const UnavailablePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DjlNavBar(title: trCopy(context, 'Unavailable')),
          UnavailableState(),
        ],
      ),
    );
  }
}
