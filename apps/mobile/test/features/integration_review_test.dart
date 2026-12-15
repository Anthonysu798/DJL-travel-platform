// Cross-flow wiring, independent integration review (P7). The integrator's
// integration_wiring_test.dart opens each detail by pushing its route; these
// tests reach every redesigned page from the screens that open it (results,
// Explore's stay board, a recent search) and check the rest of PM decisions
// 80, 81 and 88 end to end: the airport picker with no other end chosen,
// the counter picker from the Cars ticket on both platforms, the one sign-in
// sheet from My Trips, Account and a session the server ended, checkout's
// sign-in behaviours on iOS (where the page stays on stage under the sheet),
// landing on Explore, and the API's CANCELLATION_DEADLINE on the receipt.
// Each rule is checked both ways.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/presentation/pages/sign_in_page.dart';
import 'package:djl_travel/features/account/presentation/widgets/form_sheet_route.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/counter_picker_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_details.dart';
import 'package:djl_travel/features/checkout/data/checkout_repository.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/airport_picker_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/fare_details_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/flights/presentation/widgets/fare_view.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/features/trips/data/trips_repository.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/hotel_search_driver.dart';
import '../support/drivers/sign_in_driver.dart' show openSignIn;
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import 'home/fake_home_browse.dart';
import 'trips/trip_fixtures.dart';

const _ended = TravelerSession.endedMessage;
const _unauthorized = TravelFailure('unauthorized', status: 401);

void _tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 2400);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

/// The whole app over [transport], with Explore's optional sources.
Future<AppServices> _app(
  WidgetTester tester, {
  FakeTransport? transport,
  String? signedInAs = 'traveler_A',
  FakeHotelsRepository? hotels,
  FakeCheckoutRepository? checkout,
  HomeBrowse? browse,
  List<RecentSearch> recent = const [],
}) async {
  _tall(tester);
  final session = await testSession(
    transport: transport,
    signedInAs: signedInAs,
  );
  RecentSearches? recents;
  if (recent.isNotEmpty) {
    recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
    for (final entry in recent) {
      await recents.add(entry);
    }
  }
  final base = testServices(session, hotels: hotels, checkout: checkout);
  final services = AppServices(
    session: base.session,
    hotels: base.hotels,
    flights: base.flights,
    cars: base.cars,
    checkout: base.checkout,
    trips: base.trips,
    account: base.account,
    clock: base.clock,
    showDemoProfiles: true,
    homeBrowse: browse,
    recentSearches: recents,
  );
  await tester.pumpWidget(TravelApp(services: services));
  await tester.pumpAndSettle();
  return services;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The offer detail on top is [offer]'s redesigned page, opened through the
/// router's [OfferDetailsRoute], ending with the price stub that carries
/// [caption] and [total]; the total is counted [inPage] times in the page
/// body and once in the stub (PM decision 61, item 12).
Finder _inPage(Finder finder) => inPage(finder);

void _expectRedesignedDetail(
  WidgetTester tester,
  Offer offer, {
  required String? caption,
  required String total,
  int inPage = 1,
}) {
  final details = find.byType(OfferDetails);
  expect(details, findsOneWidget);
  final route = ModalRoute.of(tester.element(details))!;
  expect(route.settings.name, '/offer');
  expect(
    route.settings.arguments,
    isA<OfferDetailsRoute>().having((r) => r.offer.id, 'offer id', offer.id),
  );
  final page = tester.widget<OfferDetails>(details);
  expect(page.offer.id, offer.id);
  expect(page.priceStub, isTrue);
  expect(page.priceStubCaption, caption);
  expect(priceStub(), findsOneWidget);
  expect(
    find.descendant(of: priceStub(), matching: find.text(total)),
    findsOneWidget,
  );
  expect(_inPage(find.text(total)), findsNWidgets(inPage));
  expect(find.text('Review final quote'), findsOneWidget);
}

/// The one sign-in sheet of the app ([SignInRoute], PM decision 81) is up:
/// the iOS large-detent sheet or the Android full-screen dialog, holding the
/// form itself, never an invitation inside a sheet.
void _expectTheSignInSheet(WidgetTester tester) {
  final page = find.byType(SignInPage);
  expect(page, findsOneWidget);
  final route = ModalRoute.of(tester.element(page))!;
  expect(route, isA<DjlFormSheetRoute<bool>>());
  expect(route.settings.name, const SignInRoute().path);
  final ios = defaultTargetPlatform == TargetPlatform.iOS;
  expect((route as DjlFormSheetRoute<bool>).presentsSheet, ios);
  expect(route.fullscreenDialog, !ios);
  expect(
    find.descendant(of: page, matching: find.byType(InvitationBlock)),
    findsNothing,
  );
}

final _phones = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.iOS,
});

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('every entry point opens the kind\'s redesigned detail (PM decision '
      '88)', () {
    testWidgets('hotel results open the stub-ending hotel detail; Back '
        'returns to the results', (tester) async {
      await _app(tester);
      await hotelSearch.enterDestination(tester, 'Belize');
      await _tap(tester, find.text('Search hotels'));
      await _tap(tester, resultCard(hotelOffer.title));
      _expectRedesignedDetail(
        tester,
        hotelOffer,
        caption: hotelPriceStubCaption(hotelOffer),
        total: 'USD 316.00',
      );
      expect(find.byType(FareDetailsPage), findsNothing);
      expect(find.byType(CarOfferDetails), findsNothing);
      await tester.tap(backControl());
      await tester.pumpAndSettle();
      expect(find.byType(OfferDetails), findsNothing);
      expect(resultCard(hotelOffer.title), findsOneWidget);
    });

    testWidgets('flight results open the fare detail', (tester) async {
      await _app(tester);
      await _tap(tester, vertical('Flights'));
      await _tap(tester, find.text('Search flights'));
      await _tap(tester, resultCard(flightOffer.title));
      expect(find.byType(FareDetailsPage), findsOneWidget);
      expect(find.byType(CarOfferDetails), findsNothing);
      _expectRedesignedDetail(
        tester,
        flightOffer,
        caption: fareStubCaption(flightOffer),
        total: 'USD 445.00',
        // One passenger on one segment: the per-passenger, per-segment price
        // equals the trip total, so the page body shows the amount on those
        // two rows, and the trip total itself once.
        inPage: 2,
      );
      expect(inPage(find.text('Trip total')), findsOneWidget);
    });

    testWidgets('car results open the vehicle detail through the router', (
      tester,
    ) async {
      await _app(tester);
      await _tap(tester, vertical('Cars'));
      await _tap(tester, find.text('Search cars'));
      await _tap(tester, resultCard(carOffer.title));
      expect(find.byType(CarOfferDetails), findsOneWidget);
      expect(find.byType(FareDetailsPage), findsNothing);
      _expectRedesignedDetail(
        tester,
        carOffer,
        caption: carPriceStubCaption(carOffer),
        total: 'USD 132.21',
      );
    });

    testWidgets('a stay from the guide opens the stub-ending hotel '
        'detail', (tester) async {
      final catalog = sampleCatalog();
      await _app(tester, hotels: FakeHotelsRepository((_) async => catalog));
      await _tap(tester, tab('Explore'));
      await _tap(tester, find.text('Banff').first);
      await _tap(tester, find.byKey(const ValueKey('place-stay')));
      await _tap(tester, resultCard('Yorkville Court'));
      final stay = tester.widget<OfferDetails>(find.byType(OfferDetails)).offer;
      expect(stay.id, 'stay-yorkville');
      _expectRedesignedDetail(
        tester,
        stay,
        caption: hotelPriceStubCaption(stay),
        total: 'USD 427.00',
      );
    });

    testWidgets('a recent search, sent again, leads to the same redesigned '
        'detail', (tester) async {
      final hotels = FakeHotelsRepository();
      await _app(
        tester,
        hotels: hotels,
        recent: [
          RecentSearch(
            vertical: 'hotel',
            place: 'Halifax',
            start: DateTime(2027, 2, 10),
            end: DateTime(2027, 2, 12),
            party: 3,
          ),
        ],
      );
      await _tap(tester, find.text('Halifax'));
      await _tap(tester, find.text('Search hotels'));
      expect(hotels.searches.last.destination, 'Halifax');
      expect(hotels.searches.last.guests, 3);
      await _tap(tester, resultCard(hotelOffer.title));
      _expectRedesignedDetail(
        tester,
        hotelOffer,
        caption: hotelPriceStubCaption(hotelOffer),
        total: 'USD 316.00',
      );
    });

    testWidgets('a kind this build does not know, opened by its path, keeps '
        'the generic details with no stub', (tester) async {
      await _app(tester);
      AppNavigator.push(
        tester.element(find.byType(HomeShell)),
        const OfferDetailsRoute(unknownKindOffer),
      );
      await tester.pumpAndSettle();
      final page = tester.widget<OfferDetails>(find.byType(OfferDetails));
      expect(page.priceStub, isFalse);
      expect(priceStub(), findsNothing);
      expect(find.text('Review final quote'), findsNothing);
    });
  });

  group('pickers (PM decision 88, mobile.md 3.3)', () {
    testWidgets('with no arrival chosen, the departure picker disables '
        'nothing', (tester) async {
      _tall(tester);
      final flights = FakeFlightsRepository();
      final services = testServices(await testSession(), flights: flights);
      final search = FlightSearchController(
        repository: flights,
        clock: services.clock,
      )..destination = '';
      addTearDown(search.dispose);
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(
            body: FlightsPage(
              repository: flights,
              clock: services.clock,
              controller: search,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(cell('From ·'));
      await tester.pumpAndSettle();
      final picker = tester.widget<AirportPickerPage>(
        find.byType(AirportPickerPage),
      );
      expect(picker.unavailable, isNull);
      expect(find.text('Your arrival'), findsNothing);
      expect(find.text('Your departure'), findsNothing);
    });

    testWidgets('with both ends chosen, each picker names the other end', (
      tester,
    ) async {
      _tall(tester);
      final flights = FakeFlightsRepository();
      final services = testServices(await testSession(), flights: flights);
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(
            body: FlightsPage(repository: flights, clock: services.clock),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(cell('From ·'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AirportPickerPage>(find.byType(AirportPickerPage))
            .unavailable,
        (code: 'BZE', reason: 'Your arrival'),
      );
      await tester.tap(sheetDismissControl());
      await tester.pumpAndSettle();
      await tester.tap(cell('To ·'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AirportPickerPage>(find.byType(AirportPickerPage))
            .unavailable,
        (code: 'YYZ', reason: 'Your departure'),
      );
    });

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      testWidgets('$platform: the Cars ticket opens the counter picker as '
          '${platform == TargetPlatform.iOS ? 'the large-detent sheet' : 'a '
                    'full-screen dialog'}', (tester) async {
        _tall(tester);
        final cars = FakeCarsRepository();
        final services = testServices(await testSession(), cars: cars);
        await tester.pumpWidget(
          TestApp(
            services: services,
            platform: platform,
            home: Scaffold(
              body: CarsPage(repository: cars, clock: services.clock),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(cell('Pick-up · YYZ'));
        await tester.pumpAndSettle();
        final route =
            ModalRoute.of(tester.element(find.byType(CounterPickerPage)))!
                as DjlFormSheetRoute<Object?>;
        final ios = platform == TargetPlatform.iOS;
        expect(route.settings.name, '/cars/counters');
        expect(route.presentsSheet, ios);
        expect(route.fullscreenDialog, !ios);
        expect(route.opaque, !ios);
        // The ticket stays on stage under the iOS sheet only.
        expect(find.text('Rent a car'), ios ? findsOneWidget : findsNothing);
      });
    }
  });

  group('one sign-in sheet everywhere (PM decision 81)', () {
    testWidgets('My Trips and Account raise it', (tester) async {
      await _app(tester, signedInAs: null);
      for (final section in ['My Trips', 'Profile']) {
        await tester.tap(tab(section));
        await tester.pumpAndSettle();
        await openSignIn(tester);
        await tester.pumpAndSettle();
        _expectTheSignInSheet(tester);
        await tester.tap(find.byTooltip('Close').last);
        await tester.pumpAndSettle();
        expect(find.byType(SignInPage), findsNothing);
      }
    }, variant: _phones);

    testWidgets('a session the server ended raises it, once', (tester) async {
      final services = await _app(tester);
      await tester.tap(tab('My Trips'));
      await tester.pumpAndSettle();
      services.session.api.onUnauthorized!();
      await tester.pumpAndSettle();
      _expectTheSignInSheet(tester);
      expect(
        find.descendant(
          of: find.byType(SignInPage),
          matching: find.text(_ended),
        ),
        findsOneWidget,
      );
    }, variant: _phones);

    testWidgets('signing in on the session-ended sheet lands on Explore, '
        'signed in', (tester) async {
      final transport = FakeTransport();
      final services = await _app(tester, transport: transport);
      await tester.tap(tab('My Trips'));
      await tester.pumpAndSettle();
      services.session.api.onUnauthorized!();
      await tester.pumpAndSettle();
      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
      await _tap(tester, find.text('Sign in as Traveler A'));
      expect(services.session.alias, 'traveler_A');
      expect(find.byType(SignInPage), findsNothing);
      expect(find.byKey(const ValueKey('guide-search')), findsOneWidget);
    });

    testWidgets('a session that ends in checkout keeps checkout once its '
        'sheet closes, never Explore', (tester) async {
      final services = await _app(tester, checkout: FakeCheckoutRepository());
      await tester.tap(tab('My Trips'));
      await tester.pumpAndSettle();
      AppNavigator.openCheckout(
        tester.element(find.byType(HomeShell)),
        hotelOffer,
      );
      await tester.pumpAndSettle();
      expect(find.text('Pay USD 316.00'), findsOneWidget);
      services.session.api.onUnauthorized!();
      await tester.pumpAndSettle();
      // Checkout raised the sheet; the app raised no second one.
      _expectTheSignInSheet(tester);
      await tester.tap(find.byTooltip('Close').last);
      await tester.pumpAndSettle();
      expect(find.byType(SignInPage), findsNothing);
      expect(find.byType(CheckoutPage), findsOneWidget);
      expect(find.text(_ended), findsOneWidget);
      expect(find.text('Find a stay'), findsNothing);
    });
  });

  testWidgets('a session that ends while checkout\'s price details are up '
      'closes them and raises one sign-in sheet over checkout', (tester) async {
    final services = await _app(tester, checkout: FakeCheckoutRepository());
    AppNavigator.openCheckout(
      tester.element(find.byType(HomeShell)),
      hotelOffer,
    );
    await tester.pumpAndSettle();
    await _tap(
      tester,
      find.descendant(of: priceStub(), matching: find.text(hotelOffer.title)),
    );
    expect(find.byType(PriceDetailsSheet), findsOneWidget);
    services.session.api.onUnauthorized!();
    await tester.pumpAndSettle();
    expect(find.byType(PriceDetailsSheet, skipOffstage: false), findsNothing);
    _expectTheSignInSheet(tester);
    await tester.tap(find.byTooltip('Close').last);
    await tester.pumpAndSettle();
    expect(find.byType(CheckoutPage), findsOneWidget);
    expect(find.text('Find a stay'), findsNothing);
  });

  group('checkout\'s sign-in sheet (PM decision 81)', () {
    late FakeTransport transport;
    late TravelerSession session;

    Future<void> pumpCheckout(
      WidgetTester tester,
      CheckoutRepository Function(TravelerSession session) build, {
      String? signedInAs,
      TargetPlatform platform = TargetPlatform.iOS,
    }) async {
      _tall(tester);
      session = await testSession(transport: transport, signedInAs: signedInAs);
      final repository = build(session);
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, checkout: repository),
          platform: platform,
          home: CheckoutPage(
            session: session,
            repository: repository,
            offer: hotelOffer,
            showDemoProfiles: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    setUp(() => transport = FakeTransport());

    testWidgets('iOS: while the sheet is up "Your session ended" is the '
        'sheet\'s alone; once it closes the page says it once', (tester) async {
      await pumpCheckout(
        tester,
        (_) => FakeCheckoutRepository(),
        signedInAs: 'traveler_A',
      );
      session.api.onUnauthorized!();
      await tester.pumpAndSettle();
      final sheet = find.byType(SignInPage);
      expect(sheet, findsOneWidget);
      // The page stays on stage under the iOS sheet.
      expect(find.byType(InvitationBlock), findsWidgets);
      expect(find.text(_ended, skipOffstage: false), findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.text(_ended)),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Close').last);
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(find.text(_ended, skipOffstage: false), findsOneWidget);
      expect(find.byKey(InvitationBlock.signInKey), findsOneWidget);
    });

    testWidgets('signing in on the sheet requests the quote once, after the '
        'sheet reports a session; nothing while it is up', (tester) async {
      final checkout = FakeCheckoutRepository();
      await pumpCheckout(tester, (_) => checkout);
      await tester.tap(find.byKey(InvitationBlock.signInKey));
      await tester.pumpAndSettle();
      _expectTheSignInSheetOn(tester, TargetPlatform.iOS);
      expect(checkout.quoted, isEmpty);
      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
      await _tap(tester, find.text('Sign in as Traveler B'));
      expect(find.byType(SignInPage), findsNothing);
      expect(checkout.quoted, [hotelOffer]);
      expect(find.text('Pay USD 316.00'), findsOneWidget);
    });

    for (final viaSheet in [true, false]) {
      testWidgets('a purchase still being recovered skips the quote when the '
          'account signs in again ${viaSheet ? 'on the sheet' : 'with no '
                    'sheet up'}', (tester) async {
        var quotes = 0;
        final keys = <String>[];
        transport
          ..on('POST', '/v1/quotes', (_) {
            quotes++;
            return hotelQuote.toJson();
          })
          ..on('GET', '/v1/account', (_) => {'saved': false})
          ..on('POST', '/v1/bookings', (request) {
            keys.add(request.headers['Idempotency-Key']!);
            throw _unauthorized;
          });
        await pumpCheckout(
          tester,
          (session) => ApiCheckoutRepository(session.api),
          signedInAs: 'traveler_A',
          platform: TargetPlatform.android,
        );
        expect(quotes, 1);
        await _tap(tester, find.byKey(const ValueKey('checkout-consent')));
        await _tap(tester, find.text('Pay USD 316.00'));
        expect(session.alias, isNull);
        expect(find.byType(SignInPage), findsOneWidget);

        transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
        if (viaSheet) {
          await _tap(tester, find.text('Sign in as Traveler A'));
        } else {
          await tester.tap(find.byTooltip('Close').last);
          await tester.pumpAndSettle();
          expect(find.byType(SignInPage), findsNothing);
          expect(await session.signIn('traveler_A'), isTrue);
          await tester.pumpAndSettle();
        }
        expect(session.pendingPurchase?.key, keys.single);
        expect(quotes, 1);
        expect(find.text('Retry same purchase'), findsOneWidget);
      });
    }
  });

  group('the API\'s CANCELLATION_DEADLINE on the receipt (PM decision 80)', () {
    Future<void> review(WidgetTester tester, String code) async {
      _tall(tester);
      final transport = FakeTransport();
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      final trip = stayTrip();
      transport
        ..on('GET', '/v1/trips/${trip.id}', (_) => trip.toJson())
        ..on(
          'POST',
          '/v1/trips/${trip.id}/cancellation-quote',
          (_) => throw TravelFailure.fromResponse(409, {
            'error': {
              'code': code,
              'message': 'The cancellation deadline has passed.',
            },
          }),
        );
      final trips = ApiTripsRepository(session.api);
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, trips: trips),
          home: const Scaffold(body: Text('Under the receipt')),
        ),
      );
      AppNavigator.push(
        tester.element(find.text('Under the receipt')),
        ReceiptRoute(trip),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Review cancellation'));
    }

    testWidgets('allowed: CANCELLATION_DEADLINE reads "The cancellation '
        'deadline has passed."', (tester) async {
      await review(tester, 'CANCELLATION_DEADLINE');
      expect(find.text('The cancellation deadline has passed.'), findsWidgets);
      expect(
        find.text('This action could not be completed. Try again.'),
        findsNothing,
      );
    });

    testWidgets('denied: NOT_CANCELLABLE keeps its own sentence, even when the '
        'server words it as the deadline', (tester) async {
      await review(tester, 'NOT_CANCELLABLE');
      expect(
        find.text(
          'This trip cannot be cancelled online. Check the booking terms.',
        ),
        findsWidgets,
      );
      expect(find.text('The cancellation deadline has passed.'), findsNothing);
    });
  });
}

/// [_expectTheSignInSheet] for a screen shown with [platform]'s theme
/// (TestApp), where the default target platform stays Android.
void _expectTheSignInSheetOn(WidgetTester tester, TargetPlatform platform) {
  final page = find.byType(SignInPage);
  expect(page, findsOneWidget);
  final route = ModalRoute.of(tester.element(page))!;
  expect(route, isA<DjlFormSheetRoute<bool>>());
  expect(route.settings.name, const SignInRoute().path);
  final ios = platform == TargetPlatform.iOS;
  expect((route as DjlFormSheetRoute<bool>).presentsSheet, ios);
  expect(route.fullscreenDialog, !ios);
}
