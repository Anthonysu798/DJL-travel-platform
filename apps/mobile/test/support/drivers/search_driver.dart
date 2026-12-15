// Search drivers: how a test reaches a vertical's search ticket and runs a
// search, wherever the ticket is (docs/design/mobile.md 3.3). On Home the
// compact ticket opens a result route; once results are pushed, the results header's search
// stub opens the same ticket as a sheet over them. Each vertical's driver
// passes to its flow package (P1 hotels, P2 flights, P3 cars), which updates
// it as the ticket moves to per-row pickers; tests keep calling it.
import 'package:djl_travel/ui/ticket.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

import '../finders.dart';

/// Drives one vertical's search ticket.
abstract class SearchDriver {
  const SearchDriver();

  /// The ticket's action: "Search hotels", "Search flights", "Search cars".
  String get searchLabel;

  /// The ticket's landmark: "Find a stay", "Find a flight", "Rent a car".
  String get landmark;

  /// Whether the ticket is on screen (Home, or the sheet over results).
  bool ticketShown(WidgetTester tester) =>
      find.text(searchLabel).evaluate().isNotEmpty;

  /// Opens the ticket from the results: taps the search stub and waits for
  /// the sheet. Nothing happens when the ticket is already on screen. With
  /// [settle] false it pumps the sheet's entrance for a fixed time instead of
  /// settling (a progress indicator keeps animating while a search runs).
  Future<void> openTicket(WidgetTester tester, {bool settle = true}) async {
    if (ticketShown(tester)) return;
    final stub = find.byType(SearchStub);
    if (stub.evaluate().isNotEmpty) {
      await tester.tap(stub);
    } else {
      if (find.byKey(const ValueKey('home-ticket')).evaluate().isEmpty &&
          tab('Home').evaluate().isNotEmpty) {
        await tester.tap(tab('Home'));
        await _settle(tester, settle);
      }
      final label = switch (searchLabel) {
        'Search hotels' => 'Hotels',
        'Search flights' => 'Flights',
        'Search cars' => 'Cars',
        _ => throw StateError('Unknown search action'),
      };
      final item = vertical(label);
      await Scrollable.ensureVisible(tester.element(item), alignment: .4);
      await tester.pump();
      await tester.tap(item);
    }
    await _settle(tester, settle);
  }

  /// Closes the ticket sheet over the results (its Close button). Nothing
  /// happens when no sheet is open.
  Future<void> closeTicket(WidgetTester tester, {bool settle = true}) async {
    final close = find.byTooltip('Close');
    if (close.evaluate().isEmpty) return;
    await tester.tap(close);
    await _settle(tester, settle);
  }

  /// Goes back from the results to the ticket on Home (the platform's
  /// Back), keeping the search as it was. Nothing happens when the ticket is
  /// already on screen.
  Future<void> backToTicket(WidgetTester tester) async {
    if (ticketShown(tester)) return;
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  /// Runs a search from the ticket, opening it first from the results when
  /// needed, and settles.
  Future<void> search(WidgetTester tester) async {
    await openTicket(tester, settle: false);
    final action = find.text(searchLabel);
    await Scrollable.ensureVisible(tester.element(action), alignment: .55);
    await tester.pump();
    await tester.tap(action);
    await tester.pumpAndSettle();
  }

  static Future<void> _settle(WidgetTester tester, bool settle) async {
    if (settle) {
      await tester.pumpAndSettle();
      return;
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
}
