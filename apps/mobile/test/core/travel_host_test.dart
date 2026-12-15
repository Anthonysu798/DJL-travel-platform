import 'dart:async';

import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/install_check.dart';
import 'package:djl_travel/core/recent_searches.dart' show RecentSearch;
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_storage.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/djl_travel.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';

class _Fresh implements InstallMarker {
  @override
  Future<bool> present() async => false;
  @override
  Future<void> mark() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'shop.cart': 'retained'});
  });

  test(
    'first run and account history stay inside their Travel namespace',
    () async {
      const raw = FlutterSecureStorage();
      final alice = TravelStorage('djl.travel.a', storage: raw);
      final bob = TravelStorage('djl.travel.b', storage: raw);
      await Future.wait([
        alice.write(key: 'session', value: 'one'),
        alice.write(key: 'purchase', value: 'pending'),
        bob.write(key: 'session', value: 'two'),
      ]);
      expect(await alice.readAll(), {'session': 'one', 'purchase': 'pending'});
      final check = InstallCheck(marker: _Fresh(), storage: alice);
      expect(await check.done, InstallState.cleared);
      expect(await alice.readAll(), isEmpty);
      expect(await bob.read(key: 'session'), 'two');
      expect(await raw.read(key: 'shop.cart'), 'retained');
      final a = AppServices.live(
        TravelerSession(TravelApi(), storage: alice),
        namespace: 'djl.travel.a',
      );
      final b = AppServices.live(
        TravelerSession(TravelApi(), storage: bob),
        namespace: 'djl.travel.b',
      );
      for (final service in [a, b]) {
        addTearDown(service.session.dispose);
        addTearDown(service.recentSearches!.dispose);
      }
      await a.recentSearches!.add(
        RecentSearch(
          vertical: 'flight',
          place: 'YYZ-YVR',
          start: DateTime.now().add(const Duration(days: 14)),
        ),
      );
      expect(await b.recentSearches!.load(), isEmpty);
      expect((await a.recentSearches!.load()).single.place, 'YYZ-YVR');
      expect(a.preferenceKey('favorites'), isNot(b.preferenceKey('favorites')));
    },
  );

  for (final accepted in [true, false]) {
    test(
      'host identity requires verified traveler role and audience, accepted=$accepted',
      () async {
        final transport = FakeTransport()
          ..on(
            'GET',
            '/v1/session',
            (_) => <String, dynamic>{
              'role': accepted ? 'traveler' : 'manager',
              'alias': 'server_identity',
              'audience': accepted ? 'traveler' : 'staff',
            },
          );
        final api = TravelApi(transport: transport.call);
        final session = TravelerSession(
          api,
          storage: TravelStorage('djl.travel.test'),
        );
        addTearDown(session.dispose);
        await session.restoreFromHost(() async => 'local-synthetic-credential');
        expect(session.alias, accepted ? 'server_identity' : null);
        expect(api.token != null, accepted);
        expect(session.restoring, isFalse);
        expect(transport.requests.single.uri.path, '/v1/session');
        expect(await session.storage.readAll(), isEmpty);
      },
    );
  }

  test(
    'late host exchange cannot resurrect a disposed traveler session',
    () async {
      final credential = Completer<String?>();
      final api = TravelApi(transport: FakeTransport().call);
      final session = TravelerSession(api);
      final restore = session.restoreFromHost(() => credential.future);
      session.dispose();
      credential.complete('expired');
      await restore;
      expect(api.token, isNull);
      expect(session.alias, isNull);
    },
  );

  test(
    'rejects ambiguous host origins, malformed namespaces and foreign links',
    () {
      expect(
        () => DjlTravelModule(
          apiOrigin: Uri.parse('http://example.invalid'),
          namespace: 'shop',
        ),
        throwsA(isA<ApiEndpointError>()),
      );
      expect(
        () => DjlTravelModule(
          apiOrigin: Uri.parse('https://example.invalid'),
          namespace: '../shop',
        ),
        throwsArgumentError,
      );
      for (final link in [
        '/shop',
        '/travel/checkout',
        '/travel/home?session=1',
        '/travel/profile#other',
        'https://outside.invalid/travel/home',
      ]) {
        expect(TravelDestination.parse(Uri.parse(link)), isNull);
      }
      for (final tab in TravelDestination.values) {
        expect(TravelDestination.parse(Uri.parse(tab.path)), tab);
      }
    },
  );
}
