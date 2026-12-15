import 'dart:async';
import 'dart:convert';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fixtures.dart';

const _origin = 'http://127.0.0.1:4300';
const _sessionKey = 'djl.session.$_origin';
const _attemptKey = 'djl.purchase.$_origin.traveler_A';
const _first = SubmittedPurchase(
  'first-attempt',
  Purchase(
    quoteId: 'one',
    paymentToken: 'tok_mock_success',
    acceptedTotalMinor: 200,
  ),
);
const _second = SubmittedPurchase(
  'second-attempt',
  Purchase(
    quoteId: 'two',
    paymentToken: 'tok_mock_success',
    acceptedTotalMinor: 300,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeTransport http;
  late TravelerSession session;
  const storage = FlutterSecureStorage();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    http = FakeTransport()
      ..on(
        'POST',
        '/v1/session',
        (request) => sessionJson(request.body!['alias'] as String),
      )
      ..on('DELETE', '/v1/session', (_) => <String, dynamic>{});
    session = TravelerSession(
      TravelApi(origin: Uri.parse(_origin), transport: http.transport),
    );
    addTearDown(session.dispose);
  });

  Future<void> seed() async {
    await storage.write(
      key: _sessionKey,
      value: jsonEncode(sessionJson('traveler_A')),
    );
    await storage.write(key: _attemptKey, value: jsonEncode(_first.toJson()));
  }

  for (final invalid in [
    {'alias': ''},
    {'alias': '  '},
    {'role': 'support'},
    {'audience': 'staff'},
    {'token': ' '},
  ]) {
    test(
      'invalid session fields are never persisted on sign-in $invalid',
      () async {
        http.on(
          'POST',
          '/v1/session/password',
          (_) => {...sessionJson('traveler_A'), ...invalid},
        );
        expect(
          await session.signInWithPassword('example@example.invalid', 'test'),
          isFalse,
        );
        expect(await storage.read(key: _sessionKey), isNull);
        expect(session.api.token, isNull);
      },
    );
  }

  test(
    'restore exposes neither bearer, identity nor private draft until server verification',
    () async {
      await seed();
      final pending = Completer<Map<String, dynamic>>();
      http.on('GET', '/v1/session', (_) => pending.future);
      final restoring = session.restore();
      await pumpEventQueue();
      expect(session.alias, isNull);
      expect(session.api.token, isNull);
      expect(session.pendingPurchase, isNull);
      final racingSignIn = session.signIn('traveler_B');
      pending.complete(sessionJson('traveler_A'));
      expect(await racingSignIn, isFalse);
      await restoring;
      expect(session.alias, 'traveler_A');
      expect(session.pendingPurchase?.key, _first.key);
    },
  );

  final responses = <String, Object>{
    'alias': sessionJson('traveler_B'),
    'role': {...sessionJson('traveler_A'), 'role': 'support'},
    'audience': {...sessionJson('traveler_A'), 'audience': 'staff'},
    'expired': const TravelFailure('unauthorized', status: 401),
    'offline': const TravelFailure('offline', uncertain: true),
  };
  for (final name in responses.keys) {
    test(
      'server verification failure $name keeps the prior draft private',
      () async {
        await seed();
        http.on('GET', '/v1/session', (_) {
          final response = responses[name]!;
          if (response is TravelFailure) throw response;
          return response;
        });
        await session.restore();
        expect(session.alias, isNull);
        expect(session.api.token, isNull);
        expect(session.pendingPurchase, isNull);
        expect(await session.signIn('traveler_B'), isTrue);
        expect(session.pendingPurchase, isNull);
        await session.signOut();
        expect(await session.signIn('traveler_A'), isTrue);
        expect(session.pendingPurchase?.key, _first.key);
      },
    );
  }

  test(
    'private history cannot appear during or after a refused restore',
    () async {
      await seed();
      await storage.write(
        key: RecentSearches.storageKey,
        value: jsonEncode([
          {
            'vertical': 'hotel',
            'place': 'Whistler',
            'start': '2027-02-02',
            'end': '2027-02-04',
            'party': 1,
          },
        ]),
      );
      final saved = RecentSearches(
        clock: () => DateTime(2027, 1),
        clearOnSignOut: session,
      );
      addTearDown(saved.dispose);
      final pending = Completer<Map<String, dynamic>>();
      http.on('GET', '/v1/session', (_) => pending.future);
      final restoring = session.restore();
      final load = saved.load();
      await pumpEventQueue();
      expect(saved.entries, isEmpty);
      pending.completeError(const TravelFailure('unauthorized', status: 401));
      await restoring;
      expect(await load, isEmpty);
      expect(await session.signIn('traveler_B'), isTrue);
      expect(await saved.load(), isEmpty);
    },
  );

  test(
    'sign-out hides the traveler and purchase immediately during a slow revoke',
    () async {
      final reply = Completer<Map<String, dynamic>>();
      http.on('DELETE', '/v1/session', (_) => reply.future);
      await session.restore();
      await session.signIn('traveler_A');
      final ended = session.signOut();
      await pumpEventQueue();
      expect(session.alias, isNull);
      expect(session.api.token, isNull);
      expect(await storage.read(key: _sessionKey), isNull);
      reply.complete({});
      await ended;
      expect(http.requests.last.method, 'DELETE');
    },
  );

  test(
    'late success cannot discard a newer unresolved purchase for the same traveler',
    () async {
      final reply = Completer<Map<String, dynamic>>();
      http.on('POST', '/v1/bookings', (_) => reply.future);
      await session.restore();
      await session.signIn('traveler_A');
      final old = session.submit(_first);
      await pumpEventQueue();
      await session.signOut();
      await session.signIn('traveler_A');
      http.on(
        'POST',
        '/v1/bookings',
        (_) => throw const TravelFailure('offline', uncertain: true),
      );
      await expectLater(session.submit(_second), throwsA(isA<TravelFailure>()));
      final refused = expectLater(old, throwsA(isA<TravelFailure>()));
      reply.complete(trip().toJson());
      await refused;
      expect(session.pendingPurchase?.key, _second.key);
      expect(await storage.read(key: _attemptKey), contains(_second.key));
    },
  );
}
