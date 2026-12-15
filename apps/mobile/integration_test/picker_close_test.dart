// Device check for finish review NF1: closing a picker route never freezes
// the app. Twice on the iOS simulator the app froze for good after a picker
// closed (the cars Pick-up location picker after text sizes were cycled
// earlier in the session; the Arrival airport picker at AX5, whose Cancel
// was ignored before a row froze it). A swipe that reached the sheet while
// it closed stopped its closing animation: the sheet stayed, popped but
// never removed, and the next choice on it popped Home from under it.
//
// It needs a running target and does not run under plain `flutter test`:
//
//   flutter test integration_test/picker_close_test.dart -d <device-id>
//
// The app runs the real router, routes and pickers against the in-memory
// synthetic backend (no network), changes the text size mid-session (100%,
// AX2 1.94, AX5 3.1, Android 200%), opens and closes the airport and
// counter pickers through Cancel, a row, Cancel then a swipe on the closing
// sheet, and a second tap while one closes, and after each close checks
// that the next frame answers: the picker has gone, Home is the screen
// on top and another control works.
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/features/cars/presentation/pages/counter_picker_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/airport_picker_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/booking_journey.dart';
import '../test/support/finders.dart';

/// The text sizes the session cycles through, as the device's own settings.
List<double> get _sizes =>
    defaultTargetPlatform == TargetPlatform.iOS ? [1.94, 3.1, 1] : [2, 1];

bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

/// The vertical page scroll of the screen on top.
Finder get _page => find
    .byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    )
    .hitTestable()
    .first;

/// Brings [target] into the unobscured area: below the status bar and above
/// the section bar.
Future<void> _reveal(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 160, scrollable: _page);
  await tester.pumpAndSettle();
  final view = tester.view;
  final size = view.physicalSize / view.devicePixelRatio;
  final top = view.padding.top / view.devicePixelRatio + 16;
  final bottom =
      size.height - view.padding.bottom / view.devicePixelRatio - 120;
  for (var i = 0; i < 12; i++) {
    final rect = tester.getRect(target);
    if (rect.top >= top && rect.bottom <= bottom) break;
    final step = rect.top < top ? 120.0 : -120.0;
    await tester.drag(_page, Offset(0, step));
    await tester.pumpAndSettle();
  }
}

Future<void> _setTextSize(WidgetTester tester, double scale) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  await tester.pumpAndSettle();
}

/// Scrolls the list of [picker] until [row] is on screen.
Future<void> _revealIn(WidgetTester tester, Type picker, Finder row) async {
  await tester.scrollUntilVisible(
    row,
    160,
    scrollable: find
        .descendant(
          of: find.byType(picker),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

/// The picker's Cancel (iOS) or Close (Android).
Finder _cancel(Type picker) => find.descendant(
  of: find.byType(picker),
  matching: _ios ? find.text('Cancel') : find.byTooltip('Close'),
);

Finder _airport(String code) => find.descendant(
  of: find.byType(AirportPickerPage),
  matching: find.text(code),
);

Finder _counter(String code) => find.descendant(
  of: find.byType(CounterPickerPage),
  matching: find.byWidgetPredicate(
    (widget) => widget is CounterRow && widget.counter.code == code,
  ),
);

/// A swipe on the sheet while it closes, as a reader reaching for the list
/// does right after Cancel.
Future<void> _swipeWhileClosing(WidgetTester tester) async {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  final finger = await tester.startGesture(
    Offset(size.width / 2, size.height * .6),
  );
  for (var i = 0; i < 20; i++) {
    await finger.moveBy(const Offset(0, -24));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await finger.up();
}

/// After a picker closed: no exception, the picker has gone, the app's
/// first screen is on top, and the next tap is answered.
Future<void> _expectAnswering(WidgetTester tester, Type picker) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(find.byType(picker), findsNothing, reason: '$picker has gone');
  final shell = ModalRoute.of(tester.element(find.byType(HomeShell)))!;
  expect(shell.isCurrent, isTrue, reason: 'Home is the screen on top');
  await tester.tap(tab('My Trips'));
  await tester.pumpAndSettle();
  expect(find.text('My Trips').hitTestable(), findsWidgets);
  await tester.tap(tab('Home'));
  await tester.pumpAndSettle();
}

/// Opens the picker of the ticket cell whose words start with [label].
Future<void> _openFrom(WidgetTester tester, String label) async {
  await _reveal(tester, cell(label));
  await tester.tap(cell(label));
  await tester.pumpAndSettle();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the airport pickers close once and the app keeps answering, '
      'with the text size changed mid-session', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launchJourneyApp(tester);
    for (final size in _sizes) {
      await _setTextSize(tester, size);
    }
    await tester.tap(vertical('Flights'));
    await tester.pumpAndSettle();
    for (final size in _sizes) {
      await _setTextSize(tester, size);
      // Cancel, then a second Cancel while it closes.
      await _openFrom(tester, 'From · ');
      expect(find.byType(AirportPickerPage), findsOneWidget);
      await tester.tap(_cancel(AirportPickerPage));
      await tester.tap(_cancel(AirportPickerPage), warnIfMissed: false);
      await _expectAnswering(tester, AirportPickerPage);

      // Cancel, then a swipe on the closing sheet (the NF1 freeze).
      await _openFrom(tester, 'From · ');
      await tester.tap(_cancel(AirportPickerPage));
      await tester.pump(const Duration(milliseconds: 80));
      await _swipeWhileClosing(tester);
      await _expectAnswering(tester, AirportPickerPage);

      // A choice, with the text size changing as it closes; the arrival
      // picker follows when the arrival is empty, and Cancel then a row
      // closes it with nothing.
      await _openFrom(tester, 'From · ');
      await _revealIn(tester, AirportPickerPage, _airport('YYZ'));
      await tester.tap(_airport('YYZ').first);
      tester.platformDispatcher.textScaleFactorTestValue = 1;
      await tester.pump(const Duration(milliseconds: 60));
      tester.platformDispatcher.textScaleFactorTestValue = size;
      await tester.pumpAndSettle();
      if (find.byType(AirportPickerPage).evaluate().isNotEmpty) {
        await tester.tap(_cancel(AirportPickerPage));
        await tester.tap(_airport('JFK').first, warnIfMissed: false);
      }
      await _expectAnswering(tester, AirportPickerPage);
      expect(cell('YYZ'), findsWidgets);
    }
  });

  testWidgets('the counter picker closes once and the app keeps answering, '
      'with the text size changed mid-session', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launchJourneyApp(tester);
    for (final size in _sizes) {
      await _setTextSize(tester, size);
    }
    await tester.tap(vertical('Cars'));
    await tester.pumpAndSettle();
    for (final size in _sizes) {
      await _setTextSize(tester, size);
      // The compact date field also begins with "Pick-up · ". Match only
      // the counter's own caption, leaving the date editor untouched.
      await _openFrom(tester, 'Pick-up');
      expect(find.byType(CounterPickerPage), findsOneWidget);
      await tester.tap(_cancel(CounterPickerPage));
      await tester.pump(const Duration(milliseconds: 80));
      await _swipeWhileClosing(tester);
      await _expectAnswering(tester, CounterPickerPage);

      await _openFrom(tester, 'Pick-up');
      await _revealIn(tester, CounterPickerPage, _counter('YYZ'));
      final second = _counter('YVR');
      await tester.tap(_counter('YYZ').first);
      // A second choice while it closes changes nothing.
      if (second.evaluate().isNotEmpty) {
        await tester.tap(second.first, warnIfMissed: false);
      }
      await _expectAnswering(tester, CounterPickerPage);
      expect(cell('YYZ'), findsWidgets);
    }
  });
}
