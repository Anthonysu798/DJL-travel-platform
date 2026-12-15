// The car search driver (P3): how a test reaches the Cars ticket's per-row
// pickers (docs/design/mobile.md 6.9) and the results' Sort and Filters
// sheets. Tests keep calling it as the ticket's controls move.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_labels.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart'
    show RentalDatesSheet;
import 'package:djl_travel/ui/calendar.dart';
import 'package:djl_travel/ui/fields.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../finders.dart';
import 'search_driver.dart';

/// Drives the cars ticket: "Rent a car".
class CarSearchDriver extends SearchDriver {
  const CarSearchDriver();

  @override
  String get searchLabel => 'Search cars';

  @override
  String get landmark => 'Rent a car';

  /// The one-way control, "Return to a different location".
  Finder get oneWay => toggle('Return to a different location');

  /// The dates and times sheet's title.
  static const datesTitle = 'Dates and times';

  /// Opens the dates and times sheet from the ticket cell labelled [label]
  /// ("Pick-up date", "Drop-off date", "Pick-up time", "Drop-off time"),
  /// opening the ticket first when needed. The calendar then sets the
  /// pick-up or the drop-off, as the cell names.
  Future<void> openDates(WidgetTester tester, String label) async {
    await openTicket(tester);
    final target = cell(label);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// Closes the dates and times sheet with its Done, scrolling the sheet to
  /// it first where it ends the sheet's scroll (from 150% text, PM decision
  /// 109).
  Future<void> closeDates(WidgetTester tester) async {
    if (find.text('Done').evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text('Done'),
        400,
        scrollable: find
            .descendant(
              of: find.byType(RentalDatesSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(find.text('Done').last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
  }

  /// The slot [time] on the rail labelled [label] ("Pick-up time",
  /// "Drop-off time") of the open dates and times sheet.
  Finder slot(String label, String time) => find.descendant(
    of: find.byWidgetPredicate((w) => w is SlotRail && w.label == label),
    matching: find.text(time),
  );

  /// Chooses [time] for the pick-up or drop-off time labelled [label] in
  /// the dates and times sheet, opening the ticket first when needed, and
  /// closes the sheet.
  Future<void> chooseTime(
    WidgetTester tester,
    String label,
    String time,
  ) async {
    await openDates(tester, label);
    final target = slot(label, time);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
    await closeDates(tester);
  }

  /// The calendar day [date] in the open dates and times sheet (its cell is
  /// read as the full date, then its role).
  Finder day(DateTime date) => find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        (w.properties.label ?? '').startsWith(spokenDay(date)) &&
        w.properties.button == true,
  );

  /// Chooses the day [typed] ("MM/DD/YYYY") for the date labelled [label]
  /// ("Pick-up date", "Drop-off date") in the dates and times sheet, and
  /// closes the sheet.
  Future<void> chooseDate(
    WidgetTester tester,
    String label,
    String typed,
  ) async {
    final [month, date, year] = typed.split('/').map(int.parse).toList();
    await openDates(tester, label);
    final target = day(DateTime(year, month, date));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
    await closeDates(tester);
  }

  /// Opens the driver age sheet from the ticket's stub.
  Future<void> openDriverAge(WidgetTester tester) async {
    await openTicket(tester);
    final target = cell('Driver age');
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// Chooses the age band labelled [label] ("21–24", "25–69", "70+") in the
  /// driver age sheet, and closes it with Done.
  Future<void> chooseDriverAge(WidgetTester tester, String label) async {
    await openDriverAge(tester);
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
  }

  /// The age band labelled [label] in the open driver age sheet, and
  /// whether it is the chosen one.
  ({bool selected}) ageChoice(WidgetTester tester, String label) {
    final group = tester.widget<ChoiceGroup<DriverAgeBand>>(
      find.byType(ChoiceGroup<DriverAgeBand>),
    );
    final band = group.value;
    return (selected: band != null && CarLabels.driverAge(band) == label);
  }

  /// The spoken description [text] ("Driver aged 70 or older") of an age
  /// band in the open driver age sheet; each row is read with it.
  Finder ageDescription(Pattern text) => find.descendant(
    of: find.byType(ChoiceGroup<DriverAgeBand>),
    matching: find.textContaining(text),
  );

  /// Chooses [option] ("Minivan", "Any company", "7 or more") in the
  /// results' Filters sheet and applies it with "Show N cars".
  Future<void> chooseFilter(WidgetTester tester, String option) async {
    final filters = chip('Filters');
    await tester.ensureVisible(filters);
    await tester.pumpAndSettle();
    await tester.tap(filters);
    await tester.pumpAndSettle();
    final choice = find.text(option).last;
    await tester.ensureVisible(choice);
    await tester.pumpAndSettle();
    await tester.tap(choice);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp(r'^Show \d+ cars?$')));
    await tester.pumpAndSettle();
  }

  /// Chooses [option] ("Recommended", "Lowest price", "Highest price") in
  /// the results' Sort sheet, which closes on the choice.
  Future<void> chooseSort(WidgetTester tester, String option) async {
    final sort = chip('Sort');
    await tester.ensureVisible(sort);
    await tester.pumpAndSettle();
    await tester.tap(sort);
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }
}

const carSearch = CarSearchDriver();
