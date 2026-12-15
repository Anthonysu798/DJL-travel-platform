import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

/// PM decision 14 (mobile): a stored purchase idempotency key is never
/// discarded at a client-side quote expiry while a purchase with that key may
/// have been sent. Only the server decides (same-key replay, or
/// QUOTE_EXPIRED, which is definitive and lets the key go).

const _deadline = '2027-02-05T15:00:00.000Z';
final _tenBefore = DateTime.parse(
  _deadline,
).subtract(const Duration(minutes: 10)).toLocal();
const _free = {
  'tier': 'free',
  'feeMinor': 0,
  'deadlineAt': _deadline,
  'lateFeeMinor': 1500,
};
const _genericCarTerms =
    'Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs USD 15.00.';

/// The server bounds the quote's expiry at the free deadline.
const _boundedQuote = Quote(
  id: 'synthetic-car-quote',
  offerId: 'car-refundable',
  currency: 'USD',
  totalMinor: 13221,
  expiresAt: _deadline,
  terms: _genericCarTerms,
);

const _pendingKey = 'djl.purchase.http://127.0.0.1:4300.traveler_A';
const _expired =
    'This offer expired. Request a fresh quote or choose another offer.';

void main() {
  late FakeTransport transport;
  late TravelerSession session;
  late List<Completer<Map<String, dynamic>>> answers;

  List<String> sentKeys() => [
    for (final request in transport.requests)
      if (request.uri.path == '/v1/bookings')
        request.headers['Idempotency-Key']!,
  ];

  Future<void> pumpCheckout(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 5200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    transport = FakeTransport();
    session = await testSession(transport: transport, signedInAs: 'traveler_A');
    answers = [];
    transport.on('POST', '/v1/bookings', (_) {
      final answer = Completer<Map<String, dynamic>>();
      answers.add(answer);
      return answer.future;
    });
    final checkout = FakeCheckoutRepository(
      onQuote: (_) async => _boundedQuote,
      cancellation: CancellationStatus.fromJson(_free),
    );
    await tester.pumpWidget(
      TestApp(
        services: testServices(session, today: _tenBefore, checkout: checkout),
        home: CheckoutPage(
          session: session,
          repository: checkout,
          offer: carOfferWith(
            details: {...carDetails(), 'cancellation': _free},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.enterText(field('Lead driver name'), 'Synthetic Driver');
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
    await tester.tap(find.text('Pay USD 132.21'));
    await tester.pump();
  }

  Future<String?> storedPurchase() =>
      const FlutterSecureStorage().read(key: _pendingKey);

  testWidgets('the key survives the deadline while the payment is in flight '
      'and an uncertain answer, and the retry reuses it', (tester) async {
    await pumpCheckout(tester);
    expect(sentKeys(), hasLength(1));
    final key = sentKeys().single;
    expect(session.pendingPurchase?.key, key);

    // The quote's deadline passes while the payment is being checked.
    await tester.pump(const Duration(minutes: 10));
    await tester.pump();
    expect(session.pendingPurchase?.key, key);
    expect(await storedPurchase(), contains(key));
    // The summary still on screen reads the ended tier as late (decision 8).
    expect(find.text(_genericCarTerms), findsNothing);
    expect(find.textContaining('Free cancellation ended at'), findsOneWidget);
    expect(find.text('Checking payment'), findsOneWidget);

    // The answer is lost (timeout): the outcome is unknown.
    answers.single.completeError(
      const TravelFailure('offline', uncertain: true),
    );
    await tester.pump();
    await tester.pump();
    expect(session.pendingPurchase?.key, key);
    expect(await storedPurchase(), contains(key));
    expect(find.text('Retry same purchase'), findsOneWidget);
    expect(find.textContaining('Pay USD'), findsNothing);
    expect(find.text(_expired), findsNothing);

    // Waiting longer on the recovery screen does not drop the key either.
    await tester.pump(const Duration(hours: 1));
    expect(session.pendingPurchase?.key, key);

    // The retry sends the same key; the server's same-key replay books it.
    await tester.tap(find.text('Retry same purchase'));
    await tester.pump();
    expect(sentKeys(), [key, key]);
    answers.last.complete(carTrip().toJson());
    await tester.pumpAndSettle();
    expect(session.pendingPurchase, isNull);
    expect(await storedPurchase(), isNull);
    expect(find.text('Trip receipt'), findsOneWidget);
  });

  testWidgets('only the server expires a sent purchase: QUOTE_EXPIRED lets '
      'the key go and asks for a fresh quote', (tester) async {
    await pumpCheckout(tester);
    final key = sentKeys().single;
    await tester.pump(const Duration(minutes: 10));
    answers.single.completeError(
      const TravelFailure('offline', uncertain: true),
    );
    await tester.pump();
    await tester.pump();
    expect(session.pendingPurchase?.key, key);

    await tester.tap(find.text('Retry same purchase'));
    await tester.pump();
    expect(sentKeys(), [key, key]);
    answers.last.completeError(
      TravelFailure.fromResponse(409, {
        'error': {'code': 'QUOTE_EXPIRED', 'message': 'x'},
      }),
    );
    await tester.pump();
    await tester.pump();
    expect(session.pendingPurchase, isNull);
    expect(await storedPurchase(), isNull);
    expect(find.text(_expired), findsOneWidget);
    expect(find.text('Request fresh quote'), findsOneWidget);
    expect(find.textContaining('Pay USD'), findsNothing);
  });

  testWidgets('a definitive refusal after the deadline expires the quote: no '
      'Pay button is offered again', (tester) async {
    await pumpCheckout(tester);
    await tester.pump(const Duration(minutes: 10));
    answers.single.completeError(
      TravelFailure.fromResponse(402, {
        'error': {'code': 'PAYMENT_DECLINED', 'message': 'x'},
      }),
    );
    await tester.pump();
    await tester.pump();
    expect(session.pendingPurchase, isNull);
    expect(find.textContaining('Pay USD'), findsNothing);
    expect(find.text(_expired), findsOneWidget);
    expect(find.text('Request fresh quote'), findsOneWidget);
  });
}
