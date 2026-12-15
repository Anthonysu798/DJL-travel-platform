import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/sign_in_driver.dart';
import '../../support/fakes.dart';

Future<RecentSearches> _pumpGuest(
  WidgetTester tester,
  TargetPlatform platform, {
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.reset);
  final session = await testSession();
  final services = AppServices.live(
    session,
    clock: () => DateTime(2027, 1, 7),
    showEnvironmentBadge: true,
  );
  addTearDown(services.recentSearches!.dispose);
  await tester.pumpWidget(
    TestApp(
      services: services,
      platform: platform,
      disableAnimations: true,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale), boldText: true),
          child: Scaffold(
            body: AccountPage(session: session, repository: services.account),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return services.recentSearches!;
}

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('Guest Account has labeled, tappable actions on $platform', (
      tester,
    ) async {
      await _pumpGuest(tester, platform);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(
        tester,
        meetsGuideline(
          platform == TargetPlatform.iOS
              ? iOSTapTargetGuideline
              : androidTapTargetGuideline,
        ),
      );
      for (final create in [false, true]) {
        await openSignIn(tester, createAccount: create);
        expect(signInPrimary(createAccount: create), findsOneWidget);
        await closeSignIn(tester);
      }
      expect(find.byKey(signInOpenKey), findsOneWidget);
    });

    testWidgets('Guest can reach every Account action at 200% on $platform', (
      tester,
    ) async {
      await _pumpGuest(tester, platform, scale: 2);
      for (final label in [
        'Sign in',
        'Create account',
        'Language',
        'Recent searches',
        'Help with a booking',
        'Local demo',
      ]) {
        final target = find.text(label);
        await tester.scrollUntilVisible(target, 140);
        await tester.pumpAndSettle();
        expect(target.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('Guests can open Language and remove a local search', (
    tester,
  ) async {
    final searches = await _pumpGuest(tester, TargetPlatform.iOS);
    await searches.add(
      RecentSearch(
        vertical: 'hotel',
        place: 'Toronto',
        start: DateTime(2027, 2, 6),
      ),
    );
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(find.text('Français'), findsOneWidget);
    Navigator.of(tester.element(find.text('Français'))).pop();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Recent searches'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recent searches'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove Toronto'));
    await tester.pumpAndSettle();
    expect(searches.entries, isEmpty);
    expect(find.text('Your recent searches will appear here.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(signInOpenKey), -170);
    await tester.pumpAndSettle();
    expect(find.byKey(signInOpenKey), findsOneWidget);
  });
}
