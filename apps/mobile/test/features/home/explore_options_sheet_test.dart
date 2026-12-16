// Explore's trip option sheets: Leaving from (a gateway, checked), When to
// go (a departure window with its date and a trip length, Reset), and
// Travel filters (a dated window explains the fare limit, a scope, Reset),
// each applied with Show places.
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../support/fakes.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  tearDown(() => SharedPreferencesAsyncPlatform.instance = null);

  Future<void> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 1400);
    addTearDown(tester.view.reset);
    final services = testServices(await testSession());
    await tester.pumpWidget(
      TestApp(
        services: services,
        disableAnimations: true,
        home: Scaffold(body: ExplorePage(services: services)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String key, String title) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    expect(find.text(title), findsWidgets);
  }

  Future<void> choose(WidgetTester tester, String label) async {
    final option = find.text(label).last;
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester) async {
    await tester.tap(find.textContaining(RegExp(r'^Show \d+ place')).last);
    await tester.pumpAndSettle();
  }

  testWidgets('Leaving from checks the chosen gateway and applies it', (
    tester,
  ) async {
    await pump(tester);
    await open(tester, 'guide-origin', 'Leaving from');
    await choose(tester, 'Calgary');
    final calgary = find.ancestor(
      of: find.text('Calgary').last,
      matching: find.byType(ListTile),
    );
    expect(tester.widget<ListTile>(calgary).selected, isTrue);
    await show(tester);
    expect(find.text('Leaving from'), findsNothing);
    expect(find.text('Calgary'), findsWidgets);
  });

  testWidgets('When to go shows the dated window and a length, and Reset '
      'goes back to anytime', (tester) async {
    await pump(tester);
    await open(tester, 'guide-dates', 'When to go');
    await choose(tester, 'Next month');
    expect(find.textContaining(RegExp(r'\d')), findsWidgets);
    await choose(tester, '4 nights');
    await tester.tap(find.text('Reset').last);
    await tester.pumpAndSettle();
    await choose(tester, 'Next weekend');
    await show(tester);
    expect(find.text('When to go'), findsNothing);
    expect(find.bySemanticsLabel('Next weekend'), findsWidgets);
  });

  testWidgets('Travel filters explain the fare limit for a dated window, '
      'take a scope, and Reset clears the draft', (tester) async {
    await pump(tester);
    await open(tester, 'guide-filters', 'Travel filters');
    await choose(tester, 'Next weekend');
    expect(
      find.text('Choose Anytime to compare dated test fares.'),
      findsOneWidget,
    );
    await choose(tester, 'Abroad');
    await choose(tester, '6 nights');
    await tester.tap(find.text('Reset').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Choose Anytime to compare dated test fares.'),
      findsNothing,
    );
    await choose(tester, 'Canada');
    await show(tester);
    expect(find.text('Travel filters'), findsNothing);
    expect(find.bySemanticsLabel('Canada'), findsWidgets);
  });
}
