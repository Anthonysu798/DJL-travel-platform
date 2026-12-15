// Stripe card entry at checkout (contract v1.2.5, GET /v1/payment-config).
// The Stripe SDK is replaced by a fake: no network, no account, no card data.
// The card field renders only in Stripe mode; without card payments (every
// other test and the synthetic builds) checkout keeps the mock options.

import 'dart:async';

import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/data/card_payments.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/fixtures.dart';

const _cardFieldKey = ValueKey('fake-card-field');

class FakeCardPayments implements CardPayments {
  FakeCardPayments(this.result, {this.stepUpPasses = true});

  final PaymentMode result;
  final bool stepUpPasses;
  final created = <String>[];
  final secrets = <String>[];
  ValueChanged<bool>? complete;
  bool? enabled;
  Completer<bool>? holdStepUp;
  Completer<String>? holdToken;

  @override
  Future<PaymentMode> mode() async => result;

  @override
  Widget cardField({
    required bool enabled,
    required ValueChanged<bool> onCompleteChanged,
  }) {
    this.enabled = enabled;
    complete = onCompleteChanged;
    return const SizedBox(key: _cardFieldKey, height: 48);
  }

  @override
  Future<String> createPaymentMethod() async {
    final id = 'pm_fake_${created.length + 1}';
    created.add(id);
    return holdToken?.future ?? Future.value(id);
  }

  @override
  Future<bool> completeStepUp(String clientSecret) async {
    secrets.add(clientSecret);
    return holdStepUp?.future ?? Future.value(stepUpPasses);
  }
}

TravelFailure stepUp() => TravelFailure.fromResponse(402, {
  'error': {
    'code': 'PAYMENT_STEP_UP_REQUIRED',
    'message': 'Complete the card verification and retry.',
    'clientSecret': 'pi_123_secret_456',
  },
});

void main() {
  late FakeTransport transport;
  late TravelerSession session;

  Future<AppServices> setUp(WidgetTester tester, {CardPayments? cards}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.reset);
    transport = FakeTransport();
    session = await testSession(transport: transport, signedInAs: 'traveler_A');
    final services = testServices(session);
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: CheckoutPage(
          session: session,
          repository: services.checkout,
          offer: hotelOffer,
          showDemoProfiles: true,
          cardPayments: cards,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return services;
  }

  Finder payButton() => action('Pay USD 316.00', kind: ActionKind.primary);
  bool payEnabled(WidgetTester tester) =>
      tester.widget<FilledButton>(payButton()).onPressed != null;

  Future<void> consent(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
  }

  testWidgets('without card payments checkout keeps the mock options and '
      'never shows a card field', (tester) async {
    await setUp(tester);
    expect(find.text('Mock payment method'), findsWidgets);
    expect(find.byKey(_cardFieldKey), findsNothing);
    expect(find.text(CardPaymentCopy.heading), findsNothing);
  });

  testWidgets('mock mode from the API keeps the mock options', (tester) async {
    final cards = FakeCardPayments(PaymentMode.mock);
    await setUp(tester, cards: cards);
    expect(find.text('Mock payment method'), findsWidgets);
    expect(find.byKey(_cardFieldKey), findsNothing);
  });

  testWidgets('stripe mode shows the card field and no test options; Pay '
      'waits for a complete card and the consent', (tester) async {
    final cards = FakeCardPayments(PaymentMode.stripe);
    await setUp(tester, cards: cards);
    expect(find.byKey(_cardFieldKey), findsOneWidget);
    expect(find.text(CardPaymentCopy.heading), findsOneWidget);
    expect(find.text('Mock payment method'), findsNothing);
    expect(find.text('Approved test payment'), findsNothing);
    expect(cards.enabled, isTrue);
    await consent(tester);
    expect(payEnabled(tester), isFalse);
    cards.complete!(true);
    await tester.pump();
    expect(payEnabled(tester), isTrue);
  });

  testWidgets('stripe mode pays with the PaymentMethod id only', (
    tester,
  ) async {
    final cards = FakeCardPayments(PaymentMode.stripe);
    await setUp(tester, cards: cards);
    Map<String, dynamic>? sent;
    transport.on('POST', '/v1/bookings', (request) {
      sent = request.body;
      return trip().toJson();
    });
    transport.on('GET', '/v1/trips/synthetic-trip', (_) => trip().toJson());
    cards.complete!(true);
    await consent(tester);
    await tester.tap(payButton());
    await tester.pumpAndSettle();
    expect(sent, {
      'quoteId': 'synthetic-quote',
      'paymentToken': 'pm_fake_1',
      'acceptedTotalMinor': 31600,
    });
    expect(find.text('Trip receipt'), findsOneWidget);
  });

  testWidgets('a 3-D Secure step-up runs handleNextAction with the client '
      'secret, then resubmits the same purchase under the same key', (
    tester,
  ) async {
    final cards = FakeCardPayments(PaymentMode.stripe);
    await setUp(tester, cards: cards);
    final sent = <({Map<String, dynamic>? body, String? key})>[];
    transport.on('POST', '/v1/bookings', (request) {
      sent.add((body: request.body, key: request.headers['Idempotency-Key']));
      if (sent.length == 1) throw stepUp();
      return trip().toJson();
    });
    transport.on('GET', '/v1/trips/synthetic-trip', (_) => trip().toJson());
    cards.complete!(true);
    await consent(tester);
    await tester.tap(payButton());
    await tester.pumpAndSettle();
    expect(cards.secrets, ['pi_123_secret_456']);
    expect(sent, hasLength(2));
    expect(sent[1].body, sent[0].body);
    expect(sent[1].key, sent[0].key);
    expect(sent[0].body!['paymentToken'], 'pm_fake_1');
    expect(cards.created, ['pm_fake_1']);
    expect(find.text('Trip receipt'), findsOneWidget);
    expect(find.textContaining('pi_123'), findsNothing);
  });

  for (final bank in [false, true]) {
    testWidgets(
      'account switch during card authorization cannot submit for B, bank=$bank',
      (tester) async {
        final cards = FakeCardPayments(PaymentMode.stripe);
        if (bank) {
          cards.holdStepUp = Completer<bool>();
        } else {
          cards.holdToken = Completer<String>();
        }
        await setUp(tester, cards: cards);
        var submissions = 0;
        transport
          ..on('DELETE', '/v1/session', (_) => <String, dynamic>{})
          ..on('POST', '/v1/session', (_) => sessionJson('traveler_B'))
          ..on('POST', '/v1/bookings', (_) {
            submissions++;
            if (bank && submissions == 1) throw stepUp();
            return trip().toJson();
          });
        cards.complete!(true);
        await consent(tester);
        await tester.tap(payButton());
        await tester.pump(const Duration(milliseconds: 100));
        expect(cards.created, hasLength(1));
        expect(cards.secrets, hasLength(bank ? 1 : 0));
        await session.signOut();
        await tester.pump();
        expect(await session.signIn('traveler_B'), isTrue);
        await tester.pump();
        cards.holdStepUp?.complete(true);
        cards.holdToken?.complete('pm_fake_1');
        await tester.pumpAndSettle();
        expect(submissions, bank ? 1 : 0);
        expect(session.pendingPurchase, isNull);
        expect(find.text('Trip receipt'), findsNothing);
        expect(payEnabled(tester), isFalse);
      },
    );
  }

  testWidgets('a step-up the bank refuses books nothing and says so', (
    tester,
  ) async {
    final cards = FakeCardPayments(PaymentMode.stripe, stepUpPasses: false);
    await setUp(tester, cards: cards);
    var purchases = 0;
    transport.on('POST', '/v1/bookings', (_) {
      purchases++;
      throw stepUp();
    });
    cards.complete!(true);
    await consent(tester);
    await tester.tap(payButton());
    await tester.pumpAndSettle();
    expect(purchases, 1);
    expect(find.text(CardPaymentCopy.stepUpRefused), findsOneWidget);
    expect(find.text('Trip receipt'), findsNothing);
    expect(find.text('Complete test verification'), findsNothing);
  });

  testWidgets('an unavailable payments provider shows a notice and holds Pay', (
    tester,
  ) async {
    final cards = FakeCardPayments(PaymentMode.unavailable);
    await setUp(tester, cards: cards);
    expect(find.text(CardPaymentCopy.unavailable), findsOneWidget);
    expect(find.byKey(_cardFieldKey), findsNothing);
    expect(find.text('Mock payment method'), findsNothing);
    await consent(tester);
    expect(payEnabled(tester), isFalse);
  });

  test('the step-up client secret is read only from a 402 '
      'payment_step_up_required with the documented shape', () {
    expect(stepUp().clientSecret, 'pi_123_secret_456');
    expect(stepUp().message, isNot(contains('pi_123')));
    expect(stepUp().toString(), isNot(contains('pi_123')));
    TravelFailure with_(int status, String code, Object secret) =>
        TravelFailure.fromResponse(status, {
          'error': {'code': code, 'message': 'x', 'clientSecret': secret},
        });
    expect(
      with_(402, 'PAYMENT_DECLINED', 'pi_1_secret_2').clientSecret,
      isNull,
    );
    expect(
      with_(400, 'PAYMENT_STEP_UP_REQUIRED', 'pi_1_secret_2').clientSecret,
      isNull,
    );
    expect(
      with_(402, 'PAYMENT_STEP_UP_REQUIRED', 'pi_1 secret').clientSecret,
      isNull,
    );
    expect(with_(402, 'PAYMENT_STEP_UP_REQUIRED', 42).clientSecret, isNull);
  });
}
