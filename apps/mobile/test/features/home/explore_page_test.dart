// Product search moved to Home. Explore keeps discovery and fare previews.
// The loaded stay catalog still powers the Home destination picker. Check
// both user paths and the shared catalog components independently.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart'
    show RecentSearchRow, placesFailedLine;
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_stay_form.dart';
import 'package:djl_travel/features/home/data/home_browse.dart'
    show HomeSamples;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/hotel_search_driver.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/fixtures.dart';
import 'fake_home_browse.dart';

/// Services with Explore's optional sources: the boards and recent
/// searches.
Future<AppServices> _services({
  HomeBrowse? browse,
  RecentSearches? recents,
  FakeHotelsRepository? hotels,
  FakeFlightsRepository? flights,
  DateTime? today,
}) async {
  final base = testServices(
    await testSession(),
    hotels: hotels,
    flights: flights,
    today: today,
  );
  return AppServices(
    session: base.session,
    hotels: base.hotels,
    flights: base.flights,
    cars: base.cars,
    checkout: base.checkout,
    trips: base.trips,
    account: base.account,
    clock: base.clock,
    homeBrowse: browse,
    recentSearches: recents,
  );
}

Future<void> _pump(WidgetTester tester, AppServices services) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(430, 4000);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    TestApp(
      services: services,
      home: HomeShell(services: services),
    ),
  );
  await tester.pumpAndSettle();
}

RecentSearch _recent(
  String place, {
  String vertical = 'hotel',
  int day = 10,
  int? end = 12,
  int? party = 3,
}) => RecentSearch(
  vertical: vertical,
  place: place,
  start: DateTime(2027, 2, day),
  end: end == null ? null : DateTime(2027, 2, end),
  party: party,
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  ExploreSearches searches(WidgetTester t) => t
      .widget<HomeStayForm>(find.byType(HomeStayForm, skipOffstage: false))
      .searches;
  testWidgets(
    'the Home default is a stay and Explore is a distinct discovery surface',
    (t) async {
      await _pump(t, await _services());
      expect(find.text('Search hotels'), findsOneWidget);
      expect(
        t.getSemantics(vertical('Hotels')),
        containsSemantics(isSelected: true, isButton: true),
      );
      expect(
        find.bySemanticsLabel(RegExp('waterfront', caseSensitive: false)),
        findsNothing,
      );
      expect(find.byType(ExplorePage), findsNothing);
      await t.tap(tab('Explore'));
      await t.pumpAndSettle();
      expect(find.byType(ExplorePage), findsOneWidget);
      expect(find.byType(CompactSearch), findsNothing);
      expect(
        find.byKey(const ValueKey('guide-search')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('guide-saved')).hitTestable(),
        findsOneWidget,
      );
      expect(find.byType(BoardsUnavailable), findsNothing);
    },
  );

  group('stay catalog', () {
    testWidgets(
      'one outstanding place lookup, one loading status, then suggestions',
      (t) async {
        final answer = Completer<List<Offer>>();
        final browse = FakeHomeBrowse(stays: () => answer.future);
        await _pump(t, await _services(browse: browse));
        final source = searches(t).boards;
        expect(source.phase, BoardsPhase.loading);
        expect(browse.stayCalls, 1);
        expect(searches(t).hotels.places, isEmpty);
        answer.complete(sampleCatalog());
        await t.pumpAndSettle();
        expect(source.phase, BoardsPhase.loaded);
        expect(searches(t).hotels.places, hasLength(3));
        expect(browse.stayCalls, 1);
        await t.pumpWidget(
          const MaterialApp(home: Scaffold(body: BoardsLoading())),
        );
        expect(find.bySemanticsLabel('Loading places'), findsOneWidget);
      },
    );

    testWidgets(
      'catalog groups photographed stays and quotes the price for the right dates and party',
      (t) async {
        final browse = FakeHomeBrowse();
        final services = await _services(browse: browse);
        await _pump(t, services);
        final board = searches(t).boards.boards!;
        expect(browse.stayCalls, 1);
        expect(board.stays, hasLength(4));
        expect(board.places.first.stays, 2);
        expect(board.places.first.fromPerNightMinor, 21350);
        expect(board.stays.first.totalMinor, 48600);
        String? picked;
        await t.pumpWidget(
          TestApp(
            services: services,
            home: Scaffold(
              body: Column(
                children: [
                  BoardHead(
                    title: 'Sample stays',
                    basis: HomeSamples.staysLine,
                  ),
                  StaysRail(stays: board.stays, onStay: (s) => picked = s.id),
                  BoardHead(title: 'Sample places', basis: board.placesLine),
                  PlacesBoard(
                    places: board.places,
                    onPlace: (p) => picked = p.place.city,
                  ),
                ],
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Toronto'), findsOneWidget);
        expect(find.text('USD 213.50'), findsOneWidget);
        expect(find.text('a night · 2 stays'), findsOneWidget);
        expect(find.text('The Harbourfront'), findsOneWidget);
        expect(find.text('USD 486.00'), findsOneWidget);
        expect(keptText('total, incl. USD 30.00 at property'), findsOneWidget);
        expect(find.text(hotelOffer.title), findsNothing);
        await t.tap(find.text('Banff'));
        expect(picked, 'Banff');
        await t.ensureVisible(find.text('Yorkville Court'));
        await t.pumpAndSettle();
        await t.tap(find.text('Yorkville Court'));
        expect(picked, 'stay-yorkville');
      },
    );

    testWidgets(
      'a place opens search with the chosen party and a second plan cannot edit it in flight',
      (t) async {
        final answer = Completer<List<Offer>>();
        final hotels = FakeHotelsRepository((_) => answer.future);
        final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
        final services = await _services(
          hotels: hotels,
          recents: recents,
          browse: FakeHomeBrowse(),
        );
        await recents.add(_recent('Halifax'));
        await _pump(t, services);
        await hotelSearch.openDestination(t);
        await t.tap(find.text('Alberta, Canada · 1 stay'));
        await t.pumpAndSettle();
        await t.tap(find.text('Search hotels'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 800));
        expect(find.byType(HotelResultsPage), findsOneWidget);
        expect(find.text('Stays in Banff'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(HotelResultsPage),
            matching: find.byType(Skeleton),
          ),
          findsWidgets,
        );
        final refundable = chip('Refundable only');
        await t.tap(refundable);
        await t.pump();
        expect(t.widget<FilterChip>(refundable).selected, isFalse);
        expect(hotels.searches.single.toQuery(), {
          'destination': 'Banff',
          'startDate': '2027-02-07',
          'endDate': '2027-02-09',
          'guests': '2',
        });
        await t.pageBack();
        await t.pump();
        await t.pump(const Duration(milliseconds: 800));
        await t.tap(find.text('Halifax'));
        await t.pump(const Duration(milliseconds: 400));
        expect(hotels.searches, hasLength(1));
        expect(searches(t).hotels.destination.text, 'Banff');
        expect(searches(t).hotels.guests, 2);
        answer.complete([]);
        await t.pumpAndSettle();
        await t.tap(find.text('Halifax'));
        await t.pumpAndSettle();
        expect(searches(t).hotels.destination.text, 'Halifax');
        expect(searches(t).hotels.guests, 3);
      },
    );

    testWidgets(
      'a place detail opens real stay results and Back restores that place',
      (t) async {
        final hotels = FakeHotelsRepository((_) async => sampleCatalog());
        await _pump(t, await _services(hotels: hotels));
        await t.tap(tab('Explore'));
        await t.pumpAndSettle();
        await t.tap(find.text('Banff').first);
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('place-stay')));
        await t.pumpAndSettle();
        expect(hotels.searches.single.destination, 'Banff');
        await t.tap(resultCard('Yorkville Court'));
        await t.pumpAndSettle();
        expect(find.text('Hotel details'), findsOneWidget);
        await t.pageBack();
        await t.pumpAndSettle();
        expect(find.byType(HotelResultsPage), findsOneWidget);
        await t.pageBack();
        await t.pumpAndSettle();
        expect(find.text('Plan this trip'), findsOneWidget);
      },
    );

    testWidgets(
      'a failing catalog explains missing suggestions and leaves manual search available',
      (t) async {
        final browse = FakeHomeBrowse(
          stays: () async => throw StateError('test outage'),
        );
        await _pump(t, await _services(browse: browse));
        expect(searches(t).boards.phase, BoardsPhase.failed);
        await hotelSearch.openDestination(t);
        expect(find.text(placesFailedLine), findsOneWidget);
        await hotelSearch.enterDestination(t, 'Ottawa');
        await hotelSearch.search(t);
        expect(find.byType(HotelResultsPage), findsOneWidget);
      },
    );

    testWidgets(
      'unphotographed catalog entries do not generate empty suggestions',
      (t) async {
        await _pump(
          t,
          await _services(
            browse: FakeHomeBrowse(stays: () async => const [hotelOffer]),
          ),
        );
        expect(searches(t).boards.phase, BoardsPhase.hidden);
        await hotelSearch.openDestination(t);
        expect(find.text('Places we cover'), findsNothing);
        expect(find.text(placesFailedLine), findsNothing);
      },
    );

    testWidgets('past sample dates do not send a request', (t) async {
      final browse = FakeHomeBrowse();
      await _pump(
        t,
        await _services(browse: browse, today: DateTime(2027, 2, 7, 9)),
      );
      expect(browse.stayCalls, 0);
      expect(searches(t).boards.phase, BoardsPhase.hidden);
      expect(searches(t).hotels.places, isEmpty);
    });

    testWidgets(
      'suggestions stay with the hotel form when switching products',
      (t) async {
        final browse = FakeHomeBrowse();
        await _pump(t, await _services(browse: browse));
        await t.tap(vertical('Flights'));
        await t.pumpAndSettle();
        expect(find.text('Search hotels'), findsNothing);
        expect(find.text('Places we cover'), findsNothing);
        await t.tap(vertical('Hotels'));
        await t.pumpAndSettle();
        await hotelSearch.openDestination(t);
        expect(find.text('Places we cover'), findsOneWidget);
        expect(browse.stayCalls, 1);
      },
    );
    testWidgets('the destination picker offers the places of the sample '
        'search, filtered as the traveler types', (tester) async {
      await _pump(tester, await _services(browse: FakeHomeBrowse()));
      await hotelSearch.openDestination(tester);
      expect(find.text('Places we cover'), findsOneWidget);
      expect(find.text('Ontario, Canada · 2 stays'), findsOneWidget);
      expect(find.text('United Kingdom · 1 stay'), findsOneWidget);
      await tester.enterText(hotelSearch.destination, 'alb');
      await tester.pump();
      expect(find.text('Ontario, Canada · 2 stays'), findsNothing);
      await tester.tap(find.text('Alberta, Canada · 1 stay'));
      await tester.pumpAndSettle();
      expect(find.text('Places we cover'), findsNothing);
      expect(
        tester.widget<CompactField>(hotelSearch.destinationCell).value,
        'Banff',
      );
    });
  });

  testWidgets('opened over a destination already on the ticket, the '
      'picker still offers every place until the traveler types', (
    tester,
  ) async {
    await _pump(tester, await _services(browse: FakeHomeBrowse()));
    await hotelSearch.enterDestination(tester, 'Toronto');
    await hotelSearch.openDestination(tester);
    expect(find.text('Ontario, Canada · 2 stays'), findsOneWidget);
    expect(find.text('Alberta, Canada · 1 stay'), findsOneWidget);
    await tester.enterText(hotelSearch.destination, 'Toron');
    await tester.pump();
    expect(find.text('Ontario, Canada · 2 stays'), findsOneWidget);
    expect(find.text('Alberta, Canada · 1 stay'), findsNothing);
  });

  group('continue your search', () {
    testWidgets('lists this device\'s searches; one restores the whole '
        'search into its ticket, and each can be removed', (tester) async {
      final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
      final services = await _services(recents: recents);
      await recents.add(_recent('Halifax'));
      await recents.add(
        _recent('YYZ-JFK', vertical: 'flight', day: 14, end: null, party: 2),
      );
      await _pump(tester, services);
      expect(find.text('Continue planning'), findsOneWidget);
      await tester.tap(find.text('Halifax'));
      await tester.pumpAndSettle();
      expect(searches(tester).hotels.destination.text, 'Halifax');
      expect(searches(tester).hotels.checkIn, DateTime(2027, 2, 10));
      expect(searches(tester).hotels.guests, 3);
      await tester.tap(routeText('YYZ → JFK'));
      await tester.pumpAndSettle();
      expect(find.text('Search flights'), findsOneWidget);
      final flights = tester.widget<FlightSearchForm>(
        find.byType(FlightSearchForm),
      );
      expect(flights.search.destination, 'JFK');
      expect(flights.search.roundTrip, isFalse);
      expect(flights.search.depart, DateTime(2027, 2, 14));
      expect(flights.search.passengers, 2);

      await tester.tap(vertical('Hotels'));
      await tester.pumpAndSettle();
      await hotelSearch.openDestination(tester);
      await tester.tap(find.byTooltip('Remove Halifax from recent searches'));
      await tester.pumpAndSettle();
      // The removed row (the hotel ticket, back in view, still holds the
      // restored Halifax).
      expect(find.widgetWithText(RecentSearchRow, 'Halifax'), findsNothing);
      expect([for (final e in recents.entries) e.place], ['YYZ-JFK']);
    });

    testWidgets('a search sent from a ticket is kept, a filter re-search is '
        'not, and the picker lists the hotel ones', (tester) async {
      final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
      final flights = FakeFlightsRepository();
      await _pump(tester, await _services(recents: recents, flights: flights));
      await hotelSearch.enterDestination(tester, 'Belize');
      await hotelSearch.search(tester);
      expect(recents.entries.single.place, 'Belize');
      expect(recents.entries.single.party, 2);
      await tester.tap(chip('Refundable only'));
      await tester.pumpAndSettle();
      expect(recents.entries, hasLength(1));
      await hotelSearch.backToTicket(tester);

      await tester.tap(vertical('Flights'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Search flights'));
      await tester.tap(find.text('Search flights'));
      await tester.pumpAndSettle();
      expect(flights.searches, hasLength(1));
      expect(recents.entries.first.vertical, 'flight');
      expect(recents.entries.first.place, 'YYZ-BZE');

      Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
      await tester.pumpAndSettle();
      await tester.tap(vertical('Hotels'));
      await tester.pumpAndSettle();
      await hotelSearch.openDestination(tester);
      expect(
        find.bySemanticsLabel(RegExp('^Belize, .*recent search')),
        findsWidgets,
      );
      // Restoring from the picker fills the whole hotel search.
      await tester.tap(
        find.bySemanticsLabel(RegExp('^Belize, .*recent search')).last,
      );
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        tester.widget<CompactField>(hotelSearch.destinationCell).value,
        'Belize',
      );
    });

    testWidgets('a filter re-search is not kept, even after the ticket was '
        'edited in the sheet without searching', (tester) async {
      final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
      final hotels = FakeHotelsRepository();
      await _pump(tester, await _services(recents: recents, hotels: hotels));
      await hotelSearch.enterDestination(tester, 'Belize');
      await hotelSearch.search(tester);
      await hotelSearch.enterDestination(tester, 'Lisbon');
      await hotelSearch.closeTicket(tester);
      await tester.tap(chip('Refundable only'));
      await tester.pumpAndSettle();
      expect(hotels.searches, hasLength(2));
      expect([for (final entry in recents.entries) entry.place], ['Belize']);
    });

    testWidgets('a car search is kept with its pick-up and dates and '
        'restores into the Cars ticket', (tester) async {
      final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
      final services = await _services(recents: recents);
      await recents.add(_recent('YUL', vertical: 'car', party: null));
      await _pump(tester, services);
      await tester.tap(find.text('YUL'));
      await tester.pumpAndSettle();
      expect(find.text('Search cars'), findsOneWidget);
      expect(searches(tester).cars.pickupDate, DateTime(2027, 2, 10));
      expect(searches(tester).cars.dropoffDate, DateTime(2027, 2, 12));
      expect(cell('Pick-up · YUL'), findsOneWidget);
    });
  });

  test('the products stay Hotels, Flights and Cars', () {
    expect(searchProducts().map((product) => product.label), [
      'Hotels',
      'Flights',
      'Cars',
    ]);
  });

  test('HotelsPage still hosts the hotel ticket alone', () {
    expect(HotelsPage(repository: FakeHotelsRepository()).controller, isNull);
  });
}
