import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_config.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import '../test/support/fakes.dart' show FakeFlightsRepository;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'guest tabs and a Duffel destination shortcut',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final session = TravelerSession(TravelApi());
      await session.restore();
      await tester.pumpWidget(
        TravelApp(
          services: AppServices.live(
            session,
            showDemoProfiles: true,
            showEnvironmentBadge: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> shot(String label) async {
        await tester.pump(const Duration(milliseconds: 450));
        debugPrint('GUEST_SCREEN_$label');
        await tester.pump(const Duration(milliseconds: 1750));
      }

      Future<void> tap(String text) async {
        final target = find.text(text).first;
        await tester.ensureVisible(target);
        await tester.pump(const Duration(milliseconds: 260));
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Profile');
      await shot('profile');
      await tap('Recent searches');
      await tap('Done');
      await tap('My Trips');
      await shot('trips');
      await tap('Tokyo');
      for (
        int i = 0;
        i < 175 && find.byType(FlightResult).evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('Flights from YVR to HND'), findsOneWidget);
      expect(find.byType(FlightResult), findsWidgets);
      await shot('fares');
      // Force an empty supplier response on the real page to exercise recovery deterministically.
      final repo = FakeFlightsRepository((_) async => []);
      final search =
          FlightSearchController(
              repository: repo,
              clock: () => DateTime(2026, 12, 13),
            )
            ..origin = 'YVR'
            ..destination = 'HND'
            ..depart = DateTime(2027, 1, 17);
      await search.search();
      final nav = Navigator.of(tester.element(find.byType(FlightResultsPage)));
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => FlightResultsPage(search: search),
        ),
      );
      await tester.pumpAndSettle();
      await shot('empty');
      await tap('18');
      expect(repo.searches.last.depart, DateTime(2027, 1, 18));
      search.setNonstop(true);
      await tester.pumpAndSettle();
      await tap('Clear filters');
      expect(search.hasRestrictions, isFalse);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap('Profile');
      await tap('Recent searches');
      expect(find.textContaining('YVR-HND'), findsWidgets);
      await tap('Done');
      expect(await session.signIn('traveler_B'), isTrue);
      await tester.pumpAndSettle();
      await tap('Profile');
      await shot('member');
      expect(find.text('Traveler details'), findsOneWidget);
      await session.signOut();
      await tester.pumpWidget(const SizedBox.shrink());
      search.dispose();
    },
    skip: !providerSandbox,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
