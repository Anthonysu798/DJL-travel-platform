import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('light body text uses the readable ink token', () {
    final theme = TravelTheme.light();
    expect(theme.textTheme.bodyMedium?.color, TravelTheme.ink);
    expect(theme.textTheme.bodyLarge?.color, TravelTheme.ink);
  });

  test(
    'a purchase resumes with the same key and inputs across process restart',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const trip = Trip(
        id: 'example-trip',
        kind: 'hotel',
        title: 'Synthetic stay',
        status: 'pending',
        supplierStatus: 'pending',
        paymentStatus: 'authorized',
        riskStatus: 'allow',
        currency: 'USD',
        totalMinor: 32000,
        refundedMinor: 0,
        version: 1,
        terms: 'Refundable',
        details: {},
      );
      final keys = <String>[];
      final bodies = <Map<String, dynamic>?>[];
      final origin = Uri.parse('http://127.0.0.1:4300');
      Future<Map<String, dynamic>> transport(
        String method,
        String path,
        Map<String, dynamic>? body,
        Map<String, String> headers,
      ) async {
        if (path == '/v1/session') {
          return {
            'token': 'synthetic-session',
            'alias': method == 'GET' ? 'traveler_A' : body!['alias'],
            'role': 'traveler',
            'audience': 'traveler',
          };
        }
        keys.add(headers['Idempotency-Key']!);
        bodies.add(body);
        if (keys.length == 1) {
          throw const TravelFailure('offline', uncertain: true);
        }
        return trip.toJson();
      }

      final first = TravelerSession(
        TravelApi(origin: origin, transport: transport),
      );
      await first.restore();
      expect(await first.signIn('traveler_A'), isTrue);
      final submitted = SubmittedPurchase.start(
        const Purchase(
          quoteId: 'fixture-quote',
          paymentToken: 'tok_mock_success',
          acceptedTotalMinor: 32000,
          passengerName: 'Example Traveler',
        ),
      );
      await expectLater(first.submit(submitted), throwsA(isA<TravelFailure>()));

      final restarted = TravelerSession(
        TravelApi(origin: origin, transport: transport),
      );
      await restarted.restore();
      expect(restarted.alias, 'traveler_A');
      final resumed = await restarted.submit(restarted.pendingPurchase!);
      expect(resumed.id, trip.id);
      expect(keys, [submitted.key, submitted.key]);
      expect(bodies[0], bodies[1]);
      expect(restarted.pendingPurchase, isNull);
    },
  );

  test('a decline clears the pending attempt for a new test payment', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final session = TravelerSession(
      TravelApi(
        transport: (method, path, body, headers) async {
          if (path == '/v1/session') {
            return {
              'token': 'synthetic-session',
              'alias': 'traveler_A',
              'role': 'traveler',
              'audience': 'traveler',
            };
          }
          throw const TravelFailure('payment_declined', status: 402);
        },
      ),
    );

    await session.restore();
    expect(await session.signIn('traveler_A'), isTrue);
    await expectLater(
      session.submit(
        SubmittedPurchase.start(
          const Purchase(
            quoteId: 'fixture-quote',
            paymentToken: 'tok_mock_decline',
            acceptedTotalMinor: 100,
          ),
        ),
      ),
      throwsA(isA<TravelFailure>()),
    );
    expect(session.pendingPurchase, isNull);
  });
}
