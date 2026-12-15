import 'support/guide_fixture.dart';
import 'dart:math';
import 'package:djl_travel/features/home/data/explore_guide.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/fakes.dart';

void main() {
  test(
    'origin, scope, trip length and mood intersect without inventing fares',
    () {
      final f = GuideFilter();
      expect(f.matches(places.byId('toronto')), isFalse);
      f.mood = 'Mountains';
      f.scope = 'Canada';
      expect(
        places.where(f.matches).map((e) => e.id),
        unorderedEquals(['banff', 'whistler']),
      );
      f.nights = 2;
      expect(places.where(f.matches), isEmpty);
      f.reset();
      expect(f.mood, 'All');
      expect(f.origin, 'YYZ');
      f.budget = 500;
      expect(f.results({}, {}, places), isEmpty);
    },
  );
  test('no repeated surprise until the eligible pool is exhausted', () {
    final draw = GuideDraw(Random(3));
    final pool = places.take(4).toList();
    expect(List.generate(4, (_) => draw.next(pool)).toSet().length, 4);
    expect(pool, contains(draw.next(pool)));
  });
  for (final size in [
    const Size(320, 568),
    const Size(375, 667),
    const Size(390, 844),
    const Size(393, 852),
    const Size(430, 932),
    const Size(360, 800),
    const Size(412, 915),
    const Size(820, 1180),
  ]) {
    testWidgets('guide and filters $size', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final services = testServices(await testSession());
      await t.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(body: ExplorePage(services: services)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Find a flight'), findsNothing);
      expect(find.text('Banff').first.hitTestable(), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('guide-filters')));
      await t.pumpAndSettle();
      expect(find.text('Travel filters'), findsOneWidget);
      await t.tap(find.byTooltip("Close").first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
