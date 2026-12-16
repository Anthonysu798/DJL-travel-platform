// DiscoveryController: the public catalog (validation, the offline cache,
// lookups, media URLs), guest and account favorites (the device import, the
// merge offer, refused and retried changes), synced search history and fare
// watches, and the reset on every session change.
import 'dart:async';
import 'dart:convert';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/home/data/discovery.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';

Map<String, dynamic> _image(String alt, {String url = '', String? large}) => {
  'url': url,
  'small': '',
  'large': large ?? '',
  'alt': alt,
  'credit': 'fixture',
};

Map<String, dynamic> _home({
  String stayStart = '2027-01-14',
  String flightDate = '2027-01-18',
}) => {
  'revision': 'test',
  'routes': [
    {
      'origin': 'YYZ',
      'destination': 'LIS',
      'city': 'Lisbon',
      'image': _image('Lisbon'),
    },
  ],
  'drives': [
    {
      'city': 'Calgary',
      'place': 'Banff',
      'code': 'YYC',
      'image': _image('Banff'),
    },
  ],
  'defaults': {
    'origin': 'YYZ',
    'destination': 'YVR',
    'pickup': 'YYC',
    'guests': 2,
    'flightDate': flightDate,
    'stayStart': stayStart,
    'stayEnd': '2027-01-16',
    'weekends': [
      {'start': '2027-01-15', 'end': '2027-01-17'},
    ],
  },
  'destinations': [
    {
      'id': 'vancouver',
      'name': 'Vancouver, BC',
      'region': 'BC',
      'country': 'Canada',
      'code': 'YVR',
      'action': 'search_hotels',
      'image': _image('Vancouver', url: '/v1/media/vancouver.webp'),
    },
  ],
  'plans': [
    {
      'destinationId': 'vancouver',
      'start': '2027-01-14',
      'end': '2027-01-16',
      'guests': 2,
    },
  ],
};

Map<String, dynamic> _favorites(Iterable<String> ids) => {
  'items': [
    for (final id in ids) {'id': id, 'domain': 'travel', 'type': 'destination'},
  ],
};

Map<String, dynamic> _history(List<Map<String, dynamic>> items) => {
  'items': items,
};

Map<String, dynamic> _entry(String id, String place) => {
  'id': id,
  'vertical': 'hotels',
  'place': place,
  'start': '2099-02-01',
  'end': '2099-02-03',
  'party': 2,
};

Map<String, dynamic> _watch(String id) => {
  'id': id,
  'origin': 'YYZ',
  'destination': 'YVR',
  'startDate': '2099-02-01',
  'cabin': 'economy',
  'guests': 1,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late InMemorySharedPreferencesAsync prefs;

  setUp(() {
    prefs = InMemorySharedPreferencesAsync.empty();
    SharedPreferencesAsyncPlatform.instance = prefs;
  });
  tearDown(() => SharedPreferencesAsyncPlatform.instance = null);

  /// A signed-in traveler's account routes, with [saved] favorites.
  void accountRoutes(
    FakeTransport t, {
    Set<String>? saved,
    bool sync = false,
    List<Map<String, dynamic>> history = const [],
    List<Map<String, dynamic>> watches = const [],
  }) {
    final ids = saved ?? <String>{};
    t
      ..on('GET', '/v1/favorites', (_) => _favorites(ids))
      ..on('GET', '/v1/preferences', (_) => {'syncHistory': sync})
      ..on('GET', '/v1/search-history', (_) => _history(history))
      ..on('GET', '/v1/fare-watches', (_) => {'items': watches});
  }

  group('catalog', () {
    test('loads once, finds places by name, code or city, and resolves '
        'media only under the API media path', () async {
      final t = FakeTransport()
        ..on('GET', '/v1/discovery/home', (_) => _home());
      final session = await testSession(transport: t);
      final c = DiscoveryController(session: session, recents: null);
      addTearDown(c.dispose);
      var notified = 0;
      c.addListener(() => notified++);

      await c.loadCatalog();
      await c.loadCatalog();
      expect(
        t.requests.where((r) => r.uri.path == '/v1/discovery/home').length,
        1,
      );
      expect(notified, greaterThan(0));
      expect(c.catalogFailed, isFalse);
      expect(c.destination('Vancouver, BC')?.id, 'vancouver');
      expect(c.destination('YVR')?.id, 'vancouver');
      expect(c.destination('Vancouver')?.id, 'vancouver');
      expect(c.destination('Paris'), isNull);
      expect(c.imageFor('Vancouver')?.alt, 'Vancouver');
      expect(c.imageFor('Lisbon')?.alt, 'Lisbon');
      expect(c.imageFor('Banff')?.alt, 'Banff');
      expect(c.imageFor('Nowhere'), isNull);
      expect(c.cityFor('LIS'), 'Lisbon');
      expect(c.cityFor('YVR'), 'Vancouver, BC');

      DiscoveryImage image(String url, {String large = ''}) =>
          DiscoveryImage.fromJson(_image('x', url: url, large: large));
      expect(
        c.mediaUri(image('/v1/media/a.webp')).toString(),
        'http://127.0.0.1:4300/v1/media/a.webp',
      );
      expect(
        c.mediaUri(image('', large: 'https://cdn.example/a.webp')).toString(),
        'https://cdn.example/a.webp',
      );
      expect(c.mediaUri(image('https://user:pw@cdn.example/a.webp')), isNull);
      expect(c.mediaUri(image('/v1/media/a.webp#x')), isNull);
      expect(c.mediaUri(image('http://cdn.example/a.webp')), isNull);
      expect(c.mediaUri(image('//cdn.example/v1/media/a.webp')), isNull);
      expect(c.mediaUri(image('/v1/other/a.webp')), isNull);
      expect(c.mediaUri(image('/v1/media/../secret')), isNull);
      expect(c.mediaUri(image('/v1/media/a.webp'), small: true), isNotNull);
    });

    test(
      'a forced load and a new locale ask again; the locale is sent',
      () async {
        final t = FakeTransport()
          ..on('GET', '/v1/discovery/home', (_) => _home());
        final session = await testSession(transport: t);
        final c = DiscoveryController(session: session, recents: null);
        addTearDown(c.dispose);
        await c.loadCatalog();
        await c.loadCatalog(force: true);
        await c.loadCatalog(locale: 'fr');
        final calls = t.requests
            .where((r) => r.uri.path == '/v1/discovery/home')
            .toList();
        expect(calls, hasLength(3));
        expect(calls.last.uri.queryParameters['locale'], 'fr');
      },
    );

    test('a response with a bad day is refused, and a later failure falls '
        'back to the cached catalog while it is still current', () async {
      var reply = _home(flightDate: 'not-a-day');
      var fail = false;
      final t = FakeTransport()
        ..on('GET', '/v1/discovery/home', (_) {
          if (fail) throw const TravelFailure('offline');
          return reply;
        });
      final session = await testSession(transport: t);
      final first = DiscoveryController(
        session: session,
        recents: null,
        clock: () => DateTime(2027, 1, 7),
      );
      addTearDown(first.dispose);
      await first.loadCatalog();
      expect(first.catalogFailed, isTrue);
      expect(first.home, isNull);

      reply = _home();
      await first.loadCatalog(force: true);
      expect(first.catalogFailed, isFalse);

      fail = true;
      final cached = DiscoveryController(
        session: session,
        recents: null,
        clock: () => DateTime(2027, 1, 7),
      );
      addTearDown(cached.dispose);
      await cached.loadCatalog();
      expect(cached.catalogFailed, isTrue);
      expect(cached.home?.revision, 'test');

      // A cache whose stay has already started is not shown.
      final stale = DiscoveryController(
        session: session,
        recents: null,
        clock: () => DateTime(2027, 2, 1),
      );
      addTearDown(stale.dispose);
      await stale.loadCatalog();
      expect(stale.home, isNull);
    });

    test('a disposed controller loads nothing', () async {
      final t = FakeTransport()
        ..on('GET', '/v1/discovery/home', (_) => _home());
      final session = await testSession(transport: t);
      final c = DiscoveryController(session: session, recents: null)..dispose();
      await c.loadCatalog();
      await c.refreshAccount();
      expect(c.home, isNull);
      expect(
        t.requests.where((r) => r.uri.path.startsWith('/v1/disc')),
        isEmpty,
      );
    });
  });

  group('guest favorites', () {
    late FakeTransport t;
    late TravelerSession session;
    late Set<String> saved;

    Future<DiscoveryController> guest({bool failFirstGuest = false}) async {
      saved = {};
      var rejected = !failFirstGuest;
      t = FakeTransport()
        ..on('GET', '/v1/discovery/home', (_) => _home())
        ..on(
          'POST',
          '/v1/guest-sessions',
          (_) => {
            'token': 'guest-${t.requests.length}',
            'expiresAt': '2099-01-01T00:00:00Z',
          },
        )
        ..on('GET', '/v1/favorites', (_) {
          if (!rejected) {
            rejected = true;
            throw const TravelFailure('invalid_session', status: 401);
          }
          return _favorites(saved);
        })
        ..on('PUT', '/v1/favorites/travel/destination/vancouver', (_) {
          saved.add('vancouver');
          return _favorites(saved);
        });
      FlutterSecureStorage.setMockInitialValues({});
      session = TravelerSession(
        TravelApi(
          origin: Uri.parse('http://127.0.0.1:4300'),
          transport: t.call,
        ),
      );
      await session.restore();
      addTearDown(session.dispose);
      final c = DiscoveryController(session: session, recents: null);
      addTearDown(c.dispose);
      return c;
    }

    test(
      "this device's old saved places are imported once for a guest",
      () async {
        await SharedPreferencesAsync().setStringList(
          'djl.home.savedDestinations',
          ['Vancouver', 'Atlantis'],
        );
        final c = await guest();
        await c.loadCatalog();
        await pumpEventQueue();
        await c.refreshAccount();
        expect(c.favoriteIds, {'vancouver'});
        final puts = t.requests.where((r) => r.method == 'PUT').length;
        expect(puts, 1);

        // A second refresh finds the import marker and saves nothing again.
        await c.refreshAccount();
        expect(t.requests.where((r) => r.method == 'PUT').length, puts);
      },
    );

    test('a rejected guest identity is renewed once', () async {
      final c = await guest(failFirstGuest: true);
      await c.refreshAccount();
      expect(c.privateFailed, isFalse);
      expect(
        t.requests.where((r) => r.uri.path == '/v1/guest-sessions').length,
        2,
      );
    });
  });

  group('account', () {
    test('a refresh reads favorites, preferences, history and watches, and '
        'offers to merge what the guest saved on this device', () async {
      final t = FakeTransport()
        ..on('GET', '/v1/discovery/home', (_) => _home())
        ..on(
          'POST',
          '/v1/favorites/merge',
          (_) => _favorites({'vancouver', 'lisbon'}),
        );
      accountRoutes(
        t,
        saved: {'lisbon'},
        sync: true,
        history: [_entry('h1', 'Paris')],
        watches: [_watch('w1')],
      );
      final session = await testSession(
        transport: t,
        signedInAs: 'traveler_K3J9QX',
      );
      // The guest token this device kept before signing in.
      final c = DiscoveryController(session: session, recents: null);
      addTearDown(c.dispose);
      await session.storage.write(
        key: 'djl.discovery.guest.${session.api.origin}',
        value: 'old-guest',
      );
      final guestFavorites = t.requests.length;
      await c.refreshAccount();
      expect(c.favoriteIds, {'lisbon'});
      expect(c.syncHistory, isTrue);
      expect(c.watches.single.id, 'w1');
      expect(c.mergeAvailable, isTrue);
      expect(c.offerMerge, isTrue);
      final guestRead = t.requests
          .skip(guestFavorites)
          .where((r) => r.headers['X-DJL-Guest'] == 'old-guest');
      expect(guestRead, isNotEmpty);

      c.deferMerge();
      expect(c.offerMerge, isFalse);
      expect(c.mergeAvailable, isTrue);

      expect(await c.mergeGuest(), isTrue);
      expect(c.favoriteIds, {'vancouver', 'lisbon'});
      expect(c.mergeAvailable, isFalse);
      expect(
        await session.storage.read(
          key: 'djl.discovery.guest.${session.api.origin}',
        ),
        isNull,
      );
      // Nothing left to merge: the next attempt is refused.
      expect(await c.mergeGuest(), isFalse);
      expect(c.privateFailed, isTrue);
    });

    test('an expired guest token is forgotten instead of merged', () async {
      final t = FakeTransport();
      var guestCalls = 0;
      t.on('GET', '/v1/favorites', (r) {
        if (r.headers['X-DJL-Guest'] != null) {
          guestCalls++;
          throw const TravelFailure('invalid_session', status: 401);
        }
        return _favorites({});
      });
      t
        ..on('GET', '/v1/preferences', (_) => {'syncHistory': false})
        ..on('GET', '/v1/fare-watches', (_) => {'items': []});
      final session = await testSession(
        transport: t,
        signedInAs: 'traveler_K3J9QX',
      );
      final key = 'djl.discovery.guest.${session.api.origin}';
      await session.storage.write(key: key, value: 'expired');
      final c = DiscoveryController(session: session, recents: null);
      addTearDown(c.dispose);
      await c.refreshAccount();
      expect(guestCalls, 1);
      expect(c.mergeAvailable, isFalse);
      expect(c.privateFailed, isFalse);
      expect(await session.storage.read(key: key), isNull);
    });

    test('toggling a favorite saves it, a refused change puts it back, and '
        'an unavailable server keeps it queued', () async {
      final saved = <String>{};
      var mode = 'ok';
      final t = FakeTransport();
      accountRoutes(t, saved: saved);
      t
        ..on('PUT', '/v1/favorites/travel/destination/vancouver', (_) {
          if (mode == 'refuse') {
            throw const TravelFailure('forbidden', status: 403);
          }
          if (mode == 'down') {
            throw const TravelFailure('unavailable', status: 503);
          }
          saved.add('vancouver');
          return _favorites(saved);
        })
        ..on('DELETE', '/v1/favorites/travel/destination/vancouver', (_) {
          saved.remove('vancouver');
          return _favorites(saved);
        });
      final session = await testSession(
        transport: t,
        signedInAs: 'traveler_K3J9QX',
      );
      final c = DiscoveryController(session: session, recents: null);
      addTearDown(c.dispose);

      expect(await c.toggleFavorite('vancouver'), isTrue);
      expect(c.favoriteIds, {'vancouver'});
      expect(await c.toggleFavorite('vancouver'), isTrue);
      expect(c.favoriteIds, isEmpty);

      mode = 'refuse';
      expect(await c.toggleFavorite('vancouver'), isFalse);
      expect(c.favoriteIds, isEmpty);
      expect(c.pendingFavorites, isFalse);
      expect(c.privateFailed, isTrue);

      mode = 'down';
      expect(await c.toggleFavorite('vancouver'), isFalse);
      expect(c.favoriteIds, {'vancouver'});
      expect(c.pendingFavorites, isTrue);

      mode = 'ok';
      await c.refreshAccount();
      expect(c.pendingFavorites, isFalse);
      expect(c.favoriteIds, {'vancouver'});
    });

    test('history sync: on loads account history into recent searches, '
        'adds and removes follow, clear empties both, off detaches', () async {
      var entries = [_entry('h1', 'Paris')];
      final t = FakeTransport();
      accountRoutes(t, sync: false);
      t
        ..on(
          'PUT',
          '/v1/preferences',
          (r) => {'syncHistory': r.body!['syncHistory']},
        )
        ..on('GET', '/v1/search-history', (_) => _history(entries))
        ..on('POST', '/v1/search-history', (r) {
          entries = [
            {...r.body!, 'id': 'h${entries.length + 1}'},
            ...entries,
          ];
          return _history(entries);
        })
        ..on('DELETE', '/v1/search-history/h1', (_) {
          entries = entries.where((e) => e['id'] != 'h1').toList();
          return _history(entries);
        })
        ..on('DELETE', '/v1/search-history', (_) {
          entries = [];
          return _history(entries);
        });
      final session = await testSession(
        transport: t,
        signedInAs: 'traveler_K3J9QX',
      );
      final recents = RecentSearches(clock: () => DateTime(2027, 1, 7));
      final c = DiscoveryController(session: session, recents: recents);
      addTearDown(c.dispose);
      await c.refreshAccount();
      expect(c.syncHistory, isFalse);

      expect(await c.setHistorySync(true), isTrue);
      expect(c.syncHistory, isTrue);
      expect(recents.entries.map((e) => e.place), ['Paris']);

      final rome = RecentSearch.fromJson({
        'vertical': 'hotels',
        'place': 'Rome',
        'start': '2099-03-01',
        'end': '2099-03-04',
        'party': 2,
      })!;
      await recents.add(rome);
      await pumpEventQueue();
      expect(
        t.requests
            .where(
              (r) => r.method == 'POST' && r.uri.path == '/v1/search-history',
            )
            .single
            .body!['place'],
        'Rome',
      );

      final paris = recents.entries.firstWhere((e) => e.place == 'Paris');
      await recents.remove(paris);
      await pumpEventQueue();
      expect(
        t.requests.any(
          (r) => r.method == 'DELETE' && r.uri.path == '/v1/search-history/h1',
        ),
        isTrue,
      );

      expect(await c.clearHistory(), isTrue);
      expect(entries, isEmpty);
      expect(recents.entries, isEmpty);

      expect(await c.setHistorySync(false), isTrue);
      expect(c.syncHistory, isFalse);
    });

    test('fare watches are added and removed from the server list', () async {
      var watches = <Map<String, dynamic>>[];
      final t = FakeTransport();
      accountRoutes(t);
      t
        ..on('POST', '/v1/fare-watches', (_) {
          watches = [_watch('w1')];
          return {'items': watches};
        })
        ..on('DELETE', '/v1/fare-watches/w1', (_) {
          watches = [];
          return {'items': watches};
        });
      final session = await testSession(
        transport: t,
        signedInAs: 'traveler_K3J9QX',
      );
      final c = DiscoveryController(session: session, recents: null);
      addTearDown(c.dispose);
      expect(
        await c.watch(
          const FareWatchRequest(
            origin: 'YYZ',
            destination: 'YVR',
            startDate: '2099-02-01',
            cabin: 'economy',
            guests: 1,
          ),
        ),
        isTrue,
      );
      expect(c.watches.single.id, 'w1');
      expect(await c.unwatch('w1'), isTrue);
      expect(c.watches, isEmpty);
    });

    test('signing out forgets favorites, watches, history and the merge '
        'offer', () async {
      final t = FakeTransport()
        ..on('DELETE', '/v1/session', (_) => <String, dynamic>{})
        ..on(
          'POST',
          '/v1/guest-sessions',
          (_) => {'token': 'fresh-guest', 'expiresAt': '2099-01-01T00:00:00Z'},
        );
      accountRoutes(
        t,
        saved: {'lisbon'},
        sync: true,
        history: [_entry('h1', 'Paris')],
        watches: [_watch('w1')],
      );
      final session = await testSession(
        transport: t,
        signedInAs: 'traveler_K3J9QX',
      );
      final recents = RecentSearches(clock: () => DateTime(2027, 1, 7));
      final c = DiscoveryController(session: session, recents: recents);
      addTearDown(c.dispose);
      await c.refreshAccount();
      expect(c.favoriteIds, {'lisbon'});
      expect(recents.entries, isNotEmpty);

      final changes = <Set<String>>[];
      c.addListener(() => changes.add({...c.favoriteIds}));
      await session.signOut();
      await pumpEventQueue();
      expect(changes.first, isEmpty);
      expect(c.watches, isEmpty);
      expect(c.syncHistory, isFalse);
      expect(c.mergeAvailable, isFalse);
      expect(recents.entries.where((e) => e.place == 'Paris'), isEmpty);
    });

    test('changes wait while a sign-in is in progress', () async {
      final gate = Completer<Map<String, dynamic>>();
      final t = FakeTransport();
      accountRoutes(t);
      final session = await testSession(transport: t);
      t.on('POST', '/v1/session', (_) => gate.future);
      final c = DiscoveryController(session: session, recents: null);
      addTearDown(c.dispose);
      final signIn = session.signIn('traveler_K3J9QX');
      await pumpEventQueue();
      expect(await c.toggleFavorite('vancouver'), isFalse);
      await expectLater(
        c.withIdentity((client) => client.favorites()),
        throwsA(isA<TravelFailure>()),
      );
      gate.complete(jsonDecode(jsonEncode({})) as Map<String, dynamic>);
      await signIn.catchError((Object _) => false);
    });
  });
}
