import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/djl_travel.dart';
import 'package:djl_travel/features/checkout/data/internal_payments.dart';
import 'package:djl_travel/features/checkout/data/stripe_card_payments.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';

const _mock = {
  'profile': 'mock',
  'flights': true,
  'stays': true,
  'cars': true,
  'counterRentals': false,
};

void main() {
  test(
    'internal checkout only accepts a pinned mock API and has no card interface',
    () async {
      final fake = FakeTransport()
        ..on('GET', '/v1/capabilities', (_) => _mock)
        ..on('GET', '/v1/payment-config', (_) => {'provider': 'mock'});
      final unpinned = InternalMockPayments(
        TravelApi(transport: fake.transport),
      );
      expect(await unpinned.mode(), PaymentMode.unavailable);
      expect(fake.requests, isEmpty);
      final api = TravelApi(
        transport: fake.transport,
        requiredProfile: TravelProfile.mock,
      );
      final payments = InternalMockPayments(api);
      expect(await payments.mode(), PaymentMode.mock);
      fake.on('GET', '/v1/payment-config', (_) => {'provider': 'stripe'});
      expect(await payments.mode(), PaymentMode.unavailable);
      fake.on(
        'GET',
        '/v1/payment-config',
        (_) => throw const TravelFailure('offline'),
      );
      expect(await payments.mode(), PaymentMode.unavailable);
      await expectLater(
        payments.createPaymentMethod(),
        throwsA(isA<CardEntryFailure>()),
      );
      expect(await payments.completeStepUp('unavailable'), isFalse);
    },
  );

  test(
    'missing payment setup is never interpreted as permission to pay',
    () async {
      final fake = FakeTransport()
        ..on(
          'GET',
          '/v1/payment-config',
          (_) => throw const TravelFailure('not_found', status: 404),
        );
      final payments = StripeCardPayments(TravelApi(transport: fake.transport));
      expect(await payments.mode(), PaymentMode.unavailable);
      fake.on('GET', '/v1/payment-config', (_) => {'provider': 'mock'});
      expect(await payments.mode(), PaymentMode.mock);
    },
  );

  test('a mock build cannot use remote, mixed or host-owned credentials', () {
    expect(
      () => TravelApi(
        origin: Uri.parse('https://example.invalid'),
        requiredProfile: TravelProfile.mock,
      ),
      throwsA(isA<ApiEndpointError>()),
    );
    expect(
      () => DjlTravelModule(
        apiOrigin: Uri.parse('http://localhost'),
        namespace: 'test',
        internalMock: true,
        identity: () async => 'host',
      ),
      throwsArgumentError,
    );
  });

  test(
    'mock profile pins every request and validates the API before any write',
    () async {
      final fake = FakeTransport()
        ..on('GET', '/v1/capabilities', (_) => _mock)
        ..on(
          'POST',
          '/v1/session',
          (_) => {
            'audience': 'traveler',
            'role': 'traveler',
            'alias': 'traveler_A',
            'token': 'example',
          },
        )
        ..on('GET', '/v1/payment-config', (_) => {'provider': 'mock'});
      final api = TravelApi(
        transport: fake.transport,
        requiredProfile: TravelProfile.mock,
      );
      await Future.wait<Object>([
        api.client.signIn(
          const Login(alias: 'traveler_A', audience: 'traveler'),
        ),
        api.client.paymentConfig(),
      ]);
      expect(fake.requests.first.uri.path, '/v1/capabilities');
      expect(fake.requests.length, 3);
      for (final request in fake.requests) {
        expect(request.headers['X-DJL-Require-Profile'], 'mock');
      }
    },
  );

  test(
    'a revoked session cannot send a deferred authenticated request as another user',
    () async {
      final gate = Completer<Map<String, dynamic>>();
      final fake = FakeTransport()
        ..on('GET', '/v1/capabilities', (_) => gate.future);
      final api = TravelApi(
        transport: fake.transport,
        requiredProfile: TravelProfile.mock,
      )..token = 'first';
      final attempt = api.client.currentSession();
      api.token = 'other';
      gate.complete(_mock);
      await expectLater(attempt, throwsA(isA<TravelFailure>()));
      expect(fake.requests.map((r) => r.uri.path), ['/v1/capabilities']);
    },
  );

  test(
    'offline, incomplete and mixed profiles refuse writes, then recover on a valid answer',
    () async {
      final fake = FakeTransport();
      final api = TravelApi(
        transport: fake.transport,
        requiredProfile: TravelProfile.mock,
      );
      for (final result in [
        <String, dynamic>{},
        {..._mock, 'profile': 'sandbox'},
        {..._mock, 'counterRentals': true},
        {..._mock, 'flights': false},
      ]) {
        fake.on('GET', '/v1/capabilities', (_) => result);
        await expectLater(api.client.signOut(), throwsA(isA<TravelFailure>()));
      }
      fake.on(
        'GET',
        '/v1/capabilities',
        (_) => throw const TravelFailure('offline'),
      );
      await expectLater(api.client.signOut(), throwsA(isA<TravelFailure>()));
      expect(fake.requests.every((r) => r.method == 'GET'), isTrue);
      fake.on('GET', '/v1/capabilities', (_) => _mock);
      fake.on(
        'GET',
        '/v1/payment-config',
        (_) => {'provider': 'stripe', 'publishableKey': 'pk_test_x'},
      );
      final payments = StripeCardPayments(api);
      expect(await payments.mode(), PaymentMode.unavailable);
      fake.on('GET', '/v1/payment-config', (_) => {'provider': 'mock'});
      expect(await payments.mode(), PaymentMode.mock);
    },
  );
}
