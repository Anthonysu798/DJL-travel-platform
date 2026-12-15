// Run explicitly to exercise the trip states and capture the Flutter surfaces.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/fakes.dart';
import 'features/trips/trip_fixtures.dart';
import 'goldens/harness.dart' show loadBrandFonts, precache;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadBrandFonts);
  for (final (w, h, scale, tag) in [
    (375, 667, 1.0, 'en'),
    (320, 568, 1.0, 'en'),
    (440, 956, 1.0, 'en'),
    (320, 568, 2.0, 'fr'),
    (360, 800, 1.3, 'es'),
    (390, 844, 1.0, 'zh-Hans'),
    (412, 915, 1.5, 'zh-Hant'),
    (820, 1180, 1.0, 'en'),
  ]) {
    for (final state in ['guest', 'empty', 'booked']) {
      testWidgets('My Trips $state $w $tag $scale', (t) async {
        final locale = languageNames.keys.firstWhere(
          (l) => l.toLanguageTag() == tag,
        );
        await t.runAsync(() => delegates.first.load(locale));
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(w.toDouble(), h.toDouble());
        addTearDown(t.view.reset);
        final repo = FakeTripsRepository(
          onList: (_) async => TripPage(
            items: state == 'booked' ? ledgerTrips() : [],
            nextCursor: null,
          ),
        );
        final session = await testSession(
          signedInAs: state == 'guest' ? null : 'traveler_A',
        );
        final services = testServices(session, trips: repo);
        final frame = GlobalKey();
        await t.pumpWidget(
          RepaintBoundary(
            key: frame,
            child: AppScope(
              services: services,
              child: MaterialApp(
                locale: locale,
                localizationsDelegates: delegates,
                supportedLocales: languageNames.keys,
                debugShowCheckedModeBanner: false,
                theme: TravelTheme.light().copyWith(
                  platform: w == 360 || w == 412
                      ? TargetPlatform.android
                      : TargetPlatform.iOS,
                ),
                builder: (c, child) => MediaQuery(
                  data: MediaQuery.of(c).copyWith(
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: scale > 1,
                    padding: EdgeInsets.only(
                      top: w >= 390 ? 50 : 20,
                      bottom: w >= 390 ? 30 : 0,
                    ),
                  ),
                  child: child!,
                ),
                home: HomeShell(services: services),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final c = t.element(find.byType(Scaffold).first);
        final trips = trCopy(c, 'My Trips');
        await t.tap(find.text(trips).last);
        await t.pumpAndSettle();
        await precache(t, [
          for (final file in [
            'trips-riviera',
            'trip-actions',
            'journey-case',
            'passport',
            'wing-clouds',
          ])
            AssetImage('assets/images/home/$file.webp'),
          const AssetImage('assets/images/destinations/banff.webp'),
          const AssetImage('assets/images/destinations/toronto.webp'),
        ]);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        Future<void> capture(String name) async {
          if (tag.startsWith('zh')) return;
          await t.runAsync(() async {
            final boundary =
                frame.currentContext!.findRenderObject()
                    as RenderRepaintBoundary;
            final img = await boundary.toImage(pixelRatio: 1.5);
            final data = await img.toByteData(format: ui.ImageByteFormat.png);
            img.dispose();
            File(
              '../../artifacts/local/trips-review/$name-$w-$tag.png',
            ).writeAsBytesSync(data!.buffer.asUint8List());
          });
        }

        await capture(state);
        if (state == 'booked') {
          expect(find.text(trCopy(c, 'Tomorrow')), findsOneWidget);
          if (tag != 'en') expect(find.text('Tomorrow'), findsNothing);
        }
        if (state == 'guest' && w == 375) {
          final button = find.byKey(const ValueKey('trip-product-0'));
          final touch = await t.startGesture(t.getCenter(button));
          await t.pump();
          await t.pump(const Duration(milliseconds: 200));
          await capture('pressed');
          await touch.cancel();
          await t.pumpAndSettle();
          expect(find.text('Plan a trip'), findsOneWidget);
        }
        if (state == 'guest' && w == 375) {
          for (final label in [
            'Sign in',
            'Create account',
            'Find a flight',
            'Find a stay',
            'Rent a car',
            'Explore destinations',
          ]) {
            expect(
              find.text(label).hitTestable(),
              findsOneWidget,
              reason: label,
            );
          }
        }
        if (state == 'booked' && w == 375) {
          await t.tap(find.byTooltip('Booking type'));
          await t.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);
          await capture('type');
          await t.tap(find.text('Flights').last);
          await t.pumpAndSettle();
          expect(find.text('The Harbourfront'), findsNothing);
          expect(find.text('Synthetic Air 101'), findsOneWidget);
          await capture('flight');
          await t.tap(find.byTooltip('Itinerary'));
          await t.pumpAndSettle();
          final timeline = find.byType(BottomSheet);
          expect(
            find.descendant(
              of: timeline,
              matching: find.textContaining('The Harbourfront'),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: timeline,
              matching: find.textContaining('Synthetic Air 101'),
            ),
            findsWidgets,
          );
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();

          await t.tap(find.byTooltip('Booking type'));
          await t.pumpAndSettle();
          final sheet = find.byType(BottomSheet);
          await t.tap(
            find
                .descendant(of: sheet, matching: find.text('All'))
                .hitTestable(),
          );
          await t.pumpAndSettle();
          await t.tap(find.byTooltip('Search bookings'));
          await t.pumpAndSettle();
          await t.enterText(find.byType(TextField), 'Harbourfront');
          await t.pumpAndSettle();
          expect(find.text('The Harbourfront'), findsOneWidget);
          expect(find.text('Synthetic Air 101'), findsNothing);
          await capture('search');
          await t.enterText(find.byType(TextField), 'absent booking');
          await t.pumpAndSettle();
          expect(find.text('No matching bookings'), findsOneWidget);
          await t.tap(find.text('Reset filters').hitTestable());
          await t.pumpAndSettle();
          expect(find.text('The Harbourfront'), findsOneWidget);
          await t.tap(find.byTooltip('Itinerary'));
          await t.pumpAndSettle();
          expect(find.text('Itinerary'), findsOneWidget);
          await capture('timeline');
          final contents = find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Text),
          );
          final labels = t
              .widgetList<Text>(contents)
              .map((e) => e.data ?? '')
              .join(' ');
          expect(labels, contains('The Harbourfront'));
          expect(labels, contains('Coal Harbour Suites'));
          expect(
            labels.indexOf('The Harbourfront'),
            lessThan(labels.indexOf('Coal Harbour Suites')),
          );
        }
      });
    }
  }
}
