import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:djl_travel/app/welcome.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/i18n.dart';
import 'goldens/harness.dart' show loadBrandFonts;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadBrandFonts);
  for (final locale in languageNames.keys) {
    for (final size in [const Size(375, 667), const Size(320, 568)]) {
      testWidgets(
        'large type tour in ${locale.toLanguageTag()} at ${size.width}',
        (t) async {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          // SE Accessibility Extra Large exceeds the 200% linear case.
          t.platformDispatcher.textScaleFactorTestValue = size.width > 320
              ? 2.2
              : 2;
          addTearDown(t.view.reset);
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          final copy = await t.runAsync(
            () async => await delegates.first.load(locale) as TravelCopy,
          );
          String? result;
          await t.pumpWidget(
            MaterialApp(
              locale: locale,
              supportedLocales: languageNames.keys,
              localizationsDelegates: delegates,
              theme: travelAppTheme(),
              home: Padding(
                padding: EdgeInsets.only(top: size.width > 320 ? 94 : 124),
                child: WelcomeTour(onFinish: (choice) => result = choice),
              ),
            ),
          );
          await t.pumpAndSettle();
          for (final message in [
            'Browse by mood or let Surprise me pick a destination.',
            'Choose dates, compare flights and find a stay or rental car.',
            'Open your reservations, receipts and refund updates in My Trips.',
          ]) {
            final caption = find.text(copy!.text(message));
            final page = t.getRect(find.byType(PageView));
            if (size.width > 320 && message.startsWith('Browse')) {
              expect(
                t.getRect(caption).bottom,
                lessThanOrEqualTo(page.bottom + 1),
                reason: 'Do not slice the end of the introduction above Next.',
              );
            }
            await t.ensureVisible(caption);
            await t.pumpAndSettle();
            expect(
              t.getRect(caption).bottom,
              lessThanOrEqualTo(page.bottom + 1),
            );
            final action = message.startsWith('Open')
                ? 'Continue as guest'
                : 'Next';
            final next = find.text(copy.text(action));
            expect(next.hitTestable(), findsOneWidget);
            await t.tap(next);
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
          }
          expect(result, 'guest');
        },
      );
    }
  }

  testWidgets('tour moves back and completes as a guest without auth', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    String? result;
    await t.pumpWidget(
      MaterialApp(home: WelcomeTour(onFinish: (s) => result = s)),
    );
    await t.pumpAndSettle();
    Future<void> tap(String text) async {
      await t.ensureVisible(find.text(text));
      await t.tap(find.text(text));
      await t.pumpAndSettle();
    }

    await tap('Next');
    await tap('Back');
    await tap('Next');
    await tap('Next');
    await tap('Continue as guest');
    expect(result, 'guest');
  });
  test('existing device and deep links skip onboarding', () {
    expect(
      showWelcome(
        fresh: false,
        started: false,
        done: false,
        guest: true,
        deep: false,
      ),
      false,
    );
    expect(
      showWelcome(
        fresh: true,
        started: false,
        done: false,
        guest: true,
        deep: true,
      ),
      false,
    );
    expect(
      showWelcome(
        fresh: false,
        started: true,
        done: false,
        guest: true,
        deep: false,
      ),
      true,
    );
    expect(
      showWelcome(
        fresh: true,
        started: false,
        done: false,
        guest: false,
        deep: false,
      ),
      false,
    );
  });
}
