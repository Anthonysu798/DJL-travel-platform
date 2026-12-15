// Round R10, fix step: the car results' class chip row at 310% text.
//
// Since PM decision 134 (1) (FB-IOS-3) the car stub's stamps are unbreakable
// and fitted at AX5 (decision 124), so the stub is shorter and the fixed
// drag of r4/results car_results_chips_310 frames the "Free cancellation
// only" row instead of the class chips it is named for. This golden scrolls
// to the class chips by finder, so the row ("Any class", "Economy", ...) is
// guarded at 310% again; the r4 golden is left as it is.
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/fakes.dart';
import 'cars/car_catalog.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final device in devices) {
    testWidgets('${device.name}: the car results\' class chip row at 310%', (
      tester,
    ) async {
      final cars = FakeCarsRepository((_) async => carCatalog);
      final search = CarSearchController(
        repository: cars,
        clock: () => carsNow,
      );
      addTearDown(search.dispose);
      await search.search();
      final services = testServices(await testSession(), today: carsNow);
      await shootScreen(
        tester,
        path: 'r10f/${device.name}/car_results_class_chips_310.png',
        device: device,
        reader: const Reader(textScale: 3.1),
        screen: AppScope(
          services: services,
          child: Navigator(
            onGenerateRoute: (settings) => settings.name == '/'
                ? MaterialPageRoute<void>(
                    builder: (_) => const SizedBox.shrink(),
                  )
                : AppRouter.onGenerateRoute(settings),
            onGenerateInitialRoutes: (_, _) => [
              MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
              MaterialPageRoute<void>(
                builder: (_) => CarResultsPage(search: search),
              ),
            ],
          ),
        ),
        prepare: (tester) async {
          // The class chips a third of the way down the screen, whatever
          // the stub above them measures.
          final chip = find.text('Any class', skipOffstage: false);
          await tester.scrollUntilVisible(
            chip,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await Scrollable.ensureVisible(tester.element(chip), alignment: .3);
          await tester.pumpAndSettle();
          expect(find.text('Any class').hitTestable(), findsOneWidget);
          expect(find.text('Economy').hitTestable(), findsWidgets);
        },
      );
    });
  }
}
