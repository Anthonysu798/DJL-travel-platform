// Device check for Android predictive Back (PM decision 105, finish review
// F1, motion review MF1): from hotel, fare and vehicle detail the gesture's
// preview reveals the results, its commit lands on them with the opened
// card in view, and a cancelled gesture keeps the detail. It runs on an
// Android API 34+ emulator or device with predictive Back on; elsewhere
// (iOS, the host) every case is skipped:
//
//   flutter test integration_test/predictive_back_test.dart -d <android-id>
//
// The gesture's events are sent on the engine's own back-gesture channel,
// the same path the system's edge swipe takes into Flutter, over the
// in-memory synthetic backend, so the run is deterministic. It complements,
// and does not replace, the Computer Use capture of the real edge swipe.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/booking_journey.dart';
import '../test/support/drivers/hotel_search_driver.dart';
import '../test/support/finders.dart';
import '../test/support/fixtures.dart';

/// Only an Android target has the predictive Back gesture.
final bool _android = !kIsWeb && Platform.isAndroid;

Future<void> _gesture(
  WidgetTester tester,
  String method, [
  Map<String, Object?>? arguments,
]) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
  'flutter/backgesture',
  const StandardMethodCodec().encodeMethodCall(MethodCall(method, arguments)),
  (_) {},
);

Future<void> _holdBack(WidgetTester tester, double progress) async {
  await _gesture(tester, 'startBackGesture', {
    'touchOffset': [5.0, 500.0],
    'progress': 0.0,
    'swipeEdge': 0,
  });
  await tester.pump();
  await _gesture(tester, 'updateBackGestureProgress', {
    'touchOffset': [5.0 + 300 * progress, 500.0],
    'progress': progress,
    'swipeEdge': 0,
  });
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// One detail kind: how to reach its results, its card and landmarks.
typedef _Kind = ({
  String name,
  String ticket,
  String title,
  String card,
  Future<void> Function(WidgetTester tester) search,
});

final List<_Kind> _kinds = [
  (
    name: 'hotel detail',
    ticket: 'Search hotels',
    title: 'Hotel details',
    card: hotelOffer.title,
    search: (tester) async {
      await hotelSearch.enterDestination(tester, 'Belize');
      await _tap(tester, find.text('Search hotels'));
    },
  ),
  (
    name: 'fare detail',
    ticket: 'Search flights',
    title: 'Fare details',
    card: flightOffer.title,
    search: (tester) async {
      await _tap(tester, vertical('Flights'));
      await _tap(tester, find.text('Search flights'));
    },
  ),
  (
    name: 'vehicle detail',
    ticket: 'Search cars',
    title: 'Rental details',
    card: carOffer.title,
    search: (tester) async {
      await _tap(tester, vertical('Cars'));
      await _tap(tester, find.text('Search cars'));
    },
  ),
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final kind in _kinds) {
    testWidgets('predictive Back from ${kind.name}: the preview shows the '
        'results, the commit lands on them with the card in view', (
      tester,
    ) async {
      await launchJourneyApp(tester);
      await kind.search(tester);
      await _tap(tester, resultCard(kind.card));
      expect(find.text(kind.title), findsOneWidget);

      await _holdBack(tester, .6);
      expect(find.text(kind.ticket), findsNothing);
      await _gesture(tester, 'commitBackGesture');
      await tester.pumpAndSettle();

      expect(find.text(kind.title), findsNothing);
      expect(find.text(kind.ticket), findsNothing);
      final card = tester.getRect(resultCard(kind.card));
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(card.top, lessThan(screen.height));
      expect(card.bottom, greaterThan(0));
    }, skip: !_android);

    testWidgets('a cancelled predictive Back keeps ${kind.name} open', (
      tester,
    ) async {
      await launchJourneyApp(tester);
      await kind.search(tester);
      await _tap(tester, resultCard(kind.card));

      await _holdBack(tester, .5);
      await _gesture(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(find.text(kind.title), findsOneWidget);
    }, skip: !_android);
  }
}
