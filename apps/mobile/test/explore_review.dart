import 'support/guide_fixture.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'goldens/harness.dart' show loadBrandFonts, precache;
import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadBrandFonts);
  for (final (w, h, scale, locale) in [
    (320, 568, 1.0, 'en'),
    (390, 844, 1.0, 'en'),
    (375, 667, 1.0, 'en'),
    (393, 852, 1.0, 'en'),
    (412, 915, 1.0, 'en'),
    (430, 932, 1.0, 'en'),
    (820, 1180, 1.0, 'en'),
    (320, 568, 2.0, 'fr'),
    (360, 800, 1.3, 'es'),
  ]) {
    testWidgets('Explore review $w $h $locale', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(w.toDouble(), h.toDouble());
      addTearDown(t.view.reset);
      final services = testServices(await testSession());
      final frame = GlobalKey();
      final boards = HomeBoardsSource(browse: null);
      await t.pumpWidget(
        RepaintBoundary(
          key: frame,
          child: AppScope(
            services: services,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              localizationsDelegates: delegates,
              supportedLocales: languageNames.keys,
              locale: Locale(locale),
              theme: TravelTheme.light(),
              onGenerateRoute: AppRouter.onGenerateRoute,
              builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(
                  textScaler: TextScaler.linear(scale),
                  padding: EdgeInsets.only(top: w >= 390 ? 54 : 20, bottom: 70),
                ),
                child: child!,
              ),
              home: Scaffold(
                body: ExplorePage(services: services, boards: boards),
              ),
            ),
          ),
        ),
      );
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await t.pumpAndSettle();
      await precache(t, [
        const ResizeImage(
          AssetImage('assets/images/home/guide-souvenirs.webp'),
          width: 800,
        ),
        const ResizeImage(
          AssetImage('assets/images/home/profile-globe.webp'),
          width: 160,
        ),
        for (final p in places) ResizeImage(AssetImage(p.photo), width: 960),
        for (final p in places) AssetImage(p.photo),
      ]);
      Future<void> capture(String name) async {
        if (name == 'loading') {
          await t.pump(const Duration(milliseconds: 80));
        } else {
          await t.pumpAndSettle();
        }
        await t.runAsync(() async {
          final image =
              await (frame.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1.5);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final file = File(
            '../../artifacts/local/explore-review/$name-$w-$locale.png',
          );
          file.parent.createSync(recursive: true);
          file.writeAsBytesSync(data!.buffer.asUint8List());
        });
      }

      await capture('root');
      final scroll = t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      for (final (key, name) in [
        ('weekend-next', 'weekends'),
        ('long-vancouver', 'longer'),
      ]) {
        final button = find.byKey(ValueKey(key));
        await t.scrollUntilVisible(
          button,
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        scroll.jumpTo(
          (scroll.pixels +
                  t.getTopLeft(button).dy -
                  (name == 'weekends' ? 62 : 102))
              .clamp(0.0, scroll.maxScrollExtent),
        );
        await capture(name);
      }
      scroll.jumpTo(0);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('guide-filters')));
      await capture('filters');
      if (w == 390) {
        await t.tap(find.byTooltip('Close').first);
        await t.pumpAndSettle();
        boards.fares.phase = BoardsPhase.loading;
        await t.tap(find.byKey(const ValueKey('guide-filters')).first);
        await t.pump();
        await t.pump(const Duration(milliseconds: 450));
        await capture('loading');
        await t.tap(find.byTooltip('Close').first);
        await t.pumpAndSettle();
      }
    });
  }
}
