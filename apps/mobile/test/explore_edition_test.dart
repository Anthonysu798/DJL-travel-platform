import 'dart:async';
import 'support/fake_transport.dart';
import 'support/guide_fixture.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/fakes.dart';
import 'goldens/harness.dart' show loadBrandFonts;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadBrandFonts);
  for (final (w, h) in [(320, 568), (375, 667), (375, 812), (390, 844)]) {
    testWidgets(
      'compact feature keeps the next collection accessible at $w x $h',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(w.toDouble(), h.toDouble());
        addTearDown(t.view.reset);
        final transport = FakeTransport();
        final services = testServices(await testSession(transport: transport));
        final pending = Completer<Map<String, dynamic>>();
        transport.on('GET', '/v1/discovery/guide', (_) => pending.future);
        await t.pumpWidget(
          TestApp(
            services: services,
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  size: t.view.physicalSize,
                  padding: EdgeInsets.only(top: h > 700 ? 48 : 20, bottom: 56),
                ),
                child: ExplorePage(services: services),
              ),
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 500));
        final placeholder = t.getRect(
          find.byKey(const ValueKey('guide-loading')),
        );
        pending.complete(guideFixture);
        await t.pumpAndSettle();
        final hero = t.getRect(find.byKey(const ValueKey('guide-pages')));
        expect(placeholder.height, hero.height);
        expect(placeholder.top, hero.top);
        if (w == 390) {
          expect(hero.height, closeTo(304.2, 1));
        } else {
          expect(hero.height, lessThanOrEqualTo(w * .48));
          final next = t.getRect(find.byKey(const ValueKey('weekend-next')));
          expect(next.bottom, lessThanOrEqualTo(h - 56));
          if (w == 375) {
            final photos = t.getRect(
              find.byKey(const ValueKey('weekend-pages')),
            );
            expect(photos.top, lessThanOrEqualTo(h - 56 - 64));
          }
        }
        final ticket = t.getRect(
          find.byKey(const ValueKey('guide-surprise')).first,
        );
        final title = t.getRect(find.text('Banff').first);
        expect(ticket.bottom, lessThanOrEqualTo(title.top));
        expect(ticket.height, greaterThanOrEqualTo(48));
        expect(find.text('Banff').first.hitTestable(), findsOneWidget);
        await t.drag(
          find.byKey(const ValueKey('guide-pages')),
          Offset(-w * .75, 0),
        );
        await t.pumpAndSettle();
        expect(find.text('Tokyo').first.hitTestable(), findsOneWidget);
        expect(t.getRect(find.byKey(const ValueKey('guide-pages'))), hero);
      },
    );
  }
  testWidgets(
    'feature controls switch the caption, stay within the current mood and open the surprise preview',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(375, 667);
      addTearDown(t.view.reset);
      final services = testServices(await testSession());
      await t.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(body: ExplorePage(services: services)),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String key) async {
        await t.tap(find.byKey(ValueKey(key)).hitTestable());
        await t.pumpAndSettle();
      }

      await tap('feature-jump-1');
      expect(find.text('Tokyo'), findsWidgets);
      expect(
        find.text('Market breakfasts and neon nights in Shinjuku.'),
        findsOneWidget,
      );
      await tap('mood-1');
      await tap('guide-surprise');
      final sheet = find.byType(BottomSheet);
      expect(sheet, findsOneWidget);
      final places = find.descendant(
        of: sheet,
        matching: find.byWidgetPredicate(
          (w) => w is Text && ['Banff', 'Whistler'].contains(w.data),
        ),
      );
      expect(places, findsOneWidget);
      final first = t.widget<Text>(places).data;
      final again = find.text('Show another place');
      await t.ensureVisible(again);
      await t.pumpAndSettle();
      await t.tap(again.hitTestable());
      await t.pumpAndSettle();
      expect(t.widget<Text>(places).data, isNot(first));
    },
  );
  for (final locale in languageNames.keys) {
    for (final (w, h, scale) in [
      (320, 568, 2.0),
      (375, 667, 1.0),
      (440, 956, 1.3),
      (844, 390, 1.0),
      (412, 915, 2.0),
    ]) {
      testWidgets('Explore reading and touch targets $locale $w at $scale', (
        t,
      ) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(w.toDouble(), h.toDouble());
        addTearDown(t.view.reset);
        await t.runAsync(() => delegates.first.load(locale));
        final services = testServices(await testSession());
        await t.pumpWidget(
          AppScope(
            services: services,
            child: MaterialApp(
              locale: locale,
              localizationsDelegates: delegates,
              supportedLocales: languageNames.keys,
              theme: TravelTheme.light(),
              builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(
                  textScaler: TextScaler.linear(scale),
                  padding: const EdgeInsets.only(top: 20, bottom: 56),
                  disableAnimations: true,
                ),
                child: child!,
              ),
              home: Scaffold(body: ExplorePage(services: services)),
            ),
          ),
        );
        await t.pumpAndSettle();
        Finder key(String k) => find.byKey(ValueKey(k));
        for (final k in [
          'guide-search',
          'guide-saved',
          'guide-filters',
          'guide-origin',
          'guide-dates',
          'guide-surprise',
          'feature-jump-0',
          for (int i = 0; i < 5; i++) 'mood-$i',
        ]) {
          final size = t.getSize(key(k).first);
          expect(size.shortestSide, greaterThanOrEqualTo(48), reason: k);
        }
        final context = t.element(find.byType(ExplorePage));
        expect(Localizations.localeOf(context), locale);
        // Travelers must be able to switch back after trying another locale.
        const english = {
          'en': 'English',
          'fr': 'Anglais',
          'es': 'Inglés',
          'zh-Hans': '英语',
          'zh-Hant': '英語',
        };
        expect(trCopy(context, 'English'), english[locale.toLanguageTag()]);
        final label = t.widget<Text>(
          find.descendant(of: key('mood-1'), matching: find.byType(Text)).first,
        );
        expect(label.style!.fontSize, greaterThanOrEqualTo(14));
        expect(label.data, trCopy(context, 'Mountains'));
        await t.ensureVisible(key('mood-4'));
        await t.pumpAndSettle();
        await t.tap(key('mood-4').hitTestable());
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final feed = t.state<ScrollableState>(find.byType(Scrollable).first);
        feed.position.jumpTo(0);
        await t.pumpAndSettle();
        await t.tap(key('guide-filters').hitTestable());
        await t.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }
}
