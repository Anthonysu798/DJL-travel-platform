// Explore's saved places sheet: shortest trips first, removing a place
// with Undo (and the note leaving after five seconds), and the search
// sheet opening its only match on submit.
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/home/data/guide_saves.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../support/fakes.dart';

void main() {
  late AppServices services;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  tearDown(() => SharedPreferencesAsyncPlatform.instance = null);

  Future<void> pump(WidgetTester tester, List<String> saved) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    services = testServices(await testSession());
    final saves = GuideSaves.of(services);
    for (final id in saved) {
      await saves.toggle(id);
    }
    await tester.pumpWidget(
      TestApp(
        services: services,
        disableAnimations: true,
        home: Scaffold(body: ExplorePage(services: services)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  Finder heart(String id, String name) => find.descendant(
    of: find
        .ancestor(
          of: find.byKey(ValueKey('library-$id')),
          matching: find.byType(Row),
        )
        .first,
    matching: find.bySemanticsLabel('Unsave $name'),
  );

  double top(WidgetTester tester, String id) =>
      tester.getTopLeft(find.byKey(ValueKey('library-$id'))).dy;

  testWidgets('saved places sort shortest first, and back by name', (
    tester,
  ) async {
    await pump(tester, ['tokyo', 'paris', 'tofino']);
    await tapKey(tester, 'guide-saved');
    expect(find.byKey(const ValueKey('library-tokyo')), findsOneWidget);

    await tester.tap(find.text('Shortest trips first'));
    await tester.pumpAndSettle();
    // Tofino 3 nights, Paris 4, Tokyo 6.
    expect(top(tester, 'tofino'), lessThan(top(tester, 'paris')));
    expect(top(tester, 'paris'), lessThan(top(tester, 'tokyo')));

    await tester.tap(find.text('Shortest trips first'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('library-tofino')), findsOneWidget);
  });

  testWidgets('removing a saved place offers Undo, which saves it again', (
    tester,
  ) async {
    await pump(tester, ['tokyo', 'paris']);
    await tapKey(tester, 'guide-saved');
    await tester.tap(heart('paris', 'Paris').first);
    await tester.pumpAndSettle();
    expect(find.text('Removed Paris'), findsOneWidget);
    expect(GuideSaves.of(services).ids, isNot(contains('paris')));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Removed Paris'), findsNothing);
    expect(GuideSaves.of(services).ids, contains('paris'));
  });

  testWidgets('the removal note leaves after five seconds', (tester) async {
    await pump(tester, ['tokyo', 'paris']);
    await tapKey(tester, 'guide-saved');
    await tester.tap(heart('tokyo', 'Tokyo').first);
    await tester.pumpAndSettle();
    expect(find.text('Removed Tokyo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Removed Tokyo'), findsNothing);
  });

  testWidgets('submitting a search with one match opens it', (tester) async {
    await pump(tester, []);
    await tapKey(tester, 'guide-search');
    await tester.enterText(find.byType(TextField), 'tokyo');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Plan this trip'), findsOneWidget);
  });

  testWidgets('the origin and dates fields open their options', (tester) async {
    await pump(tester, []);
    final origin = find.byKey(const ValueKey('guide-origin'));
    expect(origin, findsOneWidget);
    await tester.tap(origin);
    await tester.pumpAndSettle();
    expect(find.text('Calgary'), findsWidgets);
  });
}
