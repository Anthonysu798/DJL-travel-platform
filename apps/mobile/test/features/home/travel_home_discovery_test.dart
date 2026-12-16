// Home with the server catalog (discovery on): a catalog that fails to
// load and its Retry, destinations that open a stay, a flight or a car
// search (or say they could not update), the inbox sending the traveler
// back to Trips or saved places, and a refresh when the app resumes.
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:djl_travel/features/home/presentation/widgets/destination_strip.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../loading_geometry_test.dart' show homeData;
import '../../support/fake_transport.dart';
import '../../support/fakes.dart';

Map<String, dynamic> _destination(
  String id,
  String name,
  String code,
  String action,
) => {
  'id': id,
  'name': name,
  'region': 'Region',
  'country': 'Canada',
  'code': code,
  'action': action,
  'image': {
    'url': '',
    'small': '',
    'large': '',
    'alt': name,
    'credit': 'fixture',
  },
};

Map<String, dynamic> _catalog({bool weekends = false}) => {
  ...homeData,
  'routes': [
    {
      'origin': 'YVR',
      'destination': 'YUL',
      'city': 'Montreal',
      'image': _destination('m', 'Montreal', 'YUL', '')['image'],
    },
  ],
  'defaults': {
    ...homeData['defaults'] as Map<String, dynamic>,
    'weekends': [
      if (weekends) {'start': '2027-01-15', 'end': '2027-01-17'},
    ],
  },
  'destinations': [
    ...homeData['destinations'] as List,
    _destination('toronto', 'Toronto', 'YYZ', 'search_flights'),
    _destination('montreal', 'Montreal', 'YUL', 'search_flights'),
    _destination('calgary', 'Calgary', 'YYC', 'search_cars'),
  ],
};

void main() {
  late FakeTransport t;
  late AppServices services;
  late bool failCatalog;
  late bool weekends;
  late List<Map<String, dynamic>> notes;
  late int trips;
  late TravelHomeState home;

  Future<void> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    trips = 0;
    t = FakeTransport()
      ..on('GET', '/v1/discovery/home', (_) {
        if (failCatalog) throw const TravelFailure('offline');
        return _catalog(weekends: weekends);
      })
      ..on('GET', '/v1/discovery/guide', (_) => {'places': []})
      ..on(
        'POST',
        '/v1/guest-sessions',
        (_) => {
          'token': 'synthetic-guest',
          'expiresAt': '2099-01-01T00:00:00Z',
        },
      )
      ..on(
        'GET',
        '/v1/notifications',
        (_) => {
          'items': notes,
          'nextCursor': null,
          'unreadCount': notes.length,
        },
      )
      ..on('PUT', '/v1/notifications/n1/read', (_) => {'unreadCount': 0});
    final session = await testSession(transport: t);
    services = AppServices.live(
      session,
      enableDiscovery: true,
      clock: () => DateTime(2027, 1, 7, 10),
    );
    addTearDown(services.discovery!.dispose);
    final scroll = ScrollController();
    final boards = HomeBoardsSource(browse: null);
    addTearDown(scroll.dispose);
    addTearDown(boards.dispose);
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Scaffold(
          body: TravelHome(
            services: services,
            boards: boards,
            scroll: scroll,
            onProfile: () {},
            onTrips: () => trips++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    home = tester.state<TravelHomeState>(find.byType(TravelHome));
  }

  int catalogLoads() => t.requests
      .where((r) => r.method == 'GET' && r.uri.path == '/v1/discovery/home')
      .length;

  Future<void> openCard(WidgetTester tester, String name) async {
    final strip = find.descendant(
      of: find.byType(DestinationStrip),
      matching: find.byType(Scrollable),
    );
    await tester.ensureVisible(strip.first);
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.byKey(ValueKey(name)),
      strip.first,
      const Offset(-120, 0),
    );
    await tester.pumpAndSettle();
    final card = find.bySemanticsLabel(name).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pump();
  }

  setUp(() {
    failCatalog = false;
    weekends = false;
    notes = [];
  });

  testWidgets('a catalog that does not load says so, and Retry loads it', (
    tester,
  ) async {
    failCatalog = true;
    await pump(tester);
    expect(find.text('Couldn’t load destinations.'), findsOneWidget);

    failCatalog = false;
    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Couldn’t load destinations.'),
          matching: find.byType(ListTile),
        ),
        matching: find.text('Retry'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t load destinations.'), findsNothing);
    expect(find.bySemanticsLabel('Vancouver'), findsWidgets);
  });

  testWidgets('a flight to the origin, or a car without a weekend, cannot '
      'update the search', (tester) async {
    await pump(tester);
    await openCard(tester, 'Toronto');
    expect(find.text('Couldn’t update. Please retry.'), findsOneWidget);
    ScaffoldMessenger.of(
      tester.element(find.byType(TravelHome)),
    ).removeCurrentSnackBar();
    await tester.pumpAndSettle();

    await openCard(tester, 'Calgary');
    expect(find.text('Couldn’t update. Please retry.'), findsOneWidget);
  });

  testWidgets('a car destination with a weekend opens the car search', (
    tester,
  ) async {
    weekends = true;
    await pump(tester);
    await openCard(tester, 'Calgary');
    await tester.pumpAndSettle();
    expect(home.selected, 2);
    expect(home.rentalPlan?.code, 'YYC');
  });

  testWidgets('a flight destination opens the flight search from its route', (
    tester,
  ) async {
    await pump(tester);
    await openCard(tester, 'Montreal');
    await tester.pump(const Duration(milliseconds: 300));
    expect(home.selected, 1);
    expect(home.searches.flights.destination, 'YUL');
    expect(home.searches.flights.origin, 'YVR');
    await tester.pumpAndSettle();
  });

  testWidgets('a stay destination opens the hotel search', (tester) async {
    await pump(tester);
    home.selected = 1;
    await openCard(tester, 'Vancouver');
    await tester.pumpAndSettle();
    expect(home.selected, 0);
  });

  testWidgets('the inbox sends the traveler to Trips, or back to saved '
      'places', (tester) async {
    notes = [
      {
        'id': 'n1',
        'kind': 'booking',
        'title': 'Booking confirmed',
        'detail': 'Coal Harbour House',
        'target': 'trips',
        'resourceId': null,
        'createdAt': '2027-01-07T09:00:00Z',
        'read': false,
      },
    ];
    await pump(tester);
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coal Harbour House'));
    await tester.pumpAndSettle();
    expect(trips, 1);

    notes = [
      {...notes.single, 'target': 'saved', 'read': true},
    ];
    var shown = 0;
    final open = home.openUpdates(showHome: () => shown++);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coal Harbour House'));
    await tester.pumpAndSettle();
    await open;
    expect(shown, 1);
    expect(home.savedOnly, isTrue);
  });

  testWidgets('resuming the app reloads the catalog', (tester) async {
    await pump(tester);
    final before = catalogLoads();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(catalogLoads(), greaterThan(before));
  });
}
