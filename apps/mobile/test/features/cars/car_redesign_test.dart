// The Cars screens of the "Ticket and Ledger" redesign (P3, mobile.md 6.9):
// the ticket's states, the counter picker, the dates and times sheet, the
// driver age sheet, the results' class rail, chips, Sort and Filters sheets
// and empty state, the car stub card, and the vehicle detail with its
// deposit stamp and price stub. Allowed and denied paths for each.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/cars/data/cars_repository.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/cars/domain/rental_rules.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/counter_picker_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_details.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_labels.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/car_search_driver.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/fixtures.dart';
import 'car_catalog.dart';

void main() {
  late FakeCarsRepository cars;

  Future<AppServices> pumpTicket(
    WidgetTester tester, {
    FakeCarsRepository? repository,
    bool disableAnimations = false,
    Size size = const Size(420, 3200),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    cars = repository ?? FakeCarsRepository((_) async => carCatalog);
    final services = testServices(
      await testSession(),
      cars: cars,
      today: carsNow,
    );
    await tester.pumpWidget(
      TestApp(
        services: services,
        disableAnimations: disableAnimations,
        home: Scaffold(
          body: CarsPage(repository: cars, clock: services.clock),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return services;
  }

  Future<void> search(WidgetTester tester) => carSearch.search(tester);

  TicketCell ticketCell(WidgetTester tester, String text) =>
      tester.widget<TicketCell>(cell(text));

  group('ticket', () {
    testWidgets('each cell reads as its label and value; the counter and '
        'the age band are spoken in words', (tester) async {
      await pumpTicket(tester);
      expect(landmark('Rent a car'), findsOneWidget);
      expect(
        ticketCell(tester, 'Pick-up · YYZ').semanticLabel,
        'Pick-up · YYZ, Toronto Pearson Airport',
      );
      expect(
        ticketCell(tester, 'Pick-up date').semanticLabel,
        'Pick-up date · Sat, Feb 6, 2027',
      );
      expect(
        ticketCell(tester, 'Pick-up time').semanticLabel,
        'Pick-up time · 10:00',
      );
      expect(
        ticketCell(tester, 'Driver age').semanticLabel,
        'Driver age · 25–69, Driver aged 25 to 69',
      );
      // Every row has a value, so no row is marked as the next one.
      expect(
        tester
            .widgetList<TicketCell>(find.byType(TicketCell))
            .where((cell) => cell.next),
        isEmpty,
      );
    });

    testWidgets('the rental days follow the started 24 hours, and drop when '
        'the drop-off is not after the pick-up', (tester) async {
      await pumpTicket(tester);
      expect(find.text('3 days'), findsOneWidget);
      await carSearch.chooseTime(tester, 'Drop-off time', '10:30');
      expect(find.text('4 days'), findsOneWidget);
      // Denied: no day count for a drop-off before the pick-up.
      await carSearch.chooseDate(tester, 'Drop-off date', '02/06/2027');
      await carSearch.chooseTime(tester, 'Drop-off time', '09:00');
      expect(find.textContaining(RegExp(r'^\d+ days?$')), findsNothing);
    });

    testWidgets('the counter hours are said once; a one-way drop-off names '
        'its own place', (tester) async {
      await pumpTicket(tester);
      expect(
        keptText(counterHoursSentence(rentalLocations.first)),
        findsOneWidget,
      );
      await tester.tap(find.text('Return to a different location'));
      await tester.pumpAndSettle();
      expect(
        keptText(counterHoursSentence(rentalLocations.first)),
        findsOneWidget,
      );
      expect(
        keptText(
          'Local time at Vancouver International Airport (Vancouver time).',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the one-way row toggles from its switch and reads as one '
        'switch', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester);
      await tester.tap(carSearch.oneWay);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(carSearch.oneWay).value, isTrue);
      expect(cell('Drop-off · YVR'), findsOneWidget);
      final node = tester.getSemantics(carSearch.oneWay);
      expect(node.label, contains('Return to a different location'));
      expect(node.label, contains('Same country only. A one-way fee applies.'));
      semantics.dispose();
    });

    testWidgets('under reduced motion the drop-off crossfades with no size '
        'animation', (tester) async {
      await pumpTicket(tester, disableAnimations: true);
      await tester.tap(find.text('Return to a different location'));
      await tester.pump();
      expect(cell('Drop-off · YVR'), findsOneWidget);
      expect(
        find.ancestor(
          of: cell('Drop-off · YVR'),
          matching: find.byType(AnimatedSize),
        ),
        findsNothing,
      );
      final switcher = tester.widget<AnimatedSwitcher>(
        find.ancestor(
          of: cell('Drop-off · YVR'),
          matching: find.byType(AnimatedSwitcher),
        ),
      );
      expect(switcher.duration, DjlMotion.fast);
    });

    testWidgets('locked while a search runs: the cells take no taps and the '
        'action says it is searching', (tester) async {
      final answer = Completer<List<Offer>>();
      await pumpTicket(
        tester,
        repository: FakeCarsRepository((_) => answer.future),
      );
      await tester.tap(find.text('Search cars'));
      await tester.pump();
      expect(find.text('Searching cars'), findsOneWidget);
      for (final label in [
        'Pick-up · YYZ',
        'Pick-up date',
        'Pick-up time',
        'Driver age',
      ]) {
        expect(ticketCell(tester, label).onTap, isNull, reason: label);
      }
      expect(tester.widget<Switch>(carSearch.oneWay).onChanged, isNull);
      // Denied: a tap on a cell opens no picker.
      await tester.tap(cell('Pick-up · YYZ'), warnIfMissed: false);
      await tester.pump();
      expect(find.text('Pick-up location'), findsNothing);
      answer.complete(carCatalog);
      await tester.pumpAndSettle();
      expect(find.byType(CarResultsPage), findsOneWidget);
    });

    testWidgets('an invalid date marks its cell and says why under it, and '
        'focus moves there', (tester) async {
      await pumpTicket(tester);
      await carSearch.chooseDate(tester, 'Drop-off date', '02/06/2027');
      await carSearch.chooseTime(tester, 'Drop-off time', '09:00');
      await tester.tap(find.text('Search cars'));
      await tester.pump();
      final dropoff = ticketCell(tester, 'Drop-off date');
      expect(dropoff.error, RentalRules.dropoffOrder);
      expect(dropoff.focusNode!.hasFocus, isTrue);
      expect(ticketCell(tester, 'Pick-up date').error, isNull);
      expect(cars.searches, isEmpty);
    });

    testWidgets('Retry-After waits under the action with its countdown', (
      tester,
    ) async {
      await pumpTicket(
        tester,
        repository: FakeCarsRepository(
          (_) async => throw TravelFailure.fromResponse(429, {
            'error': {'code': 'RATE_LIMITED', 'message': 'x'},
          }, retryAfter: '5'),
        ),
      );
      await search(tester);
      final wait = find.byKey(const ValueKey('retry-wait'));
      expect(wait, findsOneWidget);
      expect(
        tester.getTopLeft(wait).dy,
        greaterThan(tester.getBottomLeft(action('Search cars')).dy),
      );
      expect(find.text('Too many attempts.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(wait, findsNothing);
    });
  });

  group('dates and times sheet', () {
    testWidgets('a pick-up day moves the calendar to the drop-off, and a '
        'drop-off before it moves with it', (tester) async {
      await pumpTicket(tester);
      await carSearch.openDates(tester, 'Pick-up date');
      expect(find.text(CarSearchDriver.datesTitle), findsOneWidget);
      final pickUp = find.bySemanticsLabel(
        RegExp(r'^Pick-up · [A-Z][a-z]{2}, '),
      );
      expect(pickUp, findsOneWidget);
      await tester.tap(carSearch.day(DateTime(2027, 2, 20)));
      await tester.pumpAndSettle();
      // The calendar now sets the drop-off: days before the pick-up are
      // struck.
      final before = tester.widget<Semantics>(
        carSearch.day(DateTime(2027, 2, 19)),
      );
      expect(before.properties.enabled, isFalse);
      expect(before.properties.label, endsWith('unavailable'));
      await carSearch.closeDates(tester);
      expect(ticketCell(tester, 'Pick-up date').value, 'Sat, Feb 20');
      expect(ticketCell(tester, 'Drop-off date').value, 'Sun, Feb 21');
      expect(find.text('1 day'), findsOneWidget);
    });

    testWidgets('the header fields choose which end the calendar sets', (
      tester,
    ) async {
      await pumpTicket(tester);
      await carSearch.openDates(tester, 'Drop-off time');
      await tester.tap(
        find.bySemanticsLabel(RegExp(r'^Pick-up · [A-Z][a-z]{2}, ')),
      );
      await tester.pumpAndSettle();
      await tester.tap(carSearch.day(DateTime(2027, 2, 4)));
      await tester.pumpAndSettle();
      await tester.tap(
        find.bySemanticsLabel(RegExp(r'^Drop-off · [A-Z][a-z]{2}, ')),
      );
      await tester.pumpAndSettle();
      await tester.tap(carSearch.day(DateTime(2027, 2, 5)));
      await tester.pumpAndSettle();
      await carSearch.closeDates(tester);
      expect(ticketCell(tester, 'Pick-up date').value, 'Thu, Feb 4');
      expect(ticketCell(tester, 'Drop-off date').value, 'Fri, Feb 5');
    });

    testWidgets('a broken rule shows its exact sentence above Done, and '
        'only then', (tester) async {
      await pumpTicket(tester);
      await carSearch.openDates(tester, 'Drop-off date');
      // Denied: the default rental breaks no rule.
      expect(find.text(RentalRules.dropoffOrder), findsNothing);
      expect(find.text('3 days'), findsWidgets);
      await tester.tap(carSearch.day(DateTime(2027, 2, 6)));
      await tester.pumpAndSettle();
      final slot = carSearch.slot('Drop-off time', '09:00');
      await tester.ensureVisible(slot);
      await tester.tap(slot);
      await tester.pumpAndSettle();
      expect(find.text(RentalRules.dropoffOrder), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(RentalRules.dropoffOrder)).dy,
        lessThan(tester.getTopLeft(find.text('Done')).dy),
      );
      // The sheet names the counter's local time and hours word for word.
      expect(
        find.descendant(
          of: find.byType(RentalDatesSheet),
          matching: keptText(counterHoursSentence(rentalLocations.first)),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Close discards what was chosen', (tester) async {
      await pumpTicket(tester);
      await carSearch.openDates(tester, 'Pick-up time');
      final slot = carSearch.slot('Pick-up time', '08:00');
      await tester.ensureVisible(slot);
      await tester.tap(slot);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(ticketCell(tester, 'Pick-up time').value, '10:00');
    });

    testWidgets('at 200% the rails, the place and the calendar share one '
        'scroll without overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpTicket(tester, size: const Size(375, 900));
      await carSearch.openDates(tester, 'Pick-up time');
      expect(tester.takeException(), isNull);
      expect(find.byType(SlotRail), findsNWidgets(2));
      await carSearch.closeDates(tester);
    });
  });

  group('driver age sheet', () {
    testWidgets('a band applies at once, reads with its description, and '
        'the stub shows it', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester);
      await carSearch.openDriverAge(tester);
      expect(find.text(driverAgeExplanation), findsOneWidget);
      expect(
        find.bySemanticsLabel('70+, Driver aged 70 or older'),
        findsOneWidget,
      );
      await tester.tap(find.text('70+'));
      await tester.pumpAndSettle();
      expect(carSearch.ageChoice(tester, '70+').selected, isTrue);
      expect(carSearch.ageChoice(tester, '25–69').selected, isFalse);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(DriverAgeChoices), findsNothing);
      expect(ticketCell(tester, 'Driver age').value, '70+');
      await search(tester);
      expect(cars.searches.single.toQuery()['driverAge'], '70_plus');
      semantics.dispose();
    });
  });

  group('counter picker', () {
    Future<void> pumpPicker(
      WidgetTester tester,
      List<RentalLocation> counters,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 2000);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: CounterPickerPage(
            title: 'Drop-off location',
            counters: counters,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('counters sit under their country, in the listed order', (
      tester,
    ) async {
      await pumpPicker(tester, rentalLocations);
      final headings = ['Canada', 'Belize', 'United States', 'United Kingdom'];
      for (final heading in headings) {
        expect(find.text(heading), findsOneWidget, reason: heading);
      }
      final tops = [
        for (final h in headings) tester.getTopLeft(find.text(h)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(
        tester.getTopLeft(find.text('Toronto Pearson Airport')).dy,
        lessThan(tops[1]),
      );
    });

    testWidgets('typing filters and drops empty countries; clearing brings '
        'every counter back', (tester) async {
      await pumpPicker(tester, rentalLocations);
      await tester.enterText(find.byType(TextField), 'lhr');
      await tester.pump();
      expect(find.text('London Heathrow Airport'), findsOneWidget);
      expect(find.text('Canada'), findsNothing);
      expect(find.text('United Kingdom'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();
      expect(find.text('Canada'), findsOneWidget);
      expect(find.byTooltip('Clear search'), findsNothing);
    });

    testWidgets('a drop-off picker given one country lists only it', (
      tester,
    ) async {
      await pumpPicker(tester, [
        for (final counter in rentalLocations)
          if (counter.country == 'US' && counter.code != 'JFK') counter,
      ]);
      expect(find.text('United States'), findsOneWidget);
      expect(find.text('Canada'), findsNothing);
      expect(find.text('Miami International Airport'), findsOneWidget);
      expect(find.text('New York JFK Airport'), findsNothing);
      await tester.tap(find.text('Miami International Airport'));
      await tester.pumpAndSettle();
      expect(find.byType(CounterPickerPage), findsNothing);
    });
  });

  group('results', () {
    testWidgets('the title names the pick-up counter and stays while a '
        're-search runs', (tester) async {
      final waiting = Completer<List<Offer>>();
      await pumpTicket(
        tester,
        repository: FakeCarsRepository(
          (request) =>
              request.refundable ? waiting.future : Future.value(carCatalog),
        ),
      );
      await search(tester);
      const title = 'Rental cars at Toronto Pearson Airport';
      expect(find.text(title), findsOneWidget);
      final at = tester.getTopLeft(find.text(title));
      await tester.tap(chip('Free cancellation only'));
      await tester.pump();
      expect(tester.getTopLeft(find.text(title)), at);
      waiting.complete([freeEconomy]);
      await tester.pumpAndSettle();
      expect(find.text('1 car'), findsOneWidget);
    });

    testWidgets('the class rail filters on the device and keeps its height', (
      tester,
    ) async {
      await pumpTicket(tester);
      await search(tester);
      final rail = find.byKey(const ValueKey('car-class-rail'));
      final height = tester.getSize(rail).height;
      final minivan = find.descendant(of: rail, matching: find.text('Minivan'));
      await tester.drag(rail, const Offset(-400, 0));
      await tester.pumpAndSettle();
      await tester.tap(minivan);
      await tester.pumpAndSettle();
      expect(find.text('1 car'), findsOneWidget);
      expect(find.text(shuttleMinivan.title), findsOneWidget);
      expect(chip('Filters'), findsOneWidget);
      expect(tester.widget<FilterChip>(chip('Filters')).selected, isTrue);
      expect(tester.getSize(rail).height, height);
      await tester.drag(rail, const Offset(400, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Any class'));
      await tester.pumpAndSettle();
      expect(find.text('4 cars'), findsOneWidget);
    });

    testWidgets('Automatic and Manual are one single-choice pair', (
      tester,
    ) async {
      await pumpTicket(tester);
      await search(tester);
      // The chip may lie past the edge of its sideways row (decision 108).
      await tester.ensureVisible(chip('Automatic'));
      await tester.pumpAndSettle();
      await tester.tap(chip('Automatic'));
      await tester.pumpAndSettle();
      expect(find.text('3 cars'), findsOneWidget);
      // The chip may lie past the edge of its sideways row (decision 108).
      await tester.ensureVisible(chip('Manual'));
      await tester.pumpAndSettle();
      await tester.tap(chip('Manual'));
      await tester.pumpAndSettle();
      expect(find.text('1 car'), findsOneWidget);
      expect(tester.widget<FilterChip>(chip('Automatic')).selected, isFalse);
      expect(tester.widget<FilterChip>(chip('Manual')).selected, isTrue);
      await tester.tap(chip('Manual'));
      await tester.pumpAndSettle();
      expect(find.text('4 cars'), findsOneWidget);
    });

    testWidgets('Sort closes on a choice and marks itself while not the '
        'server order', (tester) async {
      await pumpTicket(tester);
      await search(tester);
      expect(tester.widget<FilterChip>(chip('Sort')).selected, isFalse);
      await carSearch.chooseSort(tester, 'Highest price');
      expect(find.text('Sort by'), findsNothing);
      expect(tester.widget<FilterChip>(chip('Sort')).selected, isTrue);
      await carSearch.chooseSort(tester, 'Recommended');
      expect(tester.widget<FilterChip>(chip('Sort')).selected, isFalse);
    });

    testWidgets('Filters change nothing until "Show N cars", whose count '
        'follows the choices', (tester) async {
      await pumpTicket(tester);
      await search(tester);
      // The chip may lie past the edge of its sideways row (decision 108).
      await tester.ensureVisible(chip('Filters'));
      await tester.pumpAndSettle();
      await tester.tap(chip('Filters'));
      await tester.pumpAndSettle();
      expect(find.text('Show 4 cars'), findsOneWidget);
      await tester.tap(find.text('7 or more').last);
      await tester.pumpAndSettle();
      expect(find.text('Show 1 car'), findsOneWidget);
      // Denied: closing the sheet keeps the list as it was.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('4 cars'), findsOneWidget);
      expect(tester.widget<FilterChip>(chip('Filters')).selected, isFalse);
      // Allowed: the action applies the choices.
      await carSearch.chooseFilter(tester, 'Harbour Car Hire');
      expect(find.text('2 cars'), findsOneWidget);
      expect(tester.widget<FilterChip>(chip('Filters')).selected, isTrue);
    });

    testWidgets('no match offers "Change search", which opens the ticket', (
      tester,
    ) async {
      await pumpTicket(tester);
      await search(tester);
      await carSearch.chooseFilter(tester, '7 or more');
      await tester.tap(chip('Manual'));
      await tester.pumpAndSettle();
      expect(find.text('0 cars'), findsOneWidget);
      await tester.tap(action('Change search'));
      await tester.pumpAndSettle();
      expect(find.text('Search cars'), findsOneWidget);
    });

    testWidgets('a new search from the sheet holds the list with skeletons; '
        'a re-search does not', (tester) async {
      final semantics = tester.ensureSemantics();
      var round = 0;
      final waiting = Completer<List<Offer>>();
      await pumpTicket(
        tester,
        repository: FakeCarsRepository(
          (_) => round++ == 0 ? Future.value(carCatalog) : waiting.future,
        ),
      );
      await search(tester);
      await carSearch.openTicket(tester);
      await tester.tap(find.text('Search cars'));
      await tester.pump();
      // Three card skeletons, the first carrying the one status, as hotels
      // and flights draw them (PM decision 125).
      expect(find.byType(Skeleton), findsNWidgets(3));
      expect(
        tester.getSemantics(find.byType(Skeleton).first).label,
        'Searching cars',
      );
      waiting.complete([freeEconomy]);
      await tester.pumpAndSettle();
      expect(find.byType(Skeleton), findsNothing);
      expect(find.text('1 car'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the first results rise in once; later lists appear at once', (
      tester,
    ) async {
      await pumpTicket(tester);
      await tester.tap(find.text('Search cars'));
      await tester.pump();
      await tester.pump();
      final card = find.ancestor(
        of: find.byKey(ValueKey(freeEconomy.id)),
        matching: find.byType(Opacity),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<Opacity>(card.first).opacity, lessThan(1));
      await tester.pumpAndSettle();
      expect(tester.widget<Opacity>(card.first).opacity, 1);
      final manual = chip('Manual');
      await tester.ensureVisible(manual);
      await tester.pumpAndSettle();
      await tester.tap(manual.hitTestable());
      await tester.pump();
      expect(tester.widget<FilterChip>(manual).selected, isTrue);
      await tester.tap(manual.hitTestable());
      await tester.pump();
      expect(tester.widget<FilterChip>(manual).selected, isFalse);
      expect(tester.widget<Opacity>(card.first).opacity, 1);
    });

    testWidgets('a card tones its tier line and reads every field', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester);
      await search(tester);
      TierTone tone(String text) => tester
          .widget<TierLine>(
            find
                .ancestor(of: keptText(text), matching: find.byType(TierLine))
                .first,
          )
          .tier;
      expect(tone('Free cancellation'), TierTone.free);
      expect(tone('Prepaid, nonrefundable'), TierTone.none);
      expect(
        tone('Free cancellation has ended · USD 15.00 to cancel'),
        TierTone.late,
      );
      final label = tester
          .getSemantics(find.bySemanticsLabel(RegExp('^Chrysler Pacifica')))
          .label;
      expect(label, contains('Minivan'));
      expect(label, contains('7 seats'));
      expect(label, contains('USD 277.98 total · 3 days'));
      expect(label, contains('USD 39.00 a day'));
      semantics.dispose();
    });

    testWidgets('a card opens the vehicle detail as the offer route', (
      tester,
    ) async {
      await pumpTicket(tester);
      await search(tester);
      final observer = <Route<dynamic>>[];
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      await tester.tap(find.text(freeEconomy.title));
      await tester.pumpAndSettle();
      navigator.popUntil((route) {
        observer.add(route);
        return true;
      });
      expect(observer.single.settings.name, '/offer');
      expect(observer.single.settings.arguments, isA<OfferDetailsRoute>());
      expect(find.byType(CarOfferDetails), findsOneWidget);
      expect(priceStub(), findsOneWidget);
    });
  });

  group('vehicle detail', () {
    Future<void> pumpDetail(WidgetTester tester, Offer offer) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 4800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession(), today: carsNow),
          home: CarOfferDetails(offer: offer),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the deposit is its own stamp in the counter currency and '
        'never part of the online total', (tester) async {
      await pumpDetail(tester, freeEconomy);
      final stamp = find.byType(DepositStamp);
      expect(stamp, findsOneWidget);
      expect(
        find.descendant(of: stamp, matching: find.text('CAD 200.00')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: stamp, matching: find.text(depositHoldSentence)),
        findsOneWidget,
      );
      // The stub leads with the online total alone (USD 132.21), and the
      // deposit appears nowhere in it.
      expect(
        find.descendant(of: priceStub(), matching: find.text('USD 132.21')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: priceStub(), matching: find.textContaining('200')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: priceStub(),
          matching: keptText('Rental total · 3 days'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('"Show price details" opens the ledger without the deposit', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpDetail(tester, freeEconomy);
      final facts = find.descendant(
        of: priceStub(),
        matching: find.text('USD 132.21'),
      );
      await tester.tap(facts);
      await tester.pumpAndSettle();
      final sheet = find.byType(PriceDetailsSheet);
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.text('Daily rate')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('Rental total')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.textContaining('Deposit')),
        findsNothing,
      );
      semantics.dispose();
    });

    testWidgets('the tier in force carries the current dot; generic terms '
        'mark none', (tester) async {
      await pumpDetail(tester, freeEconomy);
      bool lemonDot() =>
          tester.widgetList<Container>(find.byType(Container)).any((box) {
            final decoration = box.decoration;
            return decoration is BoxDecoration &&
                decoration.shape == BoxShape.circle &&
                decoration.color == DjlColor.lemon;
          });
      expect(lemonDot(), isTrue);
      await pumpDetail(tester, carOffer);
      expect(lemonDot(), isFalse);
    });

    testWidgets('malformed details fail closed with no price stub', (
      tester,
    ) async {
      final broken = carOfferWith(details: const {'pickup': 'YYZ'});
      await pumpDetail(tester, broken);
      expect(priceStub(), findsNothing);
      expect(find.byType(UnsupportedKindNotice), findsOneWidget);
      expect(carPriceStubCaption(broken), isNull);
      expect(find.byType(OfferDetails), findsOneWidget);
    });

    testWidgets('a one-way rental lists its fees online and the drop-off '
        'zone by place', (tester) async {
      await pumpDetail(tester, oneWayYoungDriver);
      // Drawn with the amount kept whole (PM decision 134 (3)).
      expect(keptText('Young driver fee USD 75.00'), findsOneWidget);
      expect(keptText('One-way fee USD 75.00'), findsOneWidget);
      expect(
        keptText(
          'Vancouver International Airport (YVR)\nTue, Feb 9, 2027 · 10:00 (Vancouver time)',
        ),
        findsOneWidget,
      );
    });
  });

  group('labels and options', () {
    test('a vehicle name keeps its own words; "or similar" is never added', () {
      expect(CarLabels.vehicleName('Kia Rio or similar'), (
        'Kia Rio',
        'or similar',
      ));
      expect(CarLabels.vehicleName('Prepaid Compact'), (
        'Prepaid Compact',
        null,
      ));
      expect(CarLabels.vehicleName(' or similar'), (' or similar', null));
    });

    test('countries in sentence case, unknown codes as sent', () {
      expect(CarLabels.country('CA'), 'Canada');
      expect(CarLabels.country('US'), 'United States');
      expect(CarLabels.country('BZ'), 'Belize');
      expect(CarLabels.country('GB'), 'United Kingdom');
      expect(CarLabels.country('ZZ'), 'ZZ');
    });

    test('counts say one or many', () {
      expect(CarLabels.seats(1), '1 seat');
      expect(CarLabels.seats(5), '5 seats');
      expect(CarLabels.bags(2), '2 bags');
      expect(CarLabels.doors(1), '1 door');
      expect(CarLabels.doors(4), '4 doors');
    });

    test('filter options follow the class order and keep a kept filter', () {
      final details = [
        for (final offer in carCatalog) carDetailsOf(offer.details)!,
      ];
      final options = CarFilterOptions.of(
        details,
        const CarFilters(vehicleClass: 'suv', supplier: 'Elsewhere'),
      );
      expect(options.classes, [
        'economy',
        'compact',
        'suv',
        'premium',
        'minivan',
      ]);
      expect(options.suppliers, [
        'Elsewhere',
        'Harbour Car Hire',
        'Maple Drive',
      ]);
      expect(options.seats, [4, 5, 7]);
      final unknown = CarFilterOptions.of(
        details,
        const CarFilters(vehicleClass: 'hovercraft'),
      );
      expect(unknown.classes.last, 'hovercraft');
    });

    testWidgets('the card tone of an ended or fee tier', (tester) async {
      final ended = carOfferWith(
        details: {...carDetails(), 'cancellation': freeTier},
      );
      final fee = carOfferWith(
        details: {
          ...carDetails(),
          'cancellation': {'tier': 'fee', 'feeMinor': 500},
        },
      );
      final none = carOfferWith(
        details: {
          ...carDetails(),
          'cancellation': {'tier': 'none'},
        },
      );
      final after = DateTime.utc(2027, 2, 6);
      expect(CarResult.toneOf(ended, after), TierTone.ended);
      expect(CarResult.toneOf(fee, carsNow), TierTone.fee);
      expect(CarResult.toneOf(none, carsNow), TierTone.none);
      expect(CarResult.toneOf(carOffer, after), TierTone.ended);
      expect(CarResult.toneOf(carOffer, carsNow), TierTone.free);
    });
  });
}
