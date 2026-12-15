import 'package:djl_travel/core/app_config.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/flights/data/flights_repository.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fixtures.dart';
import 'home/fake_home_browse.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'shared directory finds airports outside the original catalog',
    () async {
      final repo = ApiFlightsRepository(TravelApi());
      await repo.loadDirectory();
      expect(repo.airports.length, greaterThan(9000));
      expect(matchingAirports(repo.airports, 'sfo').first.code, 'SFO');
      expect(
        matchingAirports(repo.airports, 'San Francisco').map((a) => a.code),
        contains('SFO'),
      );
      expect(matchingAirports(repo.airports, '').length, lessThanOrEqualTo(60));
    },
  );

  test(
    'discovery can retry after failure and refresh after five minutes',
    () async {
      final browse = FakeHomeBrowse(
        fares: () async => throw const TravelFailure('offline'),
      );
      var now = DateTime(2026, 12, 13);
      final board = HomeFaresSource(browse: browse, clock: () => now);
      addTearDown(board.dispose);
      await board.load();
      expect(board.phase, BoardsPhase.failed);
      browse.fares = () async => const [flightOffer];
      await board.load();
      await board.load();
      expect(board.phase, BoardsPhase.loaded);
      expect(browse.fareCalls, 2);
      now = now.add(const Duration(minutes: 6));
      await board.load();
      expect(browse.fareCalls, 3);
    },
  );

  test(
    'provider profile excludes unsupported products, cabins and fixtures',
    () {
      expect(searchProducts().map((p) => p.label), ['Flights', 'Cars']);
      expect(cabins, isNot(contains('Economy Light')));
      expect(AppConfig.fromEnvironment().showDemoProfiles, isFalse);
    },
    skip: !providerSandbox || supplierStays || testFixtures,
  );

  test(
    'only current API fares reach provider search and retain currency and total',
    () async {
      final transport = FakeTransport();
      final api = TravelApi(transport: transport.call);
      final items = [flightOffer.toJson()];
      transport.on(
        'GET',
        '/v1/flights',
        (_) => {'items': items, 'nextCursor': null},
      );
      await expectLater(fetchFares(api, {}), throwsA(isA<TravelFailure>()));
      for (final minutes in [-5, 5]) {
        items.add({
          ...flightOffer.toJson(),
          'totalMinor': 12345 + minutes,
          'currency': 'CAD',
          'details': {
            ...flightOffer.details,
            'expiresAt': DateTime.now()
                .toUtc()
                .add(Duration(minutes: minutes))
                .toIso8601String(),
          },
        });
      }
      final fare = (await fetchFares(api, {})).single;
      expect(fare.totalMinor, 12350);
      expect(fare.currency, 'CAD');
    },
    skip: !providerSandbox,
  );
}
