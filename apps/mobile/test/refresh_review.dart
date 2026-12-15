// Explicit rendering run with a controlled public guide transport.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/fakes.dart';
import 'support/fake_transport.dart';
import 'support/guide_fixture.dart';
import 'features/trips/trip_fixtures.dart';
import 'goldens/harness.dart' show loadBrandFonts, precache;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadBrandFonts);
  testWidgets(
    'record the real loading layout and loaded guide, then history and empty trips',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      final transport = FakeTransport();
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      final request = Completer<Map<String, dynamic>>();
      transport.on('GET', '/v1/discovery/guide', (_) => request.future);
      final frame = GlobalKey();
      final services = testServices(session);
      Future<void> show(Widget screen) async {
        await t.pumpWidget(
          RepaintBoundary(
            key: frame,
            child: AppScope(
              services: services,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: TravelTheme.light(),
                home: Scaffold(body: SafeArea(child: screen)),
              ),
            ),
          ),
        );
        await t.pump();
      }

      Future<void> capture(String file) async {
        await t.runAsync(() async {
          final surface =
              frame.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await surface.toImage(pixelRatio: 1.5);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final out = File('../../artifacts/local/refresh/renders/$file.png');
          out.parent.createSync(recursive: true);
          out.writeAsBytesSync(data!.buffer.asUint8List());
        });
      }

      await show(ExplorePage(services: services));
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
      for (int i = 0; i < 72; i++) {
        if (i == 48) request.complete(guideFixture);
        await t.pump(const Duration(microseconds: 41667));
        await capture('guide-${i.toString().padLeft(3, '0')}');
      }
      await t.pumpAndSettle();
      expect(find.text('Banff'), findsOneWidget);
      final held = Completer<TripPage>();
      final repo = FakeTripsRepository(onList: (_) => held.future);
      final loadedTrips = TripPage(
        items: [
          stayTrip(),
          fareTrip(),
          stayTrip(
            id: 'earlier',
            startDate: '2026-04-12',
            endDate: '2026-04-14',
          ),
        ],
        nextCursor: null,
      );
      await show(
        TripsPage(displayed: true, session: session, repository: repo),
      );
      await t.pump(const Duration(milliseconds: 500));
      await capture('trips-loading');
      held.complete(loadedTrips);
      await t.pumpAndSettle();
      await capture('upcoming');
      await t.tap(find.text('Past').first);
      await t.pumpAndSettle();
      await capture('past');
      await show(
        TripsPage(
          key: const ValueKey('empty'),
          displayed: true,
          session: session,
          repository: FakeTripsRepository(),
          onExplore: () {},
        ),
      );
      await precache(t, [
        const AssetImage('assets/images/home/journey-case.webp'),
      ]);
      await t.pumpAndSettle();
      await capture('empty');
    },
  );
}
