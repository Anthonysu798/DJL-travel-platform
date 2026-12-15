// Shell goldens (F2): the section bar and the navigation bar on iOS and
// Android at 100% and 200% text, over Explore's ticket, the hotel results
// route and the Unavailable page; the Android rail at tablet width and the
// iOS bar before iOS 26. Update with:
//   flutter test test/goldens/shell_goldens_test.dart --update-goldens
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/hotel_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart' show tab;
import 'harness.dart';

/// Renders the home shell on [device] with [reader], lets [prepare] move
/// it to the state under test, and compares it with `shell/<name>`.
Future<void> _shootShell(
  WidgetTester tester, {
  required String name,
  required Device device,
  Reader reader = const Reader(),
  DjlTabBarStyle? style,
  Size? logicalSize,
  Future<void> Function(WidgetTester tester)? prepare,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  final size = logicalSize ?? device.logical;
  tester.view.physicalSize = size * device.ratio;
  final services = testServices(await testSession());
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: themed(
          device,
          DeviceChrome(
            device: device,
            child: HomeShell(services: services, tabBarStyle: style),
          ),
        ),
      ),
    );
    // The cove photograph Explore opens on.
    await precache(tester, const [
      AssetImage('assets/images/home/hero-cove.webp'),
    ]);
    await settle(tester);
    if (prepare != null) {
      await prepare(tester);
      await settle(tester);
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shell/${device.name}/$name.png'),
    );
  } finally {
    debugDisableShadows = true;
  }
}

/// Searches hotels from Home's ticket and lands on the results: the
/// driver brings the action into reach before tapping it, a tap that would
/// miss fails the test, and the results page must be shown before the shot.
Future<void> _searchHotels(WidgetTester tester) async {
  final fatal = WidgetController.hitTestWarningShouldBeFatal;
  WidgetController.hitTestWarningShouldBeFatal = true;
  try {
    await hotelSearch.enterDestination(tester, 'Belize City');
    await hotelSearch.search(tester);
  } finally {
    WidgetController.hitTestWarningShouldBeFatal = fatal;
  }
  await settle(tester);
  expect(find.byType(HotelResultsPage), findsOneWidget);
}

void main() {
  for (final device in devices) {
    group(device.name, () {
      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('Explore with the section bar at ${reader.tag}%', (
          tester,
        ) async {
          await _shootShell(
            tester,
            name: 'explore_${reader.tag}',
            prepare: (tester) async {
              await tester.tap(tab('Explore'));
              await settle(tester);
              expect(
                find.byKey(const ValueKey('guide-search')),
                findsOneWidget,
              );
            },
            device: device,
            reader: reader,
          );
        });

        testWidgets('hotel results over Home at ${reader.tag}%', (
          tester,
        ) async {
          await _shootShell(
            tester,
            name: 'hotel_results_${reader.tag}',
            device: device,
            reader: reader,
            prepare: _searchHotels,
          );
        });

        testWidgets('the Unavailable page at ${reader.tag}%', (tester) async {
          await _shootShell(
            tester,
            name: 'unavailable_${reader.tag}',
            device: device,
            reader: reader,
            prepare: (tester) async {
              // The harness app has no router: the page opens as the
              // router's onUnknownRoute opens it, above the shell.
              Navigator.of(tester.element(find.byType(HomeShell))).push(
                AppRouter.onUnknownRoute(
                  const RouteSettings(name: HotelResultsRoute.pathName),
                ),
              );
              await tester.pump();
            },
          );
        });
      }
    });
  }

  testWidgets('android tablet: the navigation rail', (tester) async {
    await _shootShell(
      tester,
      name: 'rail_100',
      device: androidPhone,
      logicalSize: const Size(840, 600),
    );
  });

  testWidgets('ios before 26: the classic bar with the Lemon capsule', (
    tester,
  ) async {
    await _shootShell(
      tester,
      name: 'classic_bar_100',
      device: iPhone17Pro,
      style: DjlTabBarStyle.classic,
      prepare: (tester) async {
        await tester.tap(find.text('My Trips'));
      },
    );
  });
}
