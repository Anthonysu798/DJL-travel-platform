// The flight search ticket, moved unchanged from search_pages_test.dart by
// F2 (the flights package owns it next): refused dates and airports, the
// airport picker's no-match line, and the controls locked while a search
// runs.
import 'dart:async';
import 'dart:ui' show SemanticsValidationResult;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/ui/fields.dart';
import 'package:djl_travel/ui/ticket.dart';
import 'package:djl_travel/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SemanticsData;
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/flight_search_driver.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart' as finders;
import '../../support/fixtures.dart';

void main() {
  // Tall enough that results and errors render without scrolling.
  Future<void> pumpPage(
    WidgetTester tester,
    Widget page, {
    required AppServices services,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Scaffold(body: page),
      ),
    );
  }

  Finder control(String label) => finders.cell(label);

  // A ticket cell's outline: its ring, or null while it has none.
  BorderSide? outline(WidgetTester tester, String label) {
    final ring = tester.widget<AnimatedContainer>(
      find
          .descendant(
            of: control(label),
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    final side = ((ring.decoration! as BoxDecoration).border! as Border).top;
    return side.color.a == 0 ? null : side;
  }

  SemanticsData semanticsOf(WidgetTester tester, String label) =>
      tester.getSemantics(control(label)).getSemanticsData();

  // The ticket cell's error ring (mobile.md 5 TicketCell, invalid).
  const errorOutline = BorderSide(color: DjlColor.error, width: 1.5);

  group('FlightsPage', () {
    testWidgets('a departure that became past overnight is refused inline', (
      tester,
    ) async {
      var now = DateTime(2027, 1, 7, 9);
      final flights = FakeFlightsRepository();
      final services = testServices(await testSession(), flights: flights);
      await pumpPage(
        tester,
        FlightsPage(repository: flights, clock: () => now),
        services: services,
      );
      now = DateTime(2027, 3, 1, 9);
      await tester.tap(find.text('Search flights'));
      await tester.pumpAndSettle();

      expect(
        find.text('Choose a departure date from today onward.'),
        findsOneWidget,
      );
      expect(flights.searches, isEmpty);
      expect(outline(tester, 'Depart'), errorOutline);
    });

    testWidgets('the same airport twice shows an inline error under To', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final flights = FakeFlightsRepository();
      final services = testServices(await testSession(), flights: flights);
      final search = FlightSearchController(
        repository: flights,
        clock: services.clock,
      );
      addTearDown(search.dispose);
      await pumpPage(
        tester,
        FlightsPage(
          repository: flights,
          clock: services.clock,
          controller: search,
        ),
        services: services,
      );

      // The picker keeps the other end out of reach, so the same airport
      // twice reaches the ticket only from outside it (a deep link, a
      // board); the ticket still refuses it.
      search.chooseAirport(outbound: false, code: 'YYZ');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search flights'));
      await tester.pumpAndSettle();

      expect(find.text('Choose a different arrival airport.'), findsOneWidget);
      expect(flights.searches, isEmpty);
      final toButton = tester.widget<TicketCell>(finders.cell('To · YYZ'));
      expect(toButton.focusNode!.hasFocus, isTrue);
      expect(outline(tester, 'To · YYZ'), errorOutline);
      expect(outline(tester, 'From · YYZ'), isNull);
      final toSemantics = semanticsOf(tester, 'To · YYZ');
      expect(toSemantics.hint, 'Error: Choose a different arrival airport.');
      expect(toSemantics.validationResult, SemanticsValidationResult.invalid);

      await tester.tap(finders.cell('To · YYZ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Miami'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a different arrival airport.'), findsNothing);
      expect(outline(tester, 'To · MIA'), isNull);

      await tester.tap(find.text('Search flights'));
      await tester.pumpAndSettle();
      final query = flights.searches.single.toQuery();
      expect(query['destination'], 'MIA');
      expect(query.containsKey('endDate'), isFalse);
      expect(find.text('1 fare'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('an unknown airport search shows a notice in the picker', (
      tester,
    ) async {
      final services = testServices(await testSession());
      await pumpPage(
        tester,
        FlightsPage(repository: services.flights, clock: services.clock),
        services: services,
      );
      await tester.tap(finders.cell('From · YYZ'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Atlantis');
      await tester.pumpAndSettle();
      expect(
        find.text('No matching airports. Try a city or airport code.'),
        findsOneWidget,
      );
    });
    testWidgets('passengers and cabin are locked while a search runs', (
      tester,
    ) async {
      final pending = Completer<List<Offer>>();
      final flights = FakeFlightsRepository((_) => pending.future);
      final services = testServices(await testSession(), flights: flights);
      await pumpPage(
        tester,
        FlightsPage(repository: flights, clock: services.clock),
        services: services,
      );
      // Passengers and cabin are one ticket cell that opens their sheet,
      // with the Passengers stepper and the "Cabin / fare" list in it.
      TicketCell party() => tester.widget<TicketCell>(flightSearch.party);
      DjlStepper passengers() =>
          tester.widget<DjlStepper>(flightSearch.passengers);
      ChoiceGroup<String> cabin() =>
          tester.widget<ChoiceGroup<String>>(flightSearch.cabin);
      await flightSearch.openParty(tester);
      expect(passengers().onChanged, isNotNull);
      expect(cabin().onChanged, isNotNull);
      await flightSearch.closeParty(tester);

      await tester.tap(find.text('Search flights'));
      await tester.pump();
      expect(find.text('Searching flights'), findsWidgets);
      expect(party().onTap, isNull);
      expect(
        tester.widget<SearchTicket>(find.byType(SearchTicket)).locked,
        isTrue,
      );
      // A tap on the locked control opens no menu.
      await tester.tap(flightSearch.party, warnIfMissed: false);
      await tester.pump();
      expect(find.text('Business'), findsNothing);

      pending.complete(const [flightOffer]);
      await tester.pumpAndSettle();
      expect(find.text('1 fare'), findsOneWidget);
      await flightSearch.openTicket(tester);
      await flightSearch.openParty(tester);
      expect(passengers().onChanged, isNotNull);
      expect(cabin().onChanged, isNotNull);
      expect(flights.searches, hasLength(1));
    });
  });
}
