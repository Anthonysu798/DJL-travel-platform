// Recent searches (PM decision 61): on this device only, at most five, the
// place, dates and party and nothing that identifies the traveler, kept in
// secure storage; entries whose start date has passed drop; each is
// removable; signing out clears them all.
import 'dart:async';
import 'dart:convert';

import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/home/data/home_browse.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

RecentSearch _stay(String place, int day, {int guests = 2}) => RecentSearch(
  vertical: 'hotel',
  place: place,
  start: DateTime(2027, 2, day),
  end: DateTime(2027, 2, day + 2),
  party: guests,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<Object?> stored() async {
    final raw = await const FlutterSecureStorage().read(
      key: RecentSearches.storageKey,
    );
    return raw == null ? null : jsonDecode(raw);
  }

  test('keeps at most five, newest first, one entry per search', () async {
    final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
    for (final place in ['Belize', 'Lisbon', 'Toronto', 'Banff', 'Halifax']) {
      await recents.add(_stay(place, 6));
    }
    await recents.add(_stay(' belize ', 6));
    await recents.add(_stay('Montréal', 6));
    expect(
      [for (final entry in recents.entries) entry.place],
      ['Montréal', ' belize ', 'Halifax', 'Banff', 'Toronto'],
    );
    expect(await stored(), hasLength(RecentSearches.limit));
    // Place, dates and party only.
    expect((await stored() as List).first, {
      'vertical': 'hotel',
      'place': 'Montréal',
      'start': '2027-02-06',
      'end': '2027-02-08',
      'party': 2,
    });

    // A different party or date is a different search.
    await recents.add(_stay('Halifax', 6, guests: 3));
    expect(recents.entries.first.party, 3);
    expect(recents.entries.where((e) => e.place == 'Halifax'), hasLength(2));
  });

  test(
    'an entry whose start date has passed drops when the list is read',
    () async {
      var today = DateTime(2027, 1, 7, 9);
      final recents = RecentSearches(clock: () => today);
      await recents.add(_stay('Belize', 6));
      await recents.add(
        RecentSearch(
          vertical: 'flight',
          place: 'YYZ-BZE',
          start: DateTime(2027, 3, 1),
          party: 1,
        ),
      );
      expect(await recents.load(), hasLength(2));

      today = DateTime(2027, 2, 7, 9);
      final kept = await recents.load();
      expect([for (final entry in kept) entry.place], ['YYZ-BZE']);
      expect(await stored(), hasLength(1));
      expect((await stored() as List).single, {
        'vertical': 'flight',
        'place': 'YYZ-BZE',
        'start': '2027-03-01',
        'party': 1,
      });

      // A search that already started is not kept at all.
      await recents.add(_stay('Banff', 1));
      expect([for (final entry in recents.entries) entry.place], ['YYZ-BZE']);
    },
  );

  test('each entry can be removed, and clear forgets them all', () async {
    final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
    await recents.add(_stay('Belize', 6));
    await recents.add(_stay('Lisbon', 10));
    await recents.remove(_stay('Belize', 6));
    expect([for (final entry in recents.entries) entry.place], ['Lisbon']);
    await recents.remove(_stay('Lisbon', 10));
    expect(recents.entries, isEmpty);
    expect(await stored(), isNull);

    await recents.add(_stay('Lisbon', 10));
    await recents.clear();
    expect(recents.entries, isEmpty);
    expect(await stored(), isNull);
  });

  test('damaged or unreadable records read as no entries', () async {
    FlutterSecureStorage.setMockInitialValues({
      RecentSearches.storageKey: 'not json',
    });
    final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
    expect(await recents.load(), isEmpty);

    FlutterSecureStorage.setMockInitialValues({
      RecentSearches.storageKey: jsonEncode([
        {'vertical': 'hotel', 'place': 'Belize', 'start': '2027-02-06'},
        {'vertical': 'hotel', 'place': 'No date'},
        {
          'vertical': 'hotel',
          'place': 'Bad end',
          'start': '2027-02-06',
          'end': 'x',
        },
        {
          'vertical': 'hotel',
          'place': 'Bad party',
          'start': '2027-02-06',
          'party': '2',
        },
        'not a map',
      ]),
    });
    final kept = await recents.load();
    expect([for (final entry in kept) entry.place], ['Belize']);
    expect(kept.single.end, isNull);
    expect(kept.single.party, isNull);
  });

  test('secure storage that is unavailable keeps nothing and blocks '
      'nothing', () async {
    final recents = RecentSearches(
      storage: const _BrokenStorage(),
      clock: () => DateTime(2027, 1, 7, 9),
    );
    expect(await recents.load(), isEmpty);
    await recents.add(_stay('Belize', 6));
    expect(recents.entries, hasLength(1));
    await recents.remove(_stay('Belize', 6));
    await recents.add(_stay('Belize', 6));
    await recents.clear();
    expect(recents.entries, isEmpty);
  });

  test('signing out clears them, and so does a session the server ended '
      '(PM decision 69)', () async {
    final transport = FakeTransport();
    final session = await testSession(
      transport: transport,
      signedInAs: 'traveler_A',
    );
    final recents = RecentSearches(
      clock: () => DateTime(2027, 1, 7, 9),
      clearOnSignOut: session,
    );
    addTearDown(recents.dispose);
    await recents.add(_stay('Belize', 6));

    // The server ends the session (401): the next traveler on this
    // device never sees them.
    transport.on(
      'GET',
      '/v1/trips',
      (_) => throw const TravelFailure('unauthorized', status: 401),
    );
    await expectLater(session.api.client.trips(), throwsA(anything));
    await pumpEventQueue();
    expect(session.alias, isNull);
    expect(session.ended, isTrue);
    expect(recents.entries, isEmpty);
    expect(await stored(), isNull);
    expect(await recents.load(), isEmpty);

    // Signing in, searching and then signing out clears them too.
    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
    await session.signIn('traveler_A');
    await recents.add(_stay('Lisbon', 8));
    expect(await recents.load(), hasLength(1));
    transport.on('DELETE', '/v1/session', (_) => <String, dynamic>{});
    await session.signOut();
    await pumpEventQueue();
    expect(recents.entries, isEmpty);
    expect(await stored(), isNull);
  });

  test('signing in keeps them: only a sign-out clears them', () async {
    final transport = FakeTransport();
    final session = await testSession(transport: transport);
    final recents = RecentSearches(
      clock: () => DateTime(2027, 1, 7, 9),
      clearOnSignOut: session,
    );
    addTearDown(recents.dispose);
    await recents.add(_stay('Belize', 6));
    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
    await session.signIn('traveler_A');
    await pumpEventQueue();
    expect(session.alias, 'traveler_A');
    expect([for (final entry in recents.entries) entry.place], ['Belize']);
    expect(await stored(), hasLength(1));
  });

  test('a search kept while the traveler signs out is not brought back by '
      'a read that started before the sign-out', () async {
    final transport = FakeTransport();
    final session = await testSession(
      transport: transport,
      signedInAs: 'traveler_A',
    );
    final storage = _HeldStorage();
    final recents = RecentSearches(
      storage: storage,
      clock: () => DateTime(2027, 1, 7, 9),
      clearOnSignOut: session,
    );
    addTearDown(recents.dispose);
    await recents.add(_stay('Belize', 6));

    // The next read answers with what was stored, then waits.
    storage.hold();
    final adding = recents.add(_stay('Lisbon', 8));
    final removing = recents.remove(_stay('Belize', 6));
    await pumpEventQueue();
    transport.on('DELETE', '/v1/session', (_) => <String, dynamic>{});
    await session.signOut();
    await pumpEventQueue();
    storage.release();
    await adding;
    await removing;
    await pumpEventQueue();
    expect(recents.entries, isEmpty);
    expect(await stored(), isNull);
    expect(await recents.load(), isEmpty);
  });

  test('the app keeps recent searches on the device it runs on', () async {
    final session = await testSession();
    final services = AppServices.live(session);
    expect(services.recentSearches, isNotNull);
    expect(services.homeBrowse, isA<ApiHomeBrowse>());
    expect(testServices(session).recentSearches, isNull);
  });
}

class _BrokenStorage implements FlutterSecureStorage {
  const _BrokenStorage();

  static PlatformException get _error =>
      PlatformException(code: 'unavailable', message: 'synthetic');

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw _error;

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw _error;

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw _error;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The device's secure storage, with reads that can be held after they have
/// read: a read started before a sign-out answers with what was stored then.
class _HeldStorage implements FlutterSecureStorage {
  _HeldStorage();

  static const _real = FlutterSecureStorage();
  Completer<void>? _gate;

  void hold() => _gate = Completer<void>();

  void release() => _gate?.complete();

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    final value = await _real.read(key: key);
    await _gate?.future;
    return value;
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => _real.write(key: key, value: value);

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => _real.delete(key: key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
