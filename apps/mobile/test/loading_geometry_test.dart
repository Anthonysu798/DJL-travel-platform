import 'dart:async';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/features/trips/presentation/widgets/next_trip_hero.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'features/trips/trip_fixtures.dart';
import 'goldens/harness.dart' show loadBrandFonts;
import 'support/fake_transport.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'support/finders.dart' show tab;
import 'support/guide_fixture.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'support/fakes.dart';

const homeData = <String, dynamic>{
  'revision': 'test',
  'routes': [],
  'drives': [],
  'defaults': {
    'origin': 'YYZ',
    'destination': 'YVR',
    'pickup': 'YYC',
    'guests': 2,
    'flightDate': '2027-01-18',
    'stayStart': '2027-01-14',
    'stayEnd': '2027-01-16',
    'weekends': [],
  },
  'destinations': [
    {
      'id': 'vancouver',
      'name': 'Vancouver',
      'region': 'BC',
      'country': 'Canada',
      'code': 'YVR',
      'action': 'search_hotels',
      'image': {
        'url': '',
        'small': '',
        'large': '',
        'alt': 'Vancouver',
        'credit': 'fixture',
      },
    },
  ],
  'plans': [
    {
      'destinationId': 'vancouver',
      'start': '2027-01-14',
      'end': '2027-01-16',
      'guests': 2,
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadBrandFonts);
  testWidgets('resting search skeleton never exposes a submit action', (
    t,
  ) async {
    await t.pumpWidget(
      TestApp(
        services: testServices(await testSession()),
        disableAnimations: true,
        home: const Scaffold(body: HomeSearchLoading()),
      ),
    );
    await t.pumpAndSettle();
    final label = find.text('Search hotels');
    // The invisible text reserves its exact height at large font scales.
    expect(
      t
          .widget<Visibility>(
            find.ancestor(of: label, matching: find.byType(Visibility)).first,
          )
          .visible,
      isFalse,
    );
    expect(label.hitTestable(), findsNothing);
    expect(find.bySemanticsLabel('Loading destinations'), findsOneWidget);
    expect(find.bySemanticsLabel('Search hotels'), findsNothing);
  });
  testWidgets(
    'first Home frame does not mount offstage photo collections; opening the tab preserves it',
    (t) async {
      final services = testServices(await testSession());
      await t.pumpWidget(TravelApp(services: services));
      await t.pumpAndSettle();
      final guide = find.byType(ExplorePage, skipOffstage: false);
      expect(guide, findsNothing);
      await t.tap(tab('Explore'));
      await t.pumpAndSettle();
      final first = t.state(guide);
      await t.tap(tab('Home'));
      await t.pumpAndSettle();
      expect(TickerMode.of(t.element(guide)), isFalse);
      await t.tap(tab('Explore'));
      await t.pumpAndSettle();
      expect(t.state(guide), same(first));
      expect(TickerMode.of(t.element(guide)), isTrue);
    },
  );
  testWidgets(
    'public catalog unlocks search while guest favorites are pending',
    (t) async {
      final request = Completer<Map<String, dynamic>>();
      final account = Completer<Map<String, dynamic>>();
      final fake = FakeTransport()
        ..on('GET', '/v1/discovery/home', (_) => request.future)
        ..on('POST', '/v1/guest-sessions', (_) => account.future);
      final session = await testSession(transport: fake);
      final services = AppServices.live(
        session,
        enableDiscovery: true,
        clock: () => DateTime(2027, 1, 7),
      );
      addTearDown(services.discovery!.dispose);
      final scroll = ScrollController();
      final boards = HomeBoardsSource(browse: null);
      addTearDown(scroll.dispose);
      addTearDown(boards.dispose);
      await t.pumpWidget(
        TestApp(
          services: services,
          home: TravelHome(
            services: services,
            boards: boards,
            scroll: scroll,
            onProfile: () {},
            onTrips: () {},
          ),
        ),
      );
      await t.pump();
      await t.pump();
      request.complete(homeData);
      await t.pump();
      await t.pump();
      expect(find.byType(HomeSearchLoading), findsNothing);
      expect(find.text('Search hotels').hitTestable(), findsOneWidget);
      account.complete({
        'token': 'guest-fixture',
        'expiresAt': '2027-01-08T00:00:00Z',
      });
      await t.pumpAndSettle();
    },
  );
  testWidgets(
    'related skeletons share one finite sweep and stop on reduced motion',
    (t) async {
      Widget host(bool reduce) => MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: SkeletonGroup(
            child: Column(
              children: [
                Skeleton(
                  label: 'Loading destinations',
                  child: SkeletonBlock(width: 120),
                ),
                Skeleton(child: SkeletonBlock(width: 160)),
              ],
            ),
          ),
        ),
      );
      await t.pumpWidget(host(false));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(ShaderMask), findsNWidgets(2));
      expect(t.binding.transientCallbackCount, 1);
      expect(find.bySemanticsLabel('Loading destinations'), findsOneWidget);
      await t.pumpWidget(host(true));
      await t.pump();
      expect(find.byType(ShaderMask), findsNothing);
      expect(t.binding.transientCallbackCount, 0);
      await t.pumpWidget(host(false));
      await t.pumpAndSettle();
      expect(find.byType(ShaderMask), findsNothing);
    },
  );
  testWidgets(
    'search sheet distinguishes a failed guide from no matches and recovers',
    (t) async {
      final fake = FakeTransport();
      final services = testServices(await testSession(transport: fake));
      final pending = Completer<Map<String, dynamic>>();
      fake.on('GET', '/v1/discovery/guide', (_) => pending.future);
      await t.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(body: ExplorePage(services: services)),
        ),
      );
      await t.pump();
      await t.tap(find.byKey(const ValueKey('guide-search')));
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel('Loading notifications'), findsNothing);
      expect(find.byKey(const ValueKey('library-loading')), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Paris');
      pending.completeError(StateError('offline'));
      await t.pumpAndSettle();
      expect(find.text('No places found'), findsNothing);
      fake.on('GET', '/v1/discovery/guide', (_) => guideFixture);
      final retry = find.descendant(
        of: find.byKey(const ValueKey('library-retry')),
        matching: find.byType(FilledButton),
      );
      await t.tap(retry.hitTestable());
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('library-paris')), findsOneWidget);
      expect(find.byKey(const ValueKey('library-tokyo')), findsNothing);
    },
  );
  for (final (width, scale) in [
    (320.0, 1.0),
    (390.0, 1.0),
    (360.0, 1.3),
    (375.0, 2.0),
  ]) {
    testWidgets(
      'Home holds its form and planning positions at $width x $scale',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, 1400);
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final pending = Completer<Map<String, dynamic>>();
        final transport = FakeTransport()
          ..on('GET', '/v1/discovery/home', (_) => pending.future);
        final session = await testSession(transport: transport);
        final services = AppServices.live(
          session,
          enableDiscovery: true,
          clock: () => DateTime(2027, 1, 7),
        );
        final scroll = ScrollController();
        final boards = HomeBoardsSource(browse: null);
        addTearDown(boards.dispose);
        addTearDown(scroll.dispose);
        addTearDown(services.discovery!.dispose);
        await t.pumpWidget(
          TestApp(
            services: services,
            home: TravelHome(
              services: services,
              boards: boards,
              scroll: scroll,
              onProfile: () {},
              onTrips: () {},
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 500));
        final ticket = t.getRect(find.byKey(const ValueKey('home-ticket')));
        final first = t.getTopLeft(
          find.byKey(const ValueKey('loading-plan-0')),
        );
        expect(find.text('Fly from Canada'), findsNothing);
        pending.complete(homeData);
        await t.pumpAndSettle();
        expect(find.byType(HomeSearchLoading), findsNothing);
        final after = t.getRect(find.byKey(const ValueKey('home-ticket')));
        expect(after.height, closeTo(ticket.height, 2));
        expect(after.topLeft, ticket.topLeft);
        final plan = t.getTopLeft(
          find.byKey(
            ValueKey<(String?, String, DateTime, DateTime)>((
              null, // catalog fixture, not a recent search
              'Vancouver',
              DateTime(2027, 1, 14),
              DateTime(2027, 1, 16),
            )),
          ),
        );
        expect(plan.dy, closeTo(first.dy, 2));
      },
    );
  }
  testWidgets('Trip hero photo has the same origin and width after load', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    final session = await testSession(signedInAs: 'traveler_A');
    final held = Completer<TripPage>();
    await t.pumpWidget(
      TestApp(
        services: testServices(session),
        home: TripsPage(
          session: session,
          displayed: true,
          repository: FakeTripsRepository(onList: (_) => held.future),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    final bounds = t.getRect(find.byKey(const ValueKey('trip-hero-loading')));
    expect(bounds.height, closeTo(NextTripHero.headerHeight, .001));
    held.complete(TripPage(items: [stayTrip()], nextCursor: null));
    await t.pumpAndSettle();
    final photo = t.getRect(find.byType(NextTripHero));
    expect(photo.top, closeTo(bounds.top, 2));
    expect(photo.left, bounds.left);
    expect(photo.width, bounds.width);
  });
}
