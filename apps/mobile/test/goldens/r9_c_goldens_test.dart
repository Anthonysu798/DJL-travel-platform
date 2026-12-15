// Round R9, lane C goldens (PM decision 132 items 3, 7 and 11), on the
// Cars ticket as Explore shows it, with Geist loaded:
//
// * the driver age sheet on the shared picker scaffold: at iOS AX5 (312%)
//   and Android 200% it opens at the large detent with Done pinned in the
//   footer above the home indicator or gesture handle, the choices and the
//   explanation scrolling above it; iOS 200% for comparison;
// * the counter picker at iOS AX5: "YYZ ·" over "Toronto time", the place
//   never split before "time";
// * the ticket after Done on a rental that breaks the rules: both date
//   cells and the past pick-up time marked, both sentences under the line.
//
// Update with:
//   flutter test test/goldens/r9_c_goldens_test.dart --update-goldens
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/ui/theme.dart';
import 'package:djl_travel/ui/ticket.dart' show TicketCell;
import 'package:djl_travel/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/cars/car_catalog.dart';
import '../support/drivers/car_search_driver.dart';
import '../support/fakes.dart';
import 'harness.dart';

/// Shoots the Cars ticket on [device] for [reader] after [prepare], compared
/// with `r9c/<device>/<name>.png`.
Future<void> _shoot(
  WidgetTester tester, {
  required String name,
  required Device device,
  required Reader reader,
  required Future<void> Function(WidgetTester tester) prepare,
  double? heightPt,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  final height = heightPt ?? device.logical.height;
  tester.view.physicalSize = Size(device.physical.width, height * device.ratio);
  final repository = FakeCarsRepository((_) async => carCatalog);
  final services = testServices(
    await testSession(),
    cars: repository,
    today: carsNow,
  );
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: travelAppTheme(platform: device.platform),
          onGenerateRoute: AppRouter.onGenerateRoute,
          onUnknownRoute: AppRouter.onUnknownRoute,
          builder: (context, child) => DjlReaderSettings(
            child: Material(
              type: MaterialType.transparency,
              child: DeviceChrome(device: device, child: child!),
            ),
          ),
          home: Scaffold(
            backgroundColor: DjlColor.paper,
            body: SafeArea(
              bottom: false,
              child: CarsPage(repository: repository, clock: services.clock),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    await prepare(tester);
    await settle(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('r9c/${device.name}/$name.png'),
    );
  } finally {
    debugDisableShadows = true;
    await tester.pumpWidget(const SizedBox());
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final (device, scale, tag) in const [
    (iPhone17Pro, 3.12, 'ax5'),
    (iPhone17Pro, 2.0, '200'),
    (androidPhone, 2.0, '200'),
  ]) {
    testWidgets('${device.name} driver age sheet at $tag', (tester) async {
      await _shoot(
        tester,
        name: 'driver_age_$tag',
        device: device,
        reader: Reader(textScale: scale),
        prepare: carSearch.openDriverAge,
      );
    });
  }

  testWidgets('ios counter picker at ax5', (tester) async {
    await _shoot(
      tester,
      name: 'counter_picker_ax5',
      device: iPhone17Pro,
      reader: const Reader(textScale: 3.12),
      prepare: (tester) async {
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is TicketCell && w.label == 'Pick-up',
          ),
        );
        await tester.pumpAndSettle();
      },
    );
  });

  for (final device in devices) {
    testWidgets('${device.name} ticket after Done on a broken rental', (
      tester,
    ) async {
      await _shoot(
        tester,
        name: 'ticket_rules_on_done',
        device: device,
        reader: const Reader(),
        heightPt: 980,
        prepare: (tester) async {
          await carSearch.openDates(tester, 'Pick-up date');
          final today = DateTime(2027, 1, 7);
          for (final target in [
            carSearch.day(today),
            carSearch.day(today),
            carSearch.slot('Pick-up time', '07:00'),
            carSearch.slot('Drop-off time', '07:00'),
          ]) {
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            await tester.tap(target);
            await tester.pumpAndSettle();
          }
          await carSearch.closeDates(tester);
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -200),
          );
          await tester.pumpAndSettle();
        },
      );
    });
  }
}
