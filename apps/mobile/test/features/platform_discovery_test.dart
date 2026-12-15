import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/home/data/discovery.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/fake_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'guest favorites retry offline changes and never share guest headers with trips',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      var offline = true;
      var saved = false;
      Map<String, dynamic> page() => {
        'items': [
          if (saved) {'id': 'banff', 'domain': 'travel', 'type': 'destination'},
        ],
      };
      final transport = FakeTransport()
        ..on(
          'POST',
          '/v1/guest-sessions',
          (_) => <String, dynamic>{
            'token': 'synthetic-guest',
            'expiresAt': '2027-04-01T00:00:00Z',
          },
        )
        ..on('GET', '/v1/favorites', (_) => page())
        ..on('PUT', '/v1/favorites/travel/destination/banff', (r) {
          if (offline) throw const TravelFailure('offline');
          saved = true;
          return page();
        })
        ..on('DELETE', '/v1/favorites/travel/destination/banff', (r) {
          saved = false;
          return page();
        });
      final api = TravelApi(transport: transport.call);
      final session = TravelerSession(api);
      await session.restoreFromHost(() async => null);
      addTearDown(session.dispose);
      final first = DiscoveryController(session: session, recents: null);
      await first.toggleFavorite('banff');
      expect(first.pendingFavorites, isTrue);
      first.dispose();
      offline = false;
      final second = DiscoveryController(session: session, recents: null);
      addTearDown(second.dispose);
      await second.refreshAccount();
      expect(second.favoriteIds, {'banff'});
      expect(second.pendingFavorites, isFalse);
      expect(await second.toggleFavorite('banff'), isTrue);
      expect(second.favoriteIds, isEmpty);
      expect(transport.requests.where((r) => r.method == 'POST').length, 1);
      for (final r in transport.requests.where((r) => r.method != 'POST')) {
        expect(r.headers['X-DJL-Guest'], 'synthetic-guest');
      }
      expect(
        () => api.guestClient('guest').preferences(),
        throwsA(isA<TravelFailure>()),
      );
      expect(
        transport.requests.any((r) => r.uri.path == '/v1/preferences'),
        isFalse,
      );
    },
  );
}
