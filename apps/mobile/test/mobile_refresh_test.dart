import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:djl_travel/features/account/presentation/pages/profile_editor.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';

import 'support/fake_transport.dart';
import 'support/fakes.dart';
import 'support/guide_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('greetings follow the local boundaries', () {
    expect([4, 5, 11, 12, 16, 17, 21, 22].map(greetingAt), [
      'Good night',
      'Good morning',
      'Good morning',
      'Good afternoon',
      'Good afternoon',
      'Good evening',
      'Good evening',
      'Good night',
    ]);
  });
  test('identity saves notify only their owner', () async {
    final session = await testSession(signedInAs: 'traveler_A');
    final first = LocalProfile.of(session);
    await first.save({'name': 'Jamie Lee', 'avatar': 'bag.webp'});
    expect(LocalProfile.of(session).displayName, 'Jamie Lee');
    session.alias = 'traveler_B';
    session.generation++;
    expect(first.displayName, isEmpty);
    expect(LocalProfile.of(session).avatar, avatars.first);
    expect(LocalProfile.of(session).displayName, isEmpty);
  });
  for (final ms in [0, 500, 2000, 5000]) {
    testWidgets('guide replaces loading structure after ${ms}ms', (t) async {
      final fake = FakeTransport();
      final services = testServices(await testSession(transport: fake));
      final pending = Completer<Map<String, dynamic>>();
      fake.on('GET', '/v1/discovery/guide', (_) => pending.future);
      await t.pumpWidget(
        TestApp(
          services: services,
          disableAnimations: ms == 500,
          home: Scaffold(body: ExplorePage(services: services)),
        ),
      );
      await t.pump();
      await t.pump(Duration(milliseconds: ms));
      expect(find.byKey(const ValueKey('guide-loading')), findsOneWidget);
      final h = t.getSize(find.byKey(const ValueKey('guide-loading'))).height;
      pending.complete(guideFixture);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('guide-loading')), findsNothing);
      expect(t.getSize(find.byKey(const ValueKey('guide-pages'))).height, h);
    });
  }
}
