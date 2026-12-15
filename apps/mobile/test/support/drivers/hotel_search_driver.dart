// The hotel search driver (P1 after F2).
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../finders.dart';
import '../icons.dart';
import 'search_driver.dart';

/// Drives the hotel ticket: "Find a stay". Each ticket cell opens its own
/// picker (docs/design/mobile.md 6.5): the destination sheet with its
/// field, the stay dates calendar, the guests stepper. The driver opens the
/// picker, makes the choice and confirms it, so tests read like the
/// traveler's steps.
class HotelSearchDriver extends SearchDriver {
  const HotelSearchDriver();

  @override
  String get searchLabel => 'Search hotels';

  @override
  String get landmark => 'Find a stay';

  /// The destination input of the destination picker (open it first with
  /// [openDestination]).
  Finder get destination => field('Destination');

  /// The ticket's Destination cell.
  Finder get destinationCell {
    final home = find.byWidgetPredicate(
      (widget) => widget is CompactField && widget.caption == 'Destination',
    );
    return home.evaluate().isNotEmpty ? home : cell('Destination');
  }

  /// Opens the destination picker from the ticket, opening the ticket first
  /// from the results when needed. Nothing happens when it is open.
  Future<void> openDestination(WidgetTester tester) async {
    if (destination.evaluate().isNotEmpty) return;
    await openTicket(tester);
    await _reveal(tester, destinationCell);
    await tester.tap(destinationCell);
    await tester.pumpAndSettle();
  }

  /// Types [text] as the destination in the picker and confirms it with
  /// Done, opening the ticket first from the results when needed.
  Future<void> enterDestination(WidgetTester tester, String text) async {
    await openDestination(tester);
    await tester.enterText(destination, text);
    await tester.pump();
    await tester.tap(find.byKey(destinationDoneKey));
    await tester.pumpAndSettle();
  }

  /// A day of the open dates sheet ("Tuesday, February 9, 2027, …").
  Finder day(DateTime date) {
    final spoken = spokenDay(date);
    return find.byWidgetPredicate((widget) {
      if (widget is! Semantics || widget.properties.button != true) {
        return false;
      }
      final label = widget.properties.label ?? '';
      return label == spoken || label.startsWith('$spoken,');
    }, description: 'calendar day $spoken');
  }

  /// Chooses the stay in the dates sheet and confirms it: [checkIn] from
  /// the Check-in cell (then [checkOut], when given), or [checkOut] alone
  /// from the Check-out cell. Opens the ticket first from the results when
  /// needed.
  Future<void> chooseDates(
    WidgetTester tester, {
    DateTime? checkIn,
    DateTime? checkOut,
  }) async {
    await openTicket(tester);
    final from = cell(checkIn != null ? 'Check-in' : 'Check-out');
    await _reveal(tester, from);
    await tester.tap(from);
    await tester.pumpAndSettle();
    if (checkIn != null) await tapDay(tester, checkIn);
    if (checkOut != null) await tapDay(tester, checkOut);
    await tester.tap(find.byKey(datesDoneKey));
    await tester.pumpAndSettle();
  }

  /// Scrolls the open dates sheet to [date] and taps it.
  Future<void> tapDay(WidgetTester tester, DateTime date) async {
    final target = day(date);
    final months = find
        .ancestor(
          of: find.byType(RangeCalendar).first,
          matching: find.byType(Scrollable),
        )
        .first;
    for (final step in const [-280.0, 280.0]) {
      for (var i = 0; i < 40 && target.evaluate().isEmpty; i++) {
        await tester.drag(months, Offset(0, step));
        await tester.pump();
      }
      if (target.evaluate().isNotEmpty) break;
    }
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pump();
  }

  /// Sets the party to [guests] with the guests stepper and closes the
  /// sheet with Done.
  Future<void> setGuests(WidgetTester tester, int guests) async {
    await openTicket(tester);
    final guestsCell = cell('Guests');
    await _reveal(tester, guestsCell);
    await tester.tap(guestsCell);
    await tester.pumpAndSettle();
    final stepper = find.byType(DjlStepper);
    Finder button(TravelIconData icon) => find
        .ancestor(
          of: find.descendant(of: stepper, matching: findTravelIcon(icon)),
          matching: find.byType(GestureDetector),
        )
        .first;
    for (var i = 0; i < 9; i++) {
      final value = tester.widget<DjlStepper>(stepper).value;
      if (value == guests) break;
      await tester.tap(
        button(value < guests ? TravelIcons.plus : TravelIcons.minus),
      );
      await tester.pump();
    }
    await tester.tap(find.byKey(guestsDoneKey));
    await tester.pumpAndSettle();
  }
}

/// Brings a ticket cell into view when it is not already tappable. A cell
/// that is on screen stays where it is, so it is never scrolled under the
/// status bar (which taps scroll to the top on iOS).
Future<void> _reveal(WidgetTester tester, Finder target) async {
  if (target.hitTestable().evaluate().isNotEmpty) return;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  if (target.hitTestable().evaluate().isNotEmpty) return;
  final scrollable = find
      .ancestor(of: target, matching: find.byType(Scrollable))
      .first;
  await tester.drag(scrollable, const Offset(0, 160));
  await tester.pumpAndSettle();
}

const hotelSearch = HotelSearchDriver();
