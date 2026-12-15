import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/account/presentation/pages/configuration_error_app.dart';
import 'package:djl_travel/features/account/presentation/pages/saved_details_page.dart';
import 'package:djl_travel/features/account/presentation/pages/sign_in_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/ui/actions.dart' show FrostedCircle;
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/section_results.dart';
import '../support/booking_journey.dart' show launchJourneyApp;
import '../support/drivers/hotel_search_driver.dart';
import '../support/drivers/sign_in_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

/// A phone in portrait: the bottom navigation bar.
void _phone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(412, 915);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void _expectSections() {
  for (final label in ['Home', 'Explore', 'My Trips', 'Profile']) {
    expect(tab(label), findsOneWidget);
  }
}

Future<void> _openExplore(WidgetTester tester) async {
  await tester.tap(tab('Explore'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Home switches products and keeps each search', (tester) async {
    final session = await testSession();
    final services = testServices(session);
    await tester.pumpWidget(TravelApp(services: services));
    await tester.pumpAndSettle();
    _phone(tester);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-ticket')), findsOneWidget);
    expect(find.text('Search hotels'), findsOneWidget);
    await hotelSearch.enterDestination(tester, 'Belize');

    await tester.tap(vertical('Flights'));
    await tester.pumpAndSettle();
    expect(find.text('Search flights'), findsOneWidget);

    await tester.tap(vertical('Cars'));
    await tester.pumpAndSettle();
    expect(find.text('Search cars'), findsOneWidget);
    expect(cell('Pick-up · YYZ'), findsOneWidget);

    await tester.tap(vertical('Hotels'));
    await tester.pumpAndSettle();
    expect(find.text('Belize'), findsOneWidget);
  });

  testWidgets('the shell has four destinations and hides the badge', (
    tester,
  ) async {
    _phone(tester);
    final session = await testSession();
    final services = AppServices(
      session: session,
      hotels: FakeHotelsRepository(),
      flights: FakeFlightsRepository(),
      cars: FakeCarsRepository(),
      checkout: FakeCheckoutRepository(),
      trips: FakeTripsRepository(),
      account: FakeAccountRepository(),
    );
    await tester.pumpWidget(TravelApp(services: services));
    await tester.pumpAndSettle();
    _expectSections();
    expect(find.text('Local demo'), findsNothing);
    final icons = tester
        .widgetList<TravelIcon>(
          find.descendant(
            of: find.byType(DjlTabBar),
            matching: find.byType(TravelIcon),
          ),
        )
        .toList();
    expect(icons, hasLength(4));
    for (final section in DjlSection.values) {
      expect(
        icons[section.index].icon,
        equals(
          section == DjlSection.home ? section.selectedIcon : section.icon,
        ),
      );
    }

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await openSignIn(tester);
    expect(find.text('Sign in with email'), findsOneWidget);
    expect(find.text('Sign in as Traveler A'), findsNothing);
  });

  testWidgets('the pinned mock label stays on screen after changing sections', (
    tester,
  ) async {
    final session = await testSession(requiredProfile: TravelProfile.mock);
    final services = AppServices.live(
      session,
      showEnvironmentBadge: true,
      showDemoProfiles: true,
    );
    await tester.pumpWidget(TravelApp(services: services));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('travel-test-environment')),
      findsOneWidget,
    );
    await _openExplore(tester);
    expect(
      find.text('Internal test · Mock bookings · No charges'),
      findsOneWidget,
    );
  });

  test('every product kind has an Explore entry', () {
    expect(searchProducts().map((p) => p.label), ['Hotels', 'Flights', 'Cars']);
  });

  testWidgets('an unknown route opens a safe page', (tester) async {
    final services = testServices(await testSession());
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).pushNamed('/cars/123'),
            child: const Text('Open deep link'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open deep link'));
    await tester.pumpAndSettle();
    expect(find.byType(UnavailablePage), findsOneWidget);
  });

  testWidgets('a route path that does not match its arguments is refused', (
    tester,
  ) async {
    final services = testServices(await testSession());
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).pushNamed(
              '/checkout',
              arguments: const OfferDetailsRoute(hotelOffer),
            ),
            child: const Text('Open mismatched'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open mismatched'));
    await tester.pumpAndSettle();
    expect(find.byType(UnavailablePage), findsOneWidget);
  });

  testWidgets('details for an unknown kind fail closed', (tester) async {
    final services = testServices(await testSession());
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: const OfferDetails(offer: unknownKindOffer),
      ),
    );
    expect(find.text('Trip details'), findsOneWidget);
    expect(find.text('Fare details'), findsNothing);
    expect(find.text('Review final quote'), findsNothing);
    expect(
      find.textContaining('not available in this version'),
      findsOneWidget,
    );
  });

  testWidgets('flight details show segments and open checkout', (tester) async {
    final services = testServices(await testSession(signedInAs: 'traveler_A'));
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: const OfferDetails(offer: flightOffer),
      ),
    );
    expect(find.text('Fare details'), findsOneWidget);
    expect(find.text('Outbound · YYZ to BZE'), findsOneWidget);
    expect(find.text('Nonstop'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Review final quote'), 200);
    // Built inside the cache extent is not on screen: bring it in.
    await tester.ensureVisible(find.text('Review final quote'));
    await tester.pump();
    await tester.tap(find.text('Review final quote'));
    await tester.pumpAndSettle();
    expect(find.text('Checkout'), findsOneWidget);
  });

  testWidgets('the configuration error screen shows only the safe message', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ConfigurationErrorApp(message: 'Install an official build.'),
    );
    expect(find.text('Install an official build.'), findsOneWidget);
  });

  group('section bar', () {
    /// Runs [body] as on [platform], resetting the override before the
    /// test ends.
    Future<void> onPlatform(
      TargetPlatform platform,
      Future<void> Function() body,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await body();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }

    SemanticsNode semanticsOfTab(WidgetTester tester, String label) =>
        tester.getSemantics(tab(label));

    testWidgets('iOS: a full-width bar, each '
        'section a tab with its position and selected state', (tester) async {
      await onPlatform(TargetPlatform.iOS, () async {
        final semantics = tester.ensureSemantics();
        _phone(tester);
        final services = testServices(await testSession());
        await tester.pumpWidget(TravelApp(services: services));
        await tester.pumpAndSettle();

        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byType(DjlTabBar), findsOneWidget);
        _expectSections();
        expect(tester.getSize(find.byType(DjlTabBar)).width, 412);
        for (final section in DjlSection.values) {
          final node = semanticsOfTab(tester, section.label);
          expect(node.role, SemanticsRole.tab);
          expect(
            node,
            containsSemantics(
              label: section.label,
              hint: 'Tab ${section.index + 1} of 4',
              isSelected: section == DjlSection.home,
              isButton: true,
            ),
          );
        }

        await tester.tap(tab('My Trips'));
        await tester.pumpAndSettle();
        expect(
          semanticsOfTab(tester, 'My Trips'),
          containsSemantics(isSelected: true),
        );
        expect(
          semanticsOfTab(tester, 'Home'),
          containsSemantics(isSelected: false),
        );
        // The labels never change with the session.
        expect(find.text('My Trips'), findsWidgets);
        expect(find.text('Profile'), findsOneWidget);
        semantics.dispose();
      });
    });

    testWidgets('before iOS 26 the classic bar keeps the same sections', (
      tester,
    ) async {
      await onPlatform(TargetPlatform.iOS, () async {
        _phone(tester);
        var selected = DjlSection.explore;
        await tester.pumpWidget(
          TestApp(
            services: testServices(await testSession()),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                bottomNavigationBar: DjlTabBar(
                  selected: selected,
                  style: DjlTabBarStyle.classic,
                  onSelected: (section) => setState(() => selected = section),
                ),
              ),
            ),
          ),
        );
        expect(find.byType(ScrollEdgeFade), findsNothing);
        _expectSections();
        await tester.tap(tab('Profile'));
        await tester.pumpAndSettle();
        expect(selected, DjlSection.account);
        expect(tester.takeException(), isNull);
      });
    });

    test('the tab bar style follows the iOS version', () {
      expect(
        djlTabBarStyleFor('Version 18.2 (Build 22C150)'),
        DjlTabBarStyle.classic,
      );
      expect(
        djlTabBarStyleFor('Version 26.1 (Build 23B85)'),
        DjlTabBarStyle.floating,
      );
      expect(djlTabBarStyleFor('unknown'), DjlTabBarStyle.floating);
      // The test host is not an iPhone.
      expect(djlDeviceTabBarStyle(), DjlTabBarStyle.floating);
    });

    testWidgets('Android at 600 dp and wider shows the navigation rail', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final services = testServices(await testSession());
      await tester.pumpWidget(TravelApp(services: services));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(NavigationRail), findsOneWidget);
      _expectSections();
      await tester.tap(tab('Profile'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<NavigationRail>(find.byType(NavigationRail))
            .selectedIndex,
        DjlSection.account.index,
      );
      await openSignIn(tester);
      expect(find.text('Sign in with email'), findsOneWidget);
    });

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('$platform: tab labels grow to 150% and never clip at 200%', (
        tester,
      ) async {
        await onPlatform(platform, () async {
          _phone(tester);
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final services = testServices(await testSession());
          await tester.pumpWidget(TravelApp(services: services));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final label = find.descendant(
            of: find.byType(DjlTabBar),
            matching: find.text('My Trips'),
          );
          // Both platforms cap their tab labels at 150%.
          expect(MediaQuery.textScalerOf(tester.element(label)).scale(10), 15);
        });
      });
    }

    testWidgets('choosing Explore again returns from results to the guide', (
      tester,
    ) async {
      _phone(tester);
      final services = testServices(await testSession());
      await tester.pumpWidget(TravelApp(services: services));
      await tester.pumpAndSettle();
      await openSectionStays(tester);
      expect(find.byType(HotelResultsPage), findsOneWidget);
      await tester.tap(tab('Explore'));
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsNothing);
      expect(find.byType(ExplorePage), findsOneWidget);
    });
  });

  group('stacks', () {
    testWidgets('results open inside Explore under the bar, which hides from '
        'detail onward; Back returns to the guide as it was', (tester) async {
      _phone(tester);
      final services = testServices(await testSession());
      await tester.pumpWidget(TravelApp(services: services));
      await tester.pumpAndSettle();
      await openSectionStays(tester);
      expect(find.byType(HotelResultsPage), findsOneWidget);
      expect(find.byType(DjlTabBar), findsOneWidget);

      // Another section and back: the results are still there.
      await tester.tap(tab('My Trips'));
      await tester.pumpAndSettle();
      await tester.tap(tab('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(tab('Explore'));
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsOneWidget);

      await tester.tap(resultCard(hotelOffer.title));
      await tester.pumpAndSettle();
      expect(find.text('Hotel details'), findsOneWidget);
      expect(find.byType(DjlTabBar), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsOneWidget);
      expect(find.byType(DjlTabBar), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('guide-search')), findsOneWidget);
      expect(find.byType(ExplorePage), findsOneWidget);
    });

    testWidgets('Android Back closes Explore results before anything else', (
      tester,
    ) async {
      _phone(tester);
      final services = testServices(await testSession());
      await tester.pumpWidget(TravelApp(services: services));
      await tester.pumpAndSettle();
      await openSectionStays(tester);
      expect(find.byType(HotelResultsPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsNothing);
      expect(find.byKey(const ValueKey('guide-search')), findsOneWidget);
    });

    testWidgets('the receipt replaces checkout: Back lands on detail, then on '
        'the results, then on the ticket', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 860);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await launchJourneyApp(tester);
      await tester.tap(tab('Profile'));
      await tester.pumpAndSettle();
      await openSignIn(tester);
      await tester.ensureVisible(find.text('Sign in as Traveler A'));
      await tester.tap(find.text('Sign in as Traveler A'));
      await tester.pumpAndSettle();
      await tester.tap(tab('Home'));
      await tester.pumpAndSettle();
      await hotelSearch.enterDestination(tester, 'Belize');
      await hotelSearch.search(tester);
      await tester.tap(resultCard(hotelOffer.title));
      await tester.pumpAndSettle();
      Future<void> tapVisible(Finder finder) async {
        await tester.scrollUntilVisible(
          finder,
          200,
          scrollable: find
              .byWidgetPredicate(
                (widget) =>
                    widget is Scrollable &&
                    widget.axisDirection == AxisDirection.down,
              )
              .hitTestable()
              .first,
        );
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tapVisible(find.text('Review final quote'));
      await tapVisible(find.byKey(const ValueKey('checkout-consent')));
      await tapVisible(find.text('Pay USD 316.00'));
      await tester.pumpAndSettle();
      expect(find.text('Trip receipt'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Hotel details'), findsOneWidget);
      expect(find.text('Checkout'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsOneWidget);
      expect(find.byType(DjlTabBar), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Search hotels'), findsOneWidget);
      expect(find.byType(DjlTabBar), findsOneWidget);
    });

    testWidgets('"Back to results" returns to the pushed results, with the '
        'filters kept', (tester) async {
      _phone(tester);
      final hotels = FakeHotelsRepository();
      final services = testServices(await testSession(), hotels: hotels);
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(
            body: HotelsPage(repository: hotels, clock: services.clock),
          ),
        ),
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      await hotelSearch.search(tester);
      await tester.tap(chip('Lowest total'));
      await tester.pumpAndSettle();
      await tester.tap(resultCard(hotelOffer.title));
      await tester.pumpAndSettle();
      final details = tester.element(find.byType(OfferDetails));
      AppNavigator.openCheckout(details, hotelOffer);
      await tester.pumpAndSettle();
      expect(find.text('Checkout'), findsOneWidget);

      AppNavigator.backToResults(tester.element(find.text('Checkout')));
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsOneWidget);
      expect(tester.widget<FilterChip>(chip('Lowest total')).selected, isTrue);

      // An offer opened from elsewhere returns to the root.
      AppNavigator.backToResults(tester.element(find.byType(HotelResultsPage)));
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      AppNavigator.openCheckout(
        tester.element(find.text('Find a stay')),
        hotelOffer,
      );
      await tester.pumpAndSettle();
      AppNavigator.popToHome(tester.element(find.text('Checkout')));
      await tester.pumpAndSettle();
      expect(find.text('Find a stay'), findsOneWidget);
    });

    testWidgets('"Back to results" from checkout lands on the results where '
        'the traveler left them: same filters, same scroll', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final stays = [
        for (var i = 0; i < 12; i++)
          Offer.fromJson({
            ...hotelOffer.toJson(),
            'id': 'synthetic-stay-$i',
            'title': 'Synthetic Stay $i',
          }),
      ];
      final services = testServices(
        await testSession(),
        hotels: FakeHotelsRepository((_) async => stays),
      );
      await tester.pumpWidget(TravelApp(services: services));
      await tester.pumpAndSettle();
      await openSectionStays(tester);
      await tester.tap(chip('Lowest total'));
      await tester.pumpAndSettle();
      final list = find
          .descendant(
            of: find.byType(HotelResultsPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Synthetic Stay 6'),
        300,
        scrollable: list,
      );
      await tester.pumpAndSettle();
      final offset = tester.state<ScrollableState>(list).position.pixels;
      expect(offset, greaterThan(0));

      await tester.tap(find.text('Synthetic Stay 6'));
      await tester.pumpAndSettle();
      AppNavigator.openCheckout(
        tester.element(find.text('Hotel details')),
        stays[6],
      );
      await tester.pumpAndSettle();
      expect(find.text('Checkout'), findsOneWidget);
      AppNavigator.backToResults(tester.element(find.text('Checkout')));
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsOneWidget);
      expect(find.byType(DjlTabBar), findsOneWidget);
      expect(tester.state<ScrollableState>(list).position.pixels, offset);
      await tester.drag(list, const Offset(0, 4000));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(chip('Lowest total')).selected, isTrue);
    });
  });

  group('screens the router opens', () {
    Future<BuildContext> pumpShell(WidgetTester tester) async {
      _phone(tester);
      final services = testServices(
        await testSession(signedInAs: 'traveler_A'),
      );
      await tester.pumpWidget(TravelApp(services: services));
      await tester.pumpAndSettle();
      return tester.element(find.byType(HomeShell));
    }

    testWidgets('a results path without its search opens the Unavailable '
        'page, titled and with Back as the way out', (tester) async {
      final context = await pumpShell(tester);
      for (final path in resultsPaths) {
        Navigator.of(context).pushNamed(path);
        await tester.pumpAndSettle();
        expect(find.byType(UnavailablePage), findsOneWidget);
        expect(find.text('Unavailable'), findsOneWidget);
        expect(
          find.text('This screen is unavailable. Go back and try again.'),
          findsOneWidget,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(find.byType(UnavailablePage), findsNothing);
    });

    testWidgets('Travel support reads the booking-help topics, each opening '
        'My Trips', (tester) async {
      final context = await pumpShell(tester);
      AppNavigator.push(context, const TravelSupportRoute());
      await tester.pumpAndSettle();
      expect(find.text('Travel support'), findsOneWidget);
      expect(
        find.text('Help with an existing booking starts from the trip itself.'),
        findsOneWidget,
      );
      for (final topic in [
        'Find a receipt',
        'Cancel a booking',
        'Check a pending status',
      ]) {
        expect(find.text(topic), findsOneWidget);
      }
      expect(find.byType(DjlTabBar), findsNothing);
      await tester.tap(find.text('Cancel a booking'));
      await tester.pumpAndSettle();
      expect(find.text('Travel support'), findsNothing);
      expect(
        tester.widget<DjlTabBar>(find.byType(DjlTabBar)).selected,
        DjlSection.trips,
      );
    });

    testWidgets('saved traveler details open as a pushed page', (tester) async {
      final context = await pumpShell(tester);
      AppNavigator.push(context, const SavedDetailsRoute());
      await tester.pumpAndSettle();
      expect(find.text('Saved traveler details'), findsOneWidget);
      expect(find.byType(SavedDetailsPage), findsOneWidget);
      expect(find.byType(DjlTabBar), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(DjlTabBar), findsOneWidget);
    });

    testWidgets('sign-in rises as a full-screen dialog over the screen', (
      tester,
    ) async {
      _phone(tester);
      final services = testServices(await testSession());
      await tester.pumpWidget(TravelApp(services: services));
      await tester.pumpAndSettle();
      final opened = AppNavigator.push(
        tester.element(find.byType(HomeShell)),
        const SignInRoute(),
      );
      await tester.pumpAndSettle();
      final route = ModalRoute.of(tester.element(find.byType(SignInPage)));
      expect((route! as PageRoute).fullscreenDialog, isTrue);
      expect(find.byTooltip('Close'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(await opened, isNull);
      expect(find.byType(SignInPage), findsNothing);
    });
  });

  group('navigation bar', () {
    Future<void> pumpPushed(
      WidgetTester tester,
      Widget bar, {
      TargetPlatform platform = TargetPlatform.android,
    }) async {
      _phone(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: travelAppTheme(platform: platform),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(body: Column(children: [bar])),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('Android: the Material back arrow and a left-aligned title '
        'that names the route', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPushed(tester, const DjlNavBar(title: 'Fare details'));
      expect(find.byType(BackButton), findsOneWidget);
      final title = tester.getRect(find.text('Fare details'));
      expect(title.left, lessThan(120));
      expect(
        tester.getSemantics(find.text('Fare details')),
        containsSemantics(isHeader: true, namesRoute: true),
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Fare details'), findsNothing);
      semantics.dispose();
    });

    testWidgets('iOS: the glass back circle and a centred title', (
      tester,
    ) async {
      await pumpPushed(
        tester,
        const DjlNavBar(title: 'Trip receipt'),
        platform: TargetPlatform.iOS,
      );
      expect(find.byType(BackButton), findsNothing);
      expect(find.byType(FrostedCircle), findsOneWidget);
      final title = tester.getCenter(find.text('Trip receipt'));
      expect(title.dx, moreOrLessEquals(412 / 2, epsilon: 1));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Trip receipt'), findsNothing);
    });

    testWidgets('a long title at 200% text scales down to one line instead '
        'of clipping; a custom Back and actions are honoured', (tester) async {
      var backs = 0;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpPushed(
        tester,
        DjlNavBar(
          title: 'Saved traveler details for this account',
          hairline: true,
          onBack: () => backs++,
          trailing: [
            IconButton(
              tooltip: 'Refresh trips',
              onPressed: () {},
              icon: const TravelIcon(TravelIcons.refresh),
            ),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Refresh trips'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      expect(backs, 1);
    });

    testWidgets('a middle widget replaces the title and takes the width', (
      tester,
    ) async {
      await pumpPushed(
        tester,
        const DjlNavBar(middle: Text('Search stub')),
        platform: TargetPlatform.iOS,
      );
      expect(find.text('Search stub'), findsOneWidget);
      expect(find.byType(FrostedCircle), findsOneWidget);
    });

    // PM decision 20: Back is held only while a purchase or a cancellation
    // is confirmed, and the hold is the route's PopScope. The bar's own Back
    // (the iOS glass circle, the Android arrow), the system Back and the
    // iOS edge swipe all wait for it, and all work again once it is lifted.
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('$platform: Back, the system Back and the edge swipe wait '
          'while the route holds Back', (tester) async {
        final held = ValueNotifier(true);
        addTearDown(held.dispose);
        await pumpPushed(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: held,
            builder: (context, hold, _) => PopScope(
              canPop: !hold,
              child: const DjlNavBar(title: 'Checkout'),
            ),
          ),
          platform: platform,
        );
        await tester.tap(backControl());
        await tester.pumpAndSettle();
        expect(find.text('Checkout'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Checkout'), findsOneWidget);
        if (platform == TargetPlatform.iOS) {
          await tester.dragFrom(const Offset(4, 400), const Offset(300, 0));
          await tester.pumpAndSettle();
          expect(find.text('Checkout'), findsOneWidget);
        }

        held.value = false;
        await tester.pump();
        if (platform == TargetPlatform.iOS) {
          await tester.dragFrom(const Offset(4, 400), const Offset(300, 0));
        } else {
          await tester.tap(backControl());
        }
        await tester.pumpAndSettle();
        expect(find.text('Checkout'), findsNothing);
        expect(find.text('Open'), findsOneWidget);
      });
    }
  });

  group('shell parts', () {
    testWidgets('the brand row shows the local demo capsule only when asked', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: BrandRow())),
      );
      expect(find.text('DJL Travel'), findsOneWidget);
      expect(find.text('Local demo'), findsNothing);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: BrandRow(showLocalDemo: true))),
      );
      expect(find.text('Local demo'), findsOneWidget);
    });

    testWidgets('the scroll-edge fade takes no touches and says nothing, and '
        'is opaque at its edge under Increase Contrast', (tester) async {
      for (final contrast in [false, true]) {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(highContrast: contrast),
            child: const Directionality(
              textDirection: TextDirection.ltr,
              child: ScrollEdgeFade(ground: DjlColor.desk, towardTop: true),
            ),
          ),
        );
        final box = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byType(ScrollEdgeFade),
            matching: find.byType(DecoratedBox),
          ),
        );
        final gradient =
            (box.decoration as BoxDecoration).gradient! as LinearGradient;
        expect(gradient.colors.first.a, 0);
        expect(gradient.colors.last.a, moreOrLessEquals(contrast ? 1 : .94));
        expect(gradient.begin, Alignment.bottomCenter);
        expect(find.byType(IgnorePointer), findsWidgets);
      }
    });

    testWidgets('Remove animations cuts Android page transitions', (
      tester,
    ) async {
      const builder = DjlReducedMotionTransitions(
        PredictiveBackPageTransitionsBuilder(),
      );
      expect(
        builder.transitionDuration,
        const PredictiveBackPageTransitionsBuilder().transitionDuration,
      );
      expect(
        builder.reverseTransitionDuration,
        const PredictiveBackPageTransitionsBuilder().reverseTransitionDuration,
      );
      expect(
        builder.delegatedTransition,
        const PredictiveBackPageTransitionsBuilder().delegatedTransition,
      );
      for (final reduce in [true, false]) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(reduce),
            theme: ThemeData(pageTransitionsTheme: djlPageTransitions),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
              child: child!,
            ),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(body: Text('Pushed')),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1));
        // Under reduced motion the new page is fully in place at once.
        final opacity = find.ancestor(
          of: find.text('Pushed'),
          matching: find.byType(FadeTransition),
        );
        if (reduce) {
          expect(opacity, findsNothing);
        }
        await tester.pumpAndSettle();
        expect(find.text('Pushed'), findsOneWidget);
      }
    });
  });
}
