// Profile's settings rows: Theme and Haptic feedback options, the Terms
// and Privacy pages, and, with the server catalog on, the search history
// sync switch and its failure line.
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  tearDown(() => SharedPreferencesAsyncPlatform.instance = null);

  Future<void> pump(
    WidgetTester tester,
    TravelerSession session,
    AppServices services,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 3000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Scaffold(
          body: AccountPage(session: session, repository: services.account),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openRow(WidgetTester tester, String label) async {
    final row = find.text(label).first;
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('Theme, Haptic feedback, Terms and Privacy open their pages', (
    tester,
  ) async {
    final session = await testSession(signedInAs: 'traveler_A');
    await pump(tester, session, testServices(session));

    await openRow(tester, 'Theme');
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);
    await back(tester);

    await openRow(tester, 'Haptic feedback');
    expect(find.text('Standard'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    await back(tester);

    await openRow(tester, 'Terms and conditions');
    expect(find.text('Test bookings'), findsOneWidget);
    expect(find.text('Before you confirm'), findsOneWidget);
    await back(tester);

    await openRow(tester, 'Privacy policy');
    expect(find.text('Your profile'), findsOneWidget);
    await back(tester);
    expect(find.text('Privacy policy'), findsWidgets);
  });

  testWidgets('with the server catalog, a signed-in traveler can turn '
      'search history sync on, and a failed change says so', (tester) async {
    var sync = false;
    var fail = false;
    final t = FakeTransport()
      ..on('GET', '/v1/discovery/home', (_) => throw const TravelFailure('x'))
      ..on('GET', '/v1/favorites', (_) => {'items': []})
      ..on('GET', '/v1/preferences', (_) => {'syncHistory': sync})
      ..on('PUT', '/v1/preferences', (r) {
        if (fail) throw const TravelFailure('offline');
        sync = r.body!['syncHistory'] as bool;
        return {'syncHistory': sync};
      })
      ..on('GET', '/v1/search-history', (_) => {'items': []})
      ..on('GET', '/v1/fare-watches', (_) => {'items': []});
    final session = await testSession(transport: t, signedInAs: 'traveler_A');
    final services = AppServices.live(
      session,
      enableDiscovery: true,
      clock: () => DateTime(2027, 1, 7, 10),
    );
    addTearDown(services.discovery!.dispose);
    await services.discovery!.refreshAccount();
    await pump(tester, session, services);
    await openRow(tester, 'Recent searches');

    final toggle = find.byType(SwitchListTile);
    expect(find.text('Sync search history'), findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(sync, isTrue);

    fail = true;
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(sync, isTrue);
    expect(find.text('Couldn’t update. Please retry.'), findsOneWidget);
  });
}
