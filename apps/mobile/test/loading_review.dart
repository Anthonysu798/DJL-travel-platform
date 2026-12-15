// Explicit visual review. Run with flutter test test/loading_review.dart.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'features/cars/car_catalog.dart';
import 'features/flights/flight_fixtures.dart';
import 'goldens/harness.dart' show loadBrandFonts;
import 'loading_geometry_test.dart' show homeData;
import 'support/drivers/hotel_search_driver.dart';
import 'support/fakes.dart';
import 'support/fake_transport.dart';
import 'support/fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadBrandFonts);
  for (final product in ['home', 'hotels', 'flights', 'cars']) {
    testWidgets('capture $product during and after a delayed response', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      final frame = GlobalKey();
      final pending = Completer<List<Offer>>();
      final home = Completer<Map<String, dynamic>>();
      final transport = FakeTransport()
        ..on('GET', '/v1/discovery/home', (_) => home.future);
      final session = await testSession(transport: transport);
      final services = product == 'home'
          ? AppServices.live(
              session,
              enableDiscovery: true,
              clock: () => DateTime(2027, 1, 7),
            )
          : testServices(
              session,
              hotels: FakeHotelsRepository((_) => pending.future),
              flights: FakeFlightsRepository((_) => pending.future),
              cars: FakeCarsRepository((_) => pending.future),
              today: carsNow,
            );
      if (services.discovery != null) {
        addTearDown(services.discovery!.dispose);
      }
      await t.pumpWidget(
        RepaintBoundary(
          key: frame,
          child: TravelApp(services: services),
        ),
      );
      if (product != 'home') {
        await t.pumpAndSettle();
        if (product == 'hotels') {
          await hotelSearch.enterDestination(t, 'Belize');
        } else {
          await t.tap(find.text(product == 'cars' ? 'Cars' : 'Flights'));
          await t.pumpAndSettle();
        }
        final action = find.text('Search $product');
        await t.ensureVisible(action);
        await t.tap(action);
      }
      Future<void> capture(String stage) async {
        await t.runAsync(() async {
          final surface =
              frame.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await surface.toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final output = File(
            '../../artifacts/local/refresh/renders/$product-$stage.png',
          );
          output.parent.createSync(recursive: true);
          output.writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      await t.pump();
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 180));
      });
      await t.pump(const Duration(milliseconds: 500));
      await t.pump();
      await capture('loading');
      final shape = find.byType(SkeletonBlock);
      final photo = product == 'hotels' ? t.getRect(shape.first) : null;
      final cards = find.byType(DjlDocument);
      final stub = (product == 'flights' || product == 'cars')
          ? t.getRect(cards.first)
          : null;

      expect(find.byType(Skeleton), findsWidgets);
      if (product == 'home') {
        home.complete(homeData);
      } else {
        pending.complete(switch (product) {
          'cars' => carCatalog,
          'hotels' => const [hotelOffer],
          _ => oneWayFares,
        });
      }
      await t.pumpAndSettle();
      expect(find.byType(Skeleton), findsNothing);
      await capture('loaded');
      if (photo != null) {
        final loaded = t.getRect(find.byType(PhotoFrame).first);
        expect((loaded.topLeft - photo.topLeft).distance, lessThan(2));
        expect(loaded.height, closeTo(photo.height, 1));
      }
      if (stub != null) {
        final loaded = t.getRect(cards.first);
        expect((loaded.topLeft - stub.topLeft).distance, lessThan(2));
        expect(loaded.height, closeTo(stub.height, 8));
      }
    });
  }
}
