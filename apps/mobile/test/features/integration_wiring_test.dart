// Cross-flow wiring after the mobile redesign merge (integrator): the per-kind
// offer detail from every entry point and the picker presentation (PM
// decision 88), the one sign-in sheet over checkout (decision 81), landing on
// Explore after a session-ended sheet and from My Trips' empty state
// (decision 81, mobile.md 6.3 and 6.12), and Explore's board order (decision
// 83). Each rule is checked both ways.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/presentation/widgets/form_sheet_route.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/cars/presentation/pages/counter_picker_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_details.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/airport_picker_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/fare_details_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import 'home/fake_home_browse.dart';

void _tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 2400);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

/// Opens [offer]'s detail through the router's [OfferDetailsRoute] over a
/// plain screen, as results, Explore's boards and deep links open it.
Future<void> _openDetail(WidgetTester tester, Offer offer) async {
  _tall(tester);
  final services = testServices(await testSession(signedInAs: 'traveler_A'));
  await tester.pumpWidget(
    TestApp(
      services: services,
      home: const Scaffold(body: Text('Under the detail')),
    ),
  );
  AppNavigator.push(
    tester.element(find.text('Under the detail')),
    OfferDetailsRoute(offer),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('offer detail per kind (PM decision 88)', () {
    testWidgets('a hotel opens the stub-ending hotel detail; the total is '
        'once in the page and once in the stub', (tester) async {
      await _openDetail(tester, hotelOffer);
      final details = tester.widget<OfferDetails>(find.byType(OfferDetails));
      expect(details.priceStub, isTrue);
      expect(details.priceStubCaption, hotelPriceStubCaption(hotelOffer));
      expect(find.text('Hotel details'), findsOneWidget);
      expect(priceStub(), findsOneWidget);
      expect(inPage(find.text('USD 316.00')), findsOneWidget);
      expect(
        find.descendant(of: priceStub(), matching: find.text('USD 316.00')),
        findsOneWidget,
      );
    });

    testWidgets('a flight opens the fare detail', (tester) async {
      await _openDetail(tester, flightOffer);
      expect(find.byType(FareDetailsPage), findsOneWidget);
      expect(find.text('Fare details'), findsOneWidget);
      expect(priceStub(), findsOneWidget);
      expect(
        find.descendant(of: priceStub(), matching: find.text('USD 445.00')),
        findsOneWidget,
      );
      expect(find.byType(CarOfferDetails), findsNothing);
    });

    testWidgets('a car opens the vehicle detail', (tester) async {
      await _openDetail(tester, carOffer);
      expect(find.byType(CarOfferDetails), findsOneWidget);
      expect(find.text('Rental details'), findsOneWidget);
      expect(priceStub(), findsOneWidget);
      expect(inPage(find.text('USD 132.21')), findsOneWidget);
      expect(
        find.descendant(of: priceStub(), matching: find.text('USD 132.21')),
        findsOneWidget,
      );
      expect(find.byType(FareDetailsPage), findsNothing);
    });

    testWidgets('a kind this build does not know keeps the generic details '
        'with nothing to book', (tester) async {
      await _openDetail(tester, unknownKindOffer);
      final details = tester.widget<OfferDetails>(find.byType(OfferDetails));
      expect(details.priceStub, isFalse);
      expect(priceStub(), findsNothing);
      expect(find.byType(FareDetailsPage), findsNothing);
      expect(find.byType(CarOfferDetails), findsNothing);
      expect(find.text('Review final quote'), findsNothing);
    });
  });

  group('pickers (PM decision 88, mobile.md 3.3)', () {
    Future<void> pumpFlights(
      WidgetTester tester,
      TargetPlatform platform,
    ) async {
      _tall(tester);
      final flights = FakeFlightsRepository();
      final services = testServices(await testSession(), flights: flights);
      await tester.pumpWidget(
        TestApp(
          services: services,
          platform: platform,
          home: Scaffold(
            body: FlightsPage(repository: flights, clock: services.clock),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    DjlFormSheetRoute<Object?> pickerRoute(WidgetTester tester) =>
        ModalRoute.of(tester.element(find.byType(AirportPickerPage)))!
            as DjlFormSheetRoute<Object?>;

    testWidgets('the departure picker lists the arrival, disabled, as "Your '
        'arrival"; the arrival picker the departure as "Your departure"', (
      tester,
    ) async {
      await pumpFlights(tester, TargetPlatform.android);
      await tester.tap(cell('From ·'));
      await tester.pumpAndSettle();
      expect(find.text(AirportPickerPage.departureTitle), findsOneWidget);
      expect(find.text('Your arrival'), findsOneWidget);
      expect(find.text('Your departure'), findsNothing);
      // The arrival cannot be chosen as the departure: its row is not a
      // control, and tapping it keeps the picker open.
      expect(
        find.ancestor(
          of: find.text('Your arrival'),
          matching: find.byType(Pressable),
        ),
        findsNothing,
      );
      await tester.tap(find.text('Your arrival'));
      await tester.pumpAndSettle();
      expect(find.byType(AirportPickerPage), findsOneWidget);
      await tester.tap(sheetDismissControl());
      await tester.pumpAndSettle();

      await tester.tap(cell('To ·'));
      await tester.pumpAndSettle();
      expect(find.text(AirportPickerPage.arrivalTitle), findsOneWidget);
      expect(find.text('Your departure'), findsOneWidget);
      expect(find.text('Your arrival'), findsNothing);
    });

    testWidgets('on Android the airport picker is a full-screen dialog', (
      tester,
    ) async {
      await pumpFlights(tester, TargetPlatform.android);
      await tester.tap(cell('From ·'));
      await tester.pumpAndSettle();
      final route = pickerRoute(tester);
      expect(route.presentsSheet, isFalse);
      expect(route.fullscreenDialog, isTrue);
      // Close (PM decision 89) closes it with nothing chosen.
      await tester.tap(sheetDismissControl());
      await tester.pumpAndSettle();
      expect(find.byType(AirportPickerPage), findsNothing);
      expect(cell('From · YYZ'), findsOneWidget);
    });

    testWidgets('on iOS the airport picker is the large-detent sheet', (
      tester,
    ) async {
      await pumpFlights(tester, TargetPlatform.iOS);
      await tester.tap(cell('To ·'));
      await tester.pumpAndSettle();
      final route = pickerRoute(tester);
      expect(route.presentsSheet, isTrue);
      expect(route.fullscreenDialog, isFalse);
      expect(route.opaque, isFalse);
    });

    testWidgets('the counter picker presents the same way', (tester) async {
      const picker = CounterPickerRoute(
        title: 'Pick-up location',
        counters: <RentalLocation>[],
      );
      final route = AppRouter.onGenerateRoute(
        RouteSettings(name: picker.path, arguments: picker),
      );
      expect(route, isA<DjlFormSheetRoute<String>>());
      // A route under another path is refused, as before.
      expect(
        AppRouter.onGenerateRoute(
          const RouteSettings(name: '/elsewhere', arguments: picker),
        ),
        isNull,
      );

      _tall(tester);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession()),
          platform: TargetPlatform.iOS,
          home: const Scaffold(body: Text('Under the picker')),
        ),
      );
      AppNavigator.push(tester.element(find.text('Under the picker')), picker);
      await tester.pumpAndSettle();
      final shown =
          ModalRoute.of(tester.element(find.byType(CounterPickerPage)))!
              as DjlFormSheetRoute<Object?>;
      expect(shown.presentsSheet, isTrue);
    });
  });

  group('sign-in over checkout (PM decision 81)', () {
    late FakeTransport transport;
    late TravelerSession session;

    Future<FakeCheckoutRepository> pumpCheckout(WidgetTester tester) async {
      _tall(tester);
      transport = FakeTransport();
      session = await testSession(transport: transport);
      final checkout = FakeCheckoutRepository();
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, checkout: checkout),
          home: CheckoutPage(
            session: session,
            repository: checkout,
            offer: hotelOffer,
            showDemoProfiles: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return checkout;
    }

    testWidgets('a session that opens while checkout shows sign-in, with no '
        'sheet up, requests a fresh quote', (tester) async {
      final checkout = await pumpCheckout(tester);
      expect(find.byKey(InvitationBlock.signInKey), findsOneWidget);
      expect(checkout.quoted, isEmpty);
      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
      expect(await session.signIn('traveler_B'), isTrue);
      await tester.pumpAndSettle();
      expect(checkout.quoted, [hotelOffer]);
      expect(find.byKey(InvitationBlock.signInKey), findsNothing);
      expect(find.text('Pay USD 316.00'), findsOneWidget);
    });

    testWidgets('the invitation opens the app\'s one sign-in sheet; closing '
        'it without a session requests nothing', (tester) async {
      final checkout = await pumpCheckout(tester);
      await tester.tap(find.byKey(InvitationBlock.signInKey));
      await tester.pumpAndSettle();
      final sheet = ModalRoute.of(
        tester.element(find.text('Sign in with email')),
      )!;
      expect(sheet, isA<DjlFormSheetRoute<bool>>());
      expect(sheet.settings.name, const SignInRoute().path);
      // The sheet is the form, never an invitation inside a sheet.
      expect(find.byKey(InvitationBlock.signInKey), findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(checkout.quoted, isEmpty);
      expect(find.byKey(InvitationBlock.signInKey), findsOneWidget);
    });
  });

  group('landing on Explore (PM decision 81, mobile.md 6.3 and 6.12)', () {
    late FakeTransport transport;
    late TravelerSession session;

    Future<void> pumpApp(WidgetTester tester, {bool signedIn = true}) async {
      _tall(tester);
      transport = FakeTransport();
      session = await testSession(
        transport: transport,
        signedInAs: signedIn ? 'traveler_A' : null,
      );
      await tester.pumpWidget(TravelApp(services: testServices(session)));
      await tester.pumpAndSettle();
    }

    testWidgets('closing the session-ended sheet leaves the traveler signed '
        'out on Explore', (tester) async {
      await pumpApp(tester);
      await tester.tap(tab('My Trips'));
      await tester.pumpAndSettle();
      expect(find.byType(ExplorePage), findsNothing);
      session.api.onUnauthorized!();
      await tester.pumpAndSettle();
      expect(find.text('Sign in with email'), findsOneWidget);
      expect(find.text(TravelerSession.endedMessage), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(session.alias, isNull);
      expect(find.text('Sign in with email'), findsNothing);
      expect(find.byType(ExplorePage), findsOneWidget);
    });

    testWidgets('signing out on purpose raises no sheet and keeps the '
        'section', (tester) async {
      await pumpApp(tester);
      await tester.tap(tab('My Trips'));
      await tester.pumpAndSettle();
      await session.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Sign in with email'), findsNothing);
      expect(find.byType(ExplorePage), findsNothing);
      expect(find.byKey(InvitationBlock.signInKey), findsOneWidget);
    });

    testWidgets('My Trips\' empty state "Start a search" opens Explore', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(tab('My Trips'));
      await tester.pumpAndSettle();
      expect(find.byType(ExplorePage), findsNothing);
      await tester.tap(find.text('Start a search'));
      await tester.pumpAndSettle();
      expect(find.byType(ExplorePage), findsOneWidget);
    });

    testWidgets('signed out, My Trips shows the invitation and no "Start a '
        'search"', (tester) async {
      await pumpApp(tester, signedIn: false);
      await tester.tap(tab('My Trips'));
      await tester.pumpAndSettle();
      expect(find.byKey(InvitationBlock.signInKey), findsOneWidget);
      expect(find.text('Start a search'), findsNothing);
    });
  });

  group('Explore boards (PM decision 83)', () {
    Future<void> pumpExplore(WidgetTester tester, FakeHomeBrowse browse) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 4000);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final base = testServices(await testSession());
      final services = AppServices(
        session: base.session,
        hotels: base.hotels,
        flights: base.flights,
        cars: base.cars,
        checkout: base.checkout,
        trips: base.trips,
        account: base.account,
        clock: base.clock,
        homeBrowse: browse,
      );
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(body: ExplorePage(services: services)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('weekend trips come before the longer stays', (tester) async {
      await pumpExplore(tester, FakeHomeBrowse());
      final weekend = find.text('Two nights away');
      final longer = find.text('A little longer');
      expect(weekend, findsOneWidget);
      expect(longer, findsOneWidget);
      expect(
        tester.getTopLeft(weekend).dy,
        lessThan(tester.getTopLeft(longer).dy),
      );
      expect(find.text('Search hotels'), findsNothing);
    });

    testWidgets(
      'a failed sample search never hides the guide or invents fares',
      (tester) async {
        await pumpExplore(
          tester,
          FakeHomeBrowse(fares: () async => throw StateError('synthetic')),
        );
        expect(find.text('Banff'), findsWidgets);
        expect(find.text('Two nights away'), findsOneWidget);
        expect(find.textContaining('USD '), findsNothing);
        expect(find.text('Retry fares'), findsWidgets);
      },
    );
  });
}
