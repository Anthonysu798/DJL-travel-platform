// The flight ticket's own behaviour in the redesign (docs/design/mobile.md
// 6.8): the trip type, the swap button, "Add return", the dates sheet (titled
// "Dates", PM decision 87) and its rules, the passengers and cabin sheet,
// the next empty cell and the locked ticket.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/ui/fields.dart';
import 'package:djl_travel/ui/ticket.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show DebugSemanticsDumpOrder, SemanticsData, SemanticsNode;
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/flight_search_driver.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart' as finders;
import 'flight_fixtures.dart';

void main() {
  late FakeFlightsRepository flights;
  late FlightSearchController search;

  Future<AppServices> pumpTicket(
    WidgetTester tester, {
    double width = 420,
    double height = 1400,
    double textScale = 1,
    void Function(FlightSearchController search)? setUp,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    flights = FakeFlightsRepository();
    final services = testServices(await testSession(), flights: flights);
    search = FlightSearchController(repository: flights, clock: services.clock);
    addTearDown(search.dispose);
    setUp?.call(search);
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: Scaffold(
              body: FlightsPage(
                repository: flights,
                clock: services.clock,
                controller: search,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return services;
  }

  Finder swap() => find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.label == 'Swap departure and arrival airports',
  );

  group('trip type', () {
    testWidgets('a sliding switch where both labels fit, announced with its '
        'selected state', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester, width: 900);
      expect(find.byType(VerticalSwitch), findsOneWidget);
      expect(
        tester.getSemantics(find.text('One way')),
        containsSemantics(isSelected: true, isButton: true),
      );
      await tester.tap(find.text('Round trip'));
      await tester.pumpAndSettle();
      expect(search.roundTrip, isTrue);
      expect(finders.cell('Return · Sun, Feb 14, 2027'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a single-choice list once a label no longer fits its half, '
        'never a control that hides a label', (tester) async {
      await pumpTicket(tester, width: 375, textScale: 2);
      expect(find.byType(VerticalSwitch), findsNothing);
      final group = find.byWidgetPredicate(
        (widget) => widget is ChoiceGroup<bool> && widget.label == 'Trip type',
      );
      expect(group, findsOneWidget);
      await tester.tap(find.text('Round trip'));
      await tester.pumpAndSettle();
      expect(search.roundTrip, isTrue);
      expect(tester.widget<ChoiceGroup<bool>>(group).value, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('swap', () {
    testWidgets('swaps the airports and turns its glyph half a turn', (
      tester,
    ) async {
      await pumpTicket(tester);
      expect(finders.cell('From · YYZ'), findsOneWidget);
      double turns() => tester
          .widget<AnimatedRotation>(
            find.descendant(
              of: swap(),
              matching: find.byType(AnimatedRotation),
            ),
          )
          .turns;
      expect(turns(), 0);
      await tester.tap(swap());
      await tester.pumpAndSettle();
      expect(search.origin, 'BZE');
      expect(search.destination, 'YYZ');
      expect(finders.cell('From · BZE'), findsOneWidget);
      expect(finders.cell('To · YYZ'), findsOneWidget);
      expect(turns(), .5);
    });

    testWidgets('a swap clears a refused arrival once the ends differ', (
      tester,
    ) async {
      await pumpTicket(
        tester,
        setUp: (search) => search.chooseAirport(outbound: false, code: 'YYZ'),
      );
      await tester.tap(find.text('Search flights'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a different arrival airport.'), findsOneWidget);
      search.chooseAirport(outbound: true, code: 'BZE');
      await tester.pumpAndSettle();
      expect(find.text('Choose a different arrival airport.'), findsNothing);
      await tester.tap(swap());
      await tester.pumpAndSettle();
      expect(search.origin, 'YYZ');
      expect(find.text('Choose a different arrival airport.'), findsNothing);
    });

    testWidgets('is static under reduced motion', (tester) async {
      await pumpTicket(tester);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession(), flights: flights),
          disableAnimations: true,
          home: Scaffold(
            body: FlightsPage(
              repository: flights,
              clock: search.clock,
              controller: search,
            ),
          ),
        ),
      );
      final rotation = tester.widget<AnimatedRotation>(
        find.descendant(of: swap(), matching: find.byType(AnimatedRotation)),
      );
      expect(rotation.duration, Duration.zero);
    });

    testWidgets('denied: locked while a search runs', (tester) async {
      await pumpTicket(tester);
      final pending = Completer<List<Offer>>();
      flights.handler = (_) => pending.future;
      await tester.tap(find.text('Search flights'));
      await tester.pump();
      expect(find.text('Searching flights'), findsOneWidget);
      final semantics = tester.ensureSemantics();
      await tester.pump();
      expect(
        tester.getSemantics(swap()),
        isNot(containsSemantics(hasTapAction: true)),
      );
      semantics.dispose();
      await tester.tap(swap(), warnIfMissed: false);
      await tester.pump();
      expect(search.origin, 'YYZ');
      expect(
        tester.widget<TicketCell>(finders.cell('From · YYZ')).onTap,
        isNull,
      );
      pending.complete(const []);
      await tester.pumpAndSettle();
    });
  });

  group('cells', () {
    testWidgets('each reads as label · value, the dates in full', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester);
      SemanticsData data(String cell) =>
          tester.getSemantics(finders.cell(cell)).getSemanticsData();
      // The airports are read with their names, as the ticket always read
      // them; the code alone does not say where it is.
      expect(data('From · YYZ').label, 'From · YYZ, Toronto Pearson');
      expect(data('To · BZE').label, 'To · BZE, Belize City');
      expect(data('Depart').label, 'Depart · Sun, Feb 7, 2027');
      expect(data('Return').label, 'Return · Add return');
      expect(data('Passengers').label, 'Passengers · 1 passenger · Any cabin');
      semantics.dispose();
    });

    for (final scale in const [1.0, 2.0]) {
      testWidgets('read in the order From, Swap, To at ${scale * 100}% text', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pumpTicket(tester, textScale: scale, height: 2400);
        final order = <String>[];
        void visit(SemanticsNode node) {
          for (final child in node.debugListChildrenInOrder(
            DebugSemanticsDumpOrder.traversalOrder,
          )) {
            order.add(child.label);
            visit(child);
          }
        }

        var root = tester.getSemantics(find.byType(FlightsPage));
        while (root.parent != null) {
          root = root.parent!;
        }
        visit(root);
        int at(String label) => order.indexWhere((l) => l.startsWith(label));
        expect(at('From · YYZ'), isNonNegative);
        expect(
          at('Swap departure and arrival airports'),
          greaterThan(at('From · YYZ')),
        );
        expect(
          at('To · BZE'),
          greaterThan(at('Swap departure and arrival airports')),
        );
        expect(at('Depart ·'), greaterThan(at('To · BZE')));
        semantics.dispose();
      });
    }

    testWidgets('an empty arrival shows "Where to?" with the next dot, and '
        'choosing the departure then asks for it', (tester) async {
      await pumpTicket(tester, setUp: (search) => search.destination = '');
      final to = tester.widget<TicketCell>(finders.cell('To · Where to?'));
      expect(to.next, isTrue);
      expect(to.value, isNull);
      // A filled cell carries no dot.
      expect(
        tester.widget<TicketCell>(finders.cell('From · YYZ')).next,
        isFalse,
      );

      await tester.tap(finders.cell('From · YYZ'));
      await tester.pumpAndSettle();
      expect(find.text('Departure airport'), findsOneWidget);
      await tester.tap(find.text('Montréal'));
      await tester.pumpAndSettle();
      // The arrival picker opens next.
      expect(find.text('Arrival airport'), findsOneWidget);
      expect(find.text('Where to?'), findsWidgets);
      await tester.tap(find.text('Belize City'));
      await tester.pumpAndSettle();
      expect(search.origin, 'YUL');
      expect(search.destination, 'BZE');
      expect(finders.cell('To · BZE'), findsOneWidget);
    });

    testWidgets('denied: with both ends empty only the departure carries '
        'the next dot', (tester) async {
      await pumpTicket(
        tester,
        setUp: (search) => search
          ..origin = ''
          ..destination = '',
      );
      final from = tester.widget<TicketCell>(
        finders.cell('From · Where from?'),
      );
      final to = tester.widget<TicketCell>(finders.cell('To · Where to?'));
      expect(from.next, isTrue);
      expect(to.next, isFalse);
      expect(from.semanticLabel, 'From · Where from?');

      search.chooseAirport(outbound: true, code: 'YYZ');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TicketCell>(finders.cell('From · YYZ')).next,
        isFalse,
      );
      expect(
        tester.widget<TicketCell>(finders.cell('To · Where to?')).next,
        isTrue,
      );
    });

    testWidgets('denied: a filled arrival is not asked for again', (
      tester,
    ) async {
      await pumpTicket(tester);
      await tester.tap(finders.cell('From · YYZ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Miami'));
      await tester.pumpAndSettle();
      expect(find.text('Arrival airport'), findsNothing);
      expect(find.text('Find a flight'), findsOneWidget);
      expect(search.origin, 'MIA');
    });

    testWidgets('Back from the picker keeps the airport', (tester) async {
      await pumpTicket(tester);
      await tester.tap(finders.cell('To · BZE'));
      await tester.pumpAndSettle();
      expect(find.text('Arrival airport'), findsOneWidget);
      // The picker is a sheet (PM decision 89): its Cancel or Close.
      await tester.tap(finders.sheetDismissControl());
      await tester.pumpAndSettle();
      expect(search.destination, 'BZE');
      expect(finders.cell('To · BZE'), findsOneWidget);
    });
  });

  group('dates', () {
    testWidgets('the sheet is titled "Dates": one header that names the '
        'route (PM decision 87)', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester);
      await tester.tap(finders.cell('Depart · Sun, Feb 7, 2027'));
      await tester.pumpAndSettle();
      expect(find.byType(FlightDatesSheet), findsOneWidget);
      final title = find.text(FlightDatesSheet.title);
      expect(title, findsOneWidget);
      expect(
        tester.getSemantics(title),
        containsSemantics(isHeader: true, namesRoute: true),
      );
      // The title sits above the Depart and Return fields.
      expect(
        tester.getTopLeft(title).dy,
        lessThan(tester.getTopLeft(find.text('Depart').last).dy),
      );
      semantics.dispose();
    });

    testWidgets('denied: the passengers and cabin sheet keeps its own title '
        'and is not titled "Dates"', (tester) async {
      await pumpTicket(tester);
      await flightSearch.openParty(tester);
      expect(find.byType(FlightPartySheet), findsOneWidget);
      expect(find.text(FlightDatesSheet.title), findsNothing);
      expect(finders.keptText('1 passenger · Any cabin'), findsOneWidget);
    });

    testWidgets('"Add return" opens the dates on Return; Done makes it a '
        'round trip', (tester) async {
      await pumpTicket(tester);
      await tester.tap(finders.cell('Return · Add return'));
      await tester.pumpAndSettle();
      expect(find.byType(FlightDatesSheet), findsOneWidget);
      await tester.tap(flightSearch.day(DateTime(2027, 2, 10)));
      await tester.pumpAndSettle();
      expect(finders.keptText('Sun, Feb 7 – Wed, Feb 10'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(search.roundTrip, isTrue);
      expect(search.returnDate, DateTime(2027, 2, 10));
      expect(finders.cell('Return · Wed, Feb 10, 2027'), findsOneWidget);
    });

    testWidgets('denied: Close keeps the trip one way and the dates as they '
        'were', (tester) async {
      await pumpTicket(tester);
      await tester.tap(finders.cell('Return · Add return'));
      await tester.pumpAndSettle();
      await tester.tap(flightSearch.day(DateTime(2027, 2, 10)));
      await tester.pumpAndSettle();
      await flightSearch.closeTicket(tester);
      expect(find.byType(FlightDatesSheet), findsNothing);
      expect(search.roundTrip, isFalse);
      expect(search.depart, DateTime(2027, 2, 7));
      expect(finders.cell('Return · Add return'), findsOneWidget);
    });

    testWidgets('the departure: days before today and past 550 days are '
        'struck', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester);
      await tester.tap(finders.cell('Depart'));
      await tester.pumpAndSettle();
      String label(DateTime day) =>
          tester.widget<Semantics>(flightSearch.day(day)).properties.label!;
      expect(label(DateTime(2027, 1, 6)), endsWith('unavailable'));
      expect(label(DateTime(2027, 1, 7)), contains('today'));
      expect(label(DateTime(2027, 1, 7)), isNot(contains('unavailable')));
      expect(label(DateTime(2027, 2, 7)), contains('departure'));
      // 2027-01-07 plus 550 days is 2028-07-10.
      final last = flightSearch.day(DateTime(2028, 7, 10));
      final past = flightSearch.day(DateTime(2028, 7, 11));
      await tester.ensureVisible(past);
      await tester.pumpAndSettle();
      expect(label(DateTime(2028, 7, 10)), isNot(contains('unavailable')));
      expect(label(DateTime(2028, 7, 11)), endsWith('unavailable'));
      expect(tester.widget<Semantics>(last).properties.enabled, isTrue);
      expect(tester.widget<Semantics>(past).properties.enabled, isFalse);
      semantics.dispose();
    });

    testWidgets('the return: within 365 days of the departure; a day on or '
        'before it moves the departure', (tester) async {
      await pumpTicket(tester, setUp: (search) => search.setRoundTrip(true));
      await tester.tap(finders.cell('Return'));
      await tester.pumpAndSettle();
      bool enabled(DateTime day) =>
          tester.widget<Semantics>(flightSearch.day(day)).properties.enabled!;
      expect(enabled(DateTime(2027, 2, 6)), isFalse);
      expect(enabled(DateTime(2027, 2, 7)), isTrue);
      // 2027-02-07 plus 365 days is 2028-02-07.
      final edge = flightSearch.day(DateTime(2028, 2, 8));
      await tester.ensureVisible(edge);
      await tester.pumpAndSettle();
      expect(enabled(DateTime(2028, 2, 7)), isTrue);
      expect(enabled(DateTime(2028, 2, 8)), isFalse);

      final before = flightSearch.day(DateTime(2027, 2, 7));
      await tester.ensureVisible(before);
      await tester.pumpAndSettle();
      await tester.tap(before);
      await tester.pumpAndSettle();
      // Still setting the return; the departure stays on the 7th and the
      // return waits for a later day.
      final next = flightSearch.day(DateTime(2027, 2, 9));
      await tester.tap(next);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(search.depart, DateTime(2027, 2, 7));
      expect(search.returnDate, DateTime(2027, 2, 9));
    });

    FilledButton done(WidgetTester tester) => tester.widget<FilledButton>(
      find.ancestor(of: find.text('Done'), matching: find.byType(FilledButton)),
    );

    testWidgets('a departure past the return clears it; Done waits for a new '
        'return', (tester) async {
      await pumpTicket(
        tester,
        setUp: (search) => search.chooseDates(
          depart: DateTime(2027, 2, 7),
          returnDate: DateTime(2027, 2, 10),
        ),
      );
      await tester.tap(finders.cell('Depart'));
      await tester.pumpAndSettle();
      await tester.tap(flightSearch.day(DateTime(2027, 2, 12)));
      await tester.pumpAndSettle();
      expect(finders.keptText('Fri, Feb 12'), findsWidgets);
      // The cleared return is not invented: Done waits for one.
      expect(done(tester).onPressed, isNull);
      await tester.tap(find.text('Done'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(FlightDatesSheet), findsOneWidget);
      expect(search.depart, DateTime(2027, 2, 7));

      await tester.tap(flightSearch.day(DateTime(2027, 2, 15)));
      await tester.pumpAndSettle();
      expect(finders.keptText('Fri, Feb 12 – Mon, Feb 15'), findsOneWidget);
      expect(done(tester).onPressed, isNotNull);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(search.depart, DateTime(2027, 2, 12));
      expect(search.returnDate, DateTime(2027, 2, 15));
    });

    testWidgets('denied: "Add return" with no return chosen applies nothing', (
      tester,
    ) async {
      await pumpTicket(tester);
      await tester.tap(finders.cell('Return · Add return'));
      await tester.pumpAndSettle();
      expect(done(tester).onPressed, isNull);
      await flightSearch.closeTicket(tester);
      expect(search.roundTrip, isFalse);
      expect(finders.cell('Return · Add return'), findsOneWidget);
    });

    testWidgets('the sheet shows the dates rule\'s sentence for a selection '
        'it refuses, and keeps it', (tester) async {
      await pumpTicket(
        tester,
        setUp: (search) => search.chooseDates(
          depart: DateTime(2027, 3, 1),
          returnDate: DateTime(2028, 2, 20),
        ),
      );
      await tester.tap(finders.cell('Depart'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(flightSearch.day(DateTime(2027, 2, 1)));
      await tester.pumpAndSettle();
      await tester.tap(flightSearch.day(DateTime(2027, 2, 1)));
      await tester.pumpAndSettle();
      expect(
        find.text('Choose a return date within 365 days of departure.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(search.depart, DateTime(2027, 2, 1));
      expect(search.returnDate, DateTime(2028, 2, 20));
    });
  });

  group('passengers and cabin', () {
    testWidgets('the stepper runs 1 to 9 with its bounds disabled, the title '
        'tracks the choice, Done applies it (decision 129 (1))', (
      tester,
    ) async {
      await pumpTicket(tester);
      await flightSearch.openParty(tester);
      expect(finders.keptText('1 passenger · Any cabin'), findsOneWidget);
      expect(find.text('Up to 9 passengers.'), findsOneWidget);
      final stepper = find.descendant(
        of: flightSearch.passengers,
        matching: find.byType(GestureDetector),
      );
      GestureDetector button(Finder finder) =>
          tester.widget<GestureDetector>(finder);
      expect(button(stepper.first).onTap, isNull);
      expect(button(stepper.last).onTap, isNotNull);
      for (var i = 0; i < 8; i++) {
        await tester.tap(stepper.last);
        await tester.pump();
      }
      // A draft until Done (PM decision 129 (1)).
      expect(tester.widget<DjlStepper>(flightSearch.passengers).value, 9);
      expect(search.passengers, 1);
      expect(button(stepper.last).onTap, isNull);
      expect(button(stepper.first).onTap, isNotNull);
      await tester.tap(
        find.descendant(
          of: flightSearch.cabin,
          matching: find.text('Business'),
        ),
      );
      await tester.pumpAndSettle();
      expect(finders.keptText('9 passengers · Business'), findsOneWidget);
      expect(search.cabin, 'Any cabin');
      await flightSearch.closeParty(tester);
      expect(find.byType(FlightPartySheet), findsNothing);
      expect(search.passengers, 9);
      expect(search.cabin, 'Business');
      expect(
        finders.cell('Passengers · 9 passengers · Business'),
        findsOneWidget,
      );
    });

    testWidgets('its controls lock when a search starts with the sheet open', (
      tester,
    ) async {
      await pumpTicket(tester);
      await flightSearch.openParty(tester);
      final pending = Completer<List<Offer>>();
      flights.handler = (_) => pending.future;
      unawaited(search.search());
      await tester.pump();
      expect(
        tester.widget<DjlStepper>(flightSearch.passengers).onChanged,
        isNull,
      );
      expect(
        tester.widget<ChoiceGroup<String>>(flightSearch.cabin).onChanged,
        isNull,
      );
      pending.complete(const []);
      await tester.pumpAndSettle();
      expect(
        tester.widget<DjlStepper>(flightSearch.passengers).onChanged,
        isNotNull,
      );
    });
  });

  group('the search', () {
    // PM decision 121: the action itself reads "Searching flights", as the
    // hotel and car tickets do, with no status line under it.
    testWidgets('the action keeps its width while a new search runs and '
        'reads "Searching flights"', (tester) async {
      await pumpTicket(tester);
      final action = find.ancestor(
        of: find.text('Search flights'),
        matching: find.byType(FilledButton),
      );
      final idle = tester.getSize(action);
      final pending = Completer<List<Offer>>();
      flights.handler = (_) => pending.future;
      await tester.tap(action);
      await tester.pump();
      final busy = find.ancestor(
        of: find.text('Searching flights'),
        matching: find.byType(FilledButton),
      );
      expect(tester.getSize(busy), idle);
      expect(find.text('Searching flights'), findsOneWidget);
      expect(tester.widget<FilledButton>(busy).onPressed, isNull);
      pending.complete(const []);
      await tester.pumpAndSettle();
      expect(find.text('Searching flights'), findsNothing);
    });

    testWidgets('a lost connection reads in the Warning tone with the '
        'wifi-off glyph, without Retry on the ticket', (tester) async {
      await pumpTicket(tester);
      flights.handler = (_) async => throw offline;
      await tester.tap(find.text('Search flights'));
      await tester.pumpAndSettle();
      expect(search.messageOffline, isTrue);
      expect(
        find.text(
          'Connection interrupted. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      expect(finders.action('Retry'), findsNothing);
    });

    testWidgets('the stub stacks from 130% text, the action at full width', (
      tester,
    ) async {
      await pumpTicket(tester, textScale: 1.5);
      final action = find.ancestor(
        of: find.text('Search flights'),
        matching: find.byType(FilledButton),
      );
      final ticket = tester.getRect(find.byType(SearchTicket));
      expect(tester.getSize(action).width, greaterThan(ticket.width * .8));
      expect(tester.takeException(), isNull);
    });
  });
}
