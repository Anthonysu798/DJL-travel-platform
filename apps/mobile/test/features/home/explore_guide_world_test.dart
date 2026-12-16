// Explore's guide beyond the first screen: the loading skeletons at phone
// and large text sizes, a guide that fails and its Retry, the "around the
// world" sections by region with their cards and the guide credits in a
// place's detail, and a saved filter restored as removable chips.
import 'dart:async';
import 'dart:convert';

import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';

const _regions = ['Asia', 'Europe'];

Map<String, dynamic> _entry(int i, {bool credited = false}) => {
  'id': 'place-$i',
  'name': 'Place $i',
  'country': 'Country $i',
  'region': _regions[i % 2],
  'airport': 'A${String.fromCharCode(65 + i)}C',
  'nights': 4,
  'moods': ['Cities'],
  'gateway': false,
  'plan': 'A plan for place $i.',
  'idea': 'An idea for place $i.',
  'photo': '',
  'thumbnail': '',
  'source': credited ? 'Synthetic source' : '',
  'credit': credited ? 'Synthetic credit' : '',
  'terms': credited ? 'Synthetic terms' : '',
  'license': credited ? 'CC0' : '',
  'updated': '2026-12-01',
  'bundled': true,
};

Map<String, dynamic> _guide() => {
  'revision': 'world',
  'total': 12,
  'nextCursor': null,
  'items': [for (var i = 0; i < 12; i++) _entry(i, credited: i == 11)],
};

void main() {
  late FakeTransport t;
  late AppServices services;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  tearDown(() => SharedPreferencesAsyncPlatform.instance = null);

  Future<void> pump(
    WidgetTester tester, {
    required FutureOr<Map<String, dynamic>> Function() guide,
    Size size = const Size(430, 3000),
    double textScale = 1,
    bool settle = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    t = FakeTransport();
    final session = await testSession(transport: t);
    t.on('GET', '/v1/discovery/guide', (_) => guide());
    services = testServices(session);
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Scaffold(body: ExplorePage(services: services)),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }

  for (final (size, scale) in [
    (const Size(375, 667), 1.0),
    (const Size(430, 932), 1.0),
    (const Size(430, 932), 2.0),
    (const Size(900, 600), 1.0),
  ]) {
    testWidgets('while the guide loads, skeletons hold its place at '
        '${size.width}x${size.height} x$scale', (tester) async {
      final pending = Completer<Map<String, dynamic>>();
      await pump(
        tester,
        guide: () => pending.future,
        size: size,
        textScale: scale,
        settle: false,
      );
      expect(find.byKey(const ValueKey('guide-loading')), findsOneWidget);
      expect(find.bySemanticsLabel('Loading destinations'), findsWidgets);
      pending.complete(_guide());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('guide-loading')), findsNothing);
    });
  }

  testWidgets('a guide that fails says so, and Retry loads it', (tester) async {
    var fail = true;
    await pump(
      tester,
      guide: () => fail ? throw StateError('offline') : _guide(),
    );
    expect(find.text('Could not refresh places'), findsOneWidget);
    fail = false;
    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Could not refresh places'),
          matching: find.byType(ListTile),
        ),
        matching: find.text('Retry'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not refresh places'), findsNothing);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('places beyond the longer trips are grouped by region, and '
        'a place shows its guide credits (x$scale)', (tester) async {
      await pump(tester, guide: _guide, textScale: scale);
      final last = find.text('Place 11');
      await tester.scrollUntilVisible(
        last,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Asia'), findsWidgets);
      expect(find.text('Europe'), findsWidgets);
      // The first place of a region, and every place at large text, is
      // shown in full with its idea.
      expect(
        find.text('An idea for place 11.'),
        scale > 1 ? findsWidgets : findsNothing,
      );

      await tester.tap(last.first);
      await tester.pumpAndSettle();
      final about = find.text('About this guide');
      await tester.scrollUntilVisible(
        about,
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(about);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Synthetic credit', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('CC0 · WebP', findRichText: true),
        findsOneWidget,
      );
    });
  }

  testWidgets('a saved filter comes back as chips that each clear one '
      'choice, and Reset clears them all', (tester) async {
    final probe = await testSession();
    final key = 'guide.filters.${probe.api.origin}';
    await SharedPreferencesAsync().setString(
      key,
      jsonEncode({
        'origin': 'YVR',
        'mood': 'Cities',
        'scope': 'Abroad',
        'region': 'Europe',
        'window': 'Next month',
        'nights': 4,
        'currency': 'CAD',
        'budget': 500,
      }),
    );
    await pump(tester, guide: _guide);
    expect(find.bySemanticsLabel('Europe'), findsWidgets);
    expect(find.bySemanticsLabel('Abroad'), findsOneWidget);
    expect(find.bySemanticsLabel('Next month'), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('Test fare')), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Abroad'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Abroad'), findsNothing);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('Reset'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Test fare')), findsNothing);
  });
}
