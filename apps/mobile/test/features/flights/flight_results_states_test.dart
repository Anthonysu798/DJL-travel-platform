// The flight results route's states in the redesign (docs/design/mobile.md
// 6.6, 6.8 and 6.15): the title, the fare stub cards and their one spoken
// sentence, the first search's skeletons, a failed new search with Retry
// (offline in the Warning tone, a refusal without Retry, Retry-After
// holding it), empty with "Change search", the end of the list, the chips'
// rows and the first-load entrance.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/ui/cards.dart';
import 'package:djl_travel/ui/money.dart' show DjlTone;
import 'package:djl_travel/ui/notices.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ticket.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/flight_search_driver.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart' as finders;
import 'flight_fixtures.dart';

void main() {
  late FakeFlightsRepository flights;
  late FlightSearchController search;

  /// The results route as the ticket pushes it, answered with [fares].
  Future<void> pumpResults(
    WidgetTester tester, {
    List<Offer>? fares,
    bool disableAnimations = false,
    double width = 420,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 2400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    flights = FakeFlightsRepository((_) async => fares ?? oneWayFares);
    final services = testServices(await testSession(), flights: flights);
    await tester.pumpWidget(
      TestApp(
        services: services,
        disableAnimations: disableAnimations,
        home: Scaffold(
          body: FlightsPage(repository: flights, clock: services.clock),
        ),
      ),
    );
    await flightSearch.search(tester);
    search = tester
        .widget<FlightResultsPage>(find.byType(FlightResultsPage))
        .search;
  }

  testWidgets('the title names the route and the screen', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpResults(tester);
    expect(find.text('Flights from YYZ to BZE'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Flights from YYZ to BZE')),
      containsSemantics(isHeader: true, namesRoute: true),
    );
    expect(find.text('3 fares'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('each fare is one stub card read as every visible field in '
      'order', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpResults(tester);
    final overnight = finders.resultCard('Air Meridian').first;
    final card = tester.widget<FareStubCard>(overnight);
    expect(card.legs.single.stops, '1 stop · MIA');
    expect(card.legs.single.stopCodes, ['MIA']);
    expect(card.legs.single.nextDay, isTrue);
    expect(card.legs.single.duration, '8 h 45 min');
    expect(card.legs.single.departTime, '22:30');
    expect(card.legs.single.arriveDate, 'Mon, Feb 8');
    expect(card.fareLine, 'Air Meridian');
    expect(card.baggage, 'Economy · Cabin bag and one checked bag');
    expect(
      tester.getSemantics(overnight).label,
      '22:30 Sun, Feb 7 YYZ to 06:15 Mon, Feb 8 BZE, Next day, '
      '1 stop · MIA, 8 h 45 min, Air Meridian, '
      'Economy · Cabin bag and one checked bag, trip total USD 438.50',
    );
    // A nonstop leg says so, with no stop dot; no card carries a tier line.
    final direct = tester.widget<FareStubCard>(
      finders.resultCard('Coastal Airways'),
    );
    expect(direct.legs.single.stops, 'Nonstop');
    expect(direct.legs.single.stopCodes, isEmpty);
    expect(find.textContaining('cancellation'), findsNothing);
    semantics.dispose();
  });

  testWidgets('a round trip stacks its return leg under the outbound', (
    tester,
  ) async {
    await pumpResults(tester, fares: [roundTripFare]);
    final card = tester.widget<FareStubCard>(
      finders.resultCard('Air Meridian'),
    );
    expect(card.legs, hasLength(2));
    expect(card.legs.last.departCode, 'BZE');
    expect(card.legs.last.stops, 'Nonstop');
    expect(card.semanticLabel, startsWith('Outbound, 22:30'));
    expect(card.semanticLabel, contains('Return, 10:40 Sun, Feb 14 BZE'));
  });

  testWidgets('a new search from the sheet shows card skeletons read as '
      '"Searching flights"', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpResults(tester);
    final pending = Completer<List<Offer>>();
    flights.handler = (_) => pending.future;
    await flightSearch.openTicket(tester);
    await tester.tap(find.text('Search flights'));
    await tester.pump();
    await flightSearch.closeTicket(tester, settle: false);
    expect(find.bySemanticsLabel('Searching flights'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Searching flights')),
      containsSemantics(isLiveRegion: true),
    );
    expect(find.byType(Skeleton), findsWidgets);
    expect(find.text('3 fares'), findsNothing);
    pending.complete(oneWayFares);
    await tester.pumpAndSettle();
    expect(find.byType(Skeleton), findsNothing);
    expect(find.text('3 fares'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a new search that lost the connection: the Warning notice '
      'with Retry, which searches again', (tester) async {
    await pumpResults(tester);
    flights.handler = (_) async => throw offline;
    await flightSearch.search(tester);
    await flightSearch.closeTicket(tester);
    final notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
    expect(notice.tone, DjlTone.warning);
    expect(notice.message, startsWith('Connection interrupted.'));
    final retry = finders.action('Retry', kind: finders.ActionKind.quiet);
    expect(tester.widget<TextButton>(retry).onPressed, isNotNull);
    flights.handler = (_) async => oneWayFares;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(flights.searches, hasLength(3));
    expect(find.text('3 fares'), findsOneWidget);
    expect(find.byType(InlineNotice), findsNothing);
  });

  testWidgets('denied: a new search the server refused offers no Retry', (
    tester,
  ) async {
    await pumpResults(tester);
    flights.handler = (_) async => throw refused;
    await flightSearch.search(tester);
    await flightSearch.closeTicket(tester);
    final notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
    expect(notice.tone, DjlTone.error);
    expect(notice.onRetry, isNull);
    expect(notice.retryHeld, isFalse);
    expect(finders.action('Retry'), findsNothing);
  });

  testWidgets('a new search answered with Retry-After holds Retry with the '
      'countdown, then offers it', (tester) async {
    await pumpResults(tester);
    flights.handler = (_) async => throw rateLimited('3');
    await flightSearch.openTicket(tester);
    await tester.tap(find.text('Search flights'));
    await tester.pump();
    await tester.pump();
    await flightSearch.closeTicket(tester, settle: false);
    final retry = finders.action('Retry', kind: finders.ActionKind.quiet);
    expect(tester.widget<TextButton>(retry).onPressed, isNull);
    expect(find.text('Try again in 3 seconds.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(tester.widget<TextButton>(retry).onPressed, isNotNull);
    expect(find.textContaining('Try again in'), findsNothing);
  });

  testWidgets('empty: the exact sentence and "Change search", which opens '
      'the ticket', (tester) async {
    await pumpResults(tester, fares: const []);
    expect(
      find.text(
        'No flights match. Remove a filter or choose different dates and airports.',
      ),
      findsOneWidget,
    );
    expect(find.text('0 fares'), findsOneWidget);
    final change = finders.action(
      'Change search',
      kind: finders.ActionKind.secondary,
    );
    expect(change, findsOneWidget);
    await tester.tap(change);
    await tester.pumpAndSettle();
    expect(find.text('Find a flight'), findsOneWidget);
    expect(find.byType(SearchTicket), findsOneWidget);
  });

  testWidgets('the end of the list offers "Change search"', (tester) async {
    await pumpResults(tester);
    final change = finders.action(
      'Change search',
      kind: finders.ActionKind.secondary,
    );
    expect(change, findsOneWidget);
    expect(
      tester.getTopLeft(change).dy,
      greaterThan(
        tester.getBottomLeft(finders.resultCard('Coastal Airways')).dy,
      ),
    );
    await tester.tap(change);
    await tester.pumpAndSettle();
    expect(find.text('Find a flight'), findsOneWidget);
  });

  testWidgets('the search stub reads the search sent and opens the ticket', (
    tester,
  ) async {
    await pumpResults(tester);
    final stub = tester.widget<SearchStub>(find.byType(SearchStub));
    expect(stub.title, 'YYZ → BZE');
    expect(stub.subtitle, 'Sun, Feb 7 · 1 passenger');
    expect(
      stub.semanticLabel,
      'Edit search: YYZ to BZE, Sun, Feb 7, 1 passenger',
    );
    expect(find.byType(DjlNavBar), findsOneWidget);
  });

  testWidgets('turning a chip on never moves the chips or the list below', (
    tester,
  ) async {
    await pumpResults(tester, width: 402);
    final count = find.text('3 fares');
    final countAt = tester.getTopLeft(count);
    final lowest = finders.chip('Lowest total');
    await tester.ensureVisible(lowest);
    await tester.pumpAndSettle();
    final lowestAt = tester.getTopLeft(lowest);
    await tester.tap(finders.chip('Nonstop'));
    await tester.pumpAndSettle();
    await tester.tap(lowest);
    await tester.pumpAndSettle();
    expect(search.lowestFirst, isTrue);
    expect(tester.getTopLeft(lowest), lowestAt);
    expect(tester.getTopLeft(find.text('2 fares')), countAt);
  });

  testWidgets('cards rise in once, staggered, on first load only', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    flights = FakeFlightsRepository((_) async => oneWayFares);
    final services = testServices(await testSession(), flights: flights);
    search = FlightSearchController(repository: flights, clock: services.clock);
    addTearDown(search.dispose);
    await search.search();
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: FlightResultsPage(search: search),
      ),
    );
    Iterable<double> opacities() => tester
        .widgetList<Opacity>(
          find.ancestor(
            of: find.byType(FareStubCard),
            matching: find.byType(Opacity),
          ),
        )
        .map((opacity) => opacity.opacity);
    await tester.pump(const Duration(milliseconds: 60));
    final early = opacities().toList();
    expect(early, hasLength(3));
    expect(early.first, greaterThan(early.last));
    await tester.pumpAndSettle();
    expect(opacities(), everyElement(1.0));

    // A re-search's new fares appear in place.
    flights.handler = (_) async => [
      fare(
        id: 'flight-new',
        carrier: 'North Atlantic Air',
        cabin: 'Economy',
        baseMinor: 39000,
        taxMinor: 5800,
      ),
    ];
    search.toggleRefundable(true);
    await tester.pump();
    await tester.pump();
    expect(find.text('North Atlantic Air'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('North Atlantic Air'),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
    await tester.pumpAndSettle();
  });

  testWidgets('under reduced motion the cards appear without moving', (
    tester,
  ) async {
    await pumpResults(tester, disableAnimations: true);
    expect(find.byType(FareStubCard), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
}
