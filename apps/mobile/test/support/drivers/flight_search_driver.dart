// The flight search driver (P2 after F2): the flight ticket's cells each
// open their own picker (docs/design/mobile.md 6.8): the airport picker,
// the dates sheet and the passengers and cabin sheet.
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/ui/fields.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../finders.dart' as finders;
import 'search_driver.dart';

/// Drives the flight ticket: "Find a flight".
class FlightSearchDriver extends SearchDriver {
  const FlightSearchDriver();

  @override
  String get searchLabel => 'Search flights';

  @override
  String get landmark => 'Find a flight';

  /// Chooses [airport] (its name as listed) for the From or To cell whose
  /// words contain [cell], for example "From · YYZ".
  Future<void> chooseAirport(
    WidgetTester tester, {
    required String cell,
    required String airport,
  }) async {
    await openTicket(tester);
    await tester.ensureVisible(this.cell(cell));
    await tester.pumpAndSettle();
    await tester.tap(this.cell(cell));
    await tester.pumpAndSettle();
    await tester.tap(find.text(airport));
    await tester.pumpAndSettle();
  }

  /// The ticket cell whose words contain [text] ("From · YYZ", "Depart").
  Finder cell(String text) => finders.cell(text);

  /// The passengers and cabin cell on the ticket's stub ("Passengers · 1
  /// passenger · Any cabin"), which opens their sheet.
  Finder get party => finders.cell('Passengers ·');

  /// The Passengers stepper in the passengers and cabin sheet.
  Finder get passengers => find.byWidgetPredicate(
    (widget) => widget is DjlStepper && widget.label == 'Passengers',
    description: 'Passengers stepper',
  );

  /// The "Cabin / fare" list in the passengers and cabin sheet.
  Finder get cabin => find.byWidgetPredicate(
    (widget) => widget is ChoiceGroup && widget.label == 'Cabin / fare',
    description: 'Cabin / fare choices',
  );

  /// Opens the passengers and cabin sheet from the ticket (opening the
  /// ticket first from the results when needed).
  Future<void> openParty(WidgetTester tester) async {
    await openTicket(tester);
    await tester.ensureVisible(party);
    await tester.pumpAndSettle();
    await tester.tap(party);
    await tester.pumpAndSettle();
  }

  /// Closes the passengers and cabin sheet with its "Done".
  Future<void> closeParty(WidgetTester tester) async {
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
  }

  /// Sets the passengers to [count] with the sheet's stepper, then closes
  /// the sheet.
  Future<void> setPassengers(WidgetTester tester, int count) async {
    await openParty(tester);
    final stepper = find.descendant(
      of: passengers,
      matching: find.byType(GestureDetector),
    );
    while (tester.widget<DjlStepper>(passengers).value != count) {
      final raise = tester.widget<DjlStepper>(passengers).value < count;
      // The stepper's round buttons: minus first, plus last.
      await tester.tap(raise ? stepper.last : stepper.first);
      await tester.pumpAndSettle();
    }
    await closeParty(tester);
  }

  /// Chooses [name] in the sheet's "Cabin / fare" list, then closes the
  /// sheet.
  Future<void> chooseCabin(WidgetTester tester, String name) async {
    await openParty(tester);
    await tester.tap(find.descendant(of: cabin, matching: find.text(name)));
    await tester.pumpAndSettle();
    await closeParty(tester);
  }

  /// The day cell for [date] in the open dates sheet.
  Finder day(DateTime date) => find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        (widget.properties.label?.startsWith(spokenDay(date)) ?? false),
    description: 'day ${spokenDay(date)}',
  );

  /// Chooses the dates in the dates sheet opened from the Depart cell: the
  /// departure, then the return on a round trip, then "Done".
  Future<void> chooseDates(
    WidgetTester tester, {
    required DateTime depart,
    DateTime? returnDate,
  }) async {
    await openTicket(tester);
    await tester.ensureVisible(cell('Depart'));
    await tester.pumpAndSettle();
    await tester.tap(cell('Depart'));
    await tester.pumpAndSettle();
    for (final date in [depart, ?returnDate]) {
      await tester.ensureVisible(day(date));
      await tester.pumpAndSettle();
      await tester.tap(day(date));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
  }
}

const flightSearch = FlightSearchDriver();
