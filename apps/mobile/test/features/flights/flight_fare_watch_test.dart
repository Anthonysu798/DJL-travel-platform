// The "Watch fare" chip on flight results (server catalog on): a signed-in
// traveler watches the searched route and is told where changes appear,
// then stops watching; a failed change says it could not update.
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import 'flight_fixtures.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  tearDown(() => SharedPreferencesAsyncPlatform.instance = null);

  testWidgets('watch the searched fare, then stop watching it', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.reset);
    var watches = <Map<String, dynamic>>[];
    var fail = false;
    final t = FakeTransport()
      ..on('GET', '/v1/discovery/home', (_) => throw const TravelFailure('x'))
      ..on('GET', '/v1/favorites', (_) => {'items': []})
      ..on('GET', '/v1/preferences', (_) => {'syncHistory': false})
      ..on('GET', '/v1/search-history', (_) => {'items': []})
      ..on('GET', '/v1/fare-watches', (_) => {'items': watches})
      ..on('POST', '/v1/fare-watches', (r) {
        if (fail) throw const TravelFailure('offline');
        watches = [
          {'id': 'w1', ...r.body!},
        ];
        return {'items': watches};
      })
      ..on('DELETE', '/v1/fare-watches/w1', (_) {
        watches = [];
        return {'items': watches};
      });
    final session = await testSession(transport: t, signedInAs: 'traveler_A');
    final flights = FakeFlightsRepository((_) async => oneWayFares);
    final live = AppServices.live(
      session,
      enableDiscovery: true,
      clock: () => DateTime(2027, 1, 7, 10),
    );
    addTearDown(live.discovery!.dispose);
    await live.discovery!.refreshAccount();
    final search = FlightSearchController(
      repository: flights,
      clock: live.clock,
    );
    addTearDown(search.dispose);
    await search.search();
    await tester.pumpWidget(
      TestApp(
        services: live,
        home: FlightResultsPage(search: search),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Watch fare'));
    await tester.pumpAndSettle();
    expect(watches, hasLength(1));
    expect(
      find.text('Fare changes of 5% or more appear in Notifications.'),
      findsOneWidget,
    );
    expect(find.text('Watching fare'), findsOneWidget);

    await tester.tap(find.text('Watching fare'));
    await tester.pumpAndSettle();
    expect(watches, isEmpty);
    expect(find.text('Watch fare'), findsOneWidget);

    fail = true;
    ScaffoldMessenger.of(
      tester.element(find.byType(FlightResultsPage)),
    ).removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watch fare'));
    await tester.pumpAndSettle();
    expect(watches, isEmpty);
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
