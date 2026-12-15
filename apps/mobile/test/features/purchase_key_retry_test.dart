import 'dart:async';
import 'dart:convert';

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

/// PM decision 23 (mobile half): the stored purchase key is kept on a 401 or
/// 403 and on a traveler-field refusal of a same-key retry, so a booking an
/// earlier request with that key may have made is replayed, never made
/// twice. A definitive refusal (QUOTE_EXPIRED) still lets the key go.

const _storageKey = 'djl.purchase.http://127.0.0.1:4300.traveler_A';

TravelFailure _refusal(int status, String code, {String? field, String? m}) =>
    TravelFailure.fromResponse(status, {
      'error': {'code': code, 'message': m ?? 'x', 'field': ?field},
    });

final _invalidEmail = _refusal(
  400,
  'INVALID_TRAVELER',
  field: 'contactEmail',
  m: 'Enter a valid contact email.',
);

const _purchase = Purchase(
  quoteId: 'synthetic-quote',
  paymentToken: 'tok_mock_success',
  acceptedTotalMinor: 31600,
  passengerName: 'Synthetic Traveler',
  contactEmail: 'traveler@example.test',
);

void main() {
  group('keepsPurchaseKey', () {
    test('first request: only an unknown outcome, 401 or 403 keeps it', () {
      bool keeps(TravelFailure problem) =>
          keepsPurchaseKey(problem, retrying: false);
      expect(keeps(const TravelFailure('offline', uncertain: true)), isTrue);
      expect(keeps(_refusal(503, 'SERVICE_BUSY')), isTrue);
      expect(keeps(_refusal(401, 'UNAUTHORIZED')), isTrue);
      expect(keeps(_refusal(403, 'FORBIDDEN')), isTrue);
      // A first request's own refusals: nothing was booked with the key.
      expect(keeps(_invalidEmail), isFalse);
      expect(keeps(_refusal(429, 'RATE_LIMITED')), isFalse);
      expect(keeps(_refusal(409, 'QUOTE_EXPIRED')), isFalse);
      expect(keeps(_refusal(402, 'PAYMENT_DECLINED')), isFalse);
      expect(keeps(_refusal(400, 'VALIDATION')), isFalse);
    });

    test('same-key retry: traveler fields and rate limits keep it too', () {
      bool keeps(TravelFailure problem) =>
          keepsPurchaseKey(problem, retrying: true);
      expect(keeps(_refusal(401, 'UNAUTHORIZED')), isTrue);
      expect(keeps(_refusal(403, 'FORBIDDEN')), isTrue);
      expect(keeps(_invalidEmail), isTrue);
      expect(keeps(_refusal(400, 'INVALID_TRAVELER')), isTrue);
      expect(
        keeps(_refusal(400, 'VALIDATION', field: 'passengerName')),
        isTrue,
      );
      expect(keeps(_refusal(429, 'RATE_LIMITED')), isTrue);
      // Definitive: nothing was booked with the key.
      expect(keeps(_refusal(409, 'QUOTE_EXPIRED')), isFalse);
      expect(keeps(_refusal(409, 'PRICE_CHANGED')), isFalse);
      expect(keeps(_refusal(402, 'PAYMENT_DECLINED')), isFalse);
      // A field that is not a traveler field.
      expect(keeps(_refusal(400, 'VALIDATION', field: 'quoteId')), isFalse);
    });
  });

  group('TravelerSession.submit', () {
    late FakeTransport transport;
    late TravelerSession session;
    late List<Object Function()> answers;

    List<String> sentKeys() => [
      for (final request in transport.requests)
        if (request.uri.path == '/v1/bookings')
          request.headers['Idempotency-Key']!,
    ];

    Future<String?> stored() =>
        const FlutterSecureStorage().read(key: _storageKey);

    setUp(() async {
      transport = FakeTransport();
      session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      answers = [];
      transport.on('POST', '/v1/bookings', (_) {
        final answer = answers.removeAt(0)();
        if (answer is TravelFailure) throw answer;
        return answer;
      });
    });

    /// A first request whose answer was lost: the key is pending.
    Future<SubmittedPurchase> lostFirstRequest() async {
      final submitted = SubmittedPurchase.start(_purchase);
      answers.add(() => const TravelFailure('offline', uncertain: true));
      await expectLater(
        session.submit(submitted),
        throwsA(isA<TravelFailure>()),
      );
      expect(session.pendingPurchase?.key, submitted.key);
      return submitted;
    }

    test(
      'a same-key retry refused on a traveler field keeps the key',
      () async {
        final submitted = await lostFirstRequest();
        answers.add(() => _invalidEmail);
        await expectLater(
          session.submit(submitted),
          throwsA(
            isA<TravelFailure>().having(
              (f) => f.code,
              'code',
              'invalid_traveler',
            ),
          ),
        );
        expect(session.pendingPurchase?.key, submitted.key);
        expect(await stored(), contains(submitted.key));
        // The next retry still sends the same key, and the server's replay
        // ends it.
        answers.add(() => trip().toJson());
        await session.submit(submitted);
        expect(sentKeys(), [submitted.key, submitted.key, submitted.key]);
        expect(session.pendingPurchase, isNull);
        expect(await stored(), isNull);
      },
    );

    test('a same-key retry refused with 403 keeps the key', () async {
      final submitted = await lostFirstRequest();
      answers.add(() => _refusal(403, 'FORBIDDEN'));
      await expectLater(
        session.submit(submitted),
        throwsA(isA<TravelFailure>()),
      );
      expect(session.pendingPurchase?.key, submitted.key);
      expect(await stored(), contains(submitted.key));
    });

    test('a same-key retry refused with 429 keeps the key', () async {
      final submitted = await lostFirstRequest();
      answers.add(() => _refusal(429, 'RATE_LIMITED'));
      await expectLater(
        session.submit(submitted),
        throwsA(isA<TravelFailure>()),
      );
      expect(session.pendingPurchase?.key, submitted.key);
    });

    for (final refusal in [
      const TravelFailure('profile_mismatch'),
      _refusal(409, 'NOT_SUPPORTED'),
    ]) {
      test(
        'a different backend cannot resolve a pending attempt (${refusal.code})',
        () async {
          final submitted = await lostFirstRequest();
          answers.add(() => refusal);
          await expectLater(
            session.submit(submitted),
            throwsA(isA<TravelFailure>()),
          );
          expect(session.pendingPurchase?.key, submitted.key);
          expect(await stored(), contains(submitted.key));
          answers.add(() => trip().toJson());
          await session.submit(submitted);
          expect(sentKeys(), List.filled(3, submitted.key));
          expect(await stored(), isNull);
        },
      );
    }

    test('a same-key retry answered 401 keeps the stored key for the next '
        'sign-in', () async {
      final submitted = await lostFirstRequest();
      answers.add(() => _refusal(401, 'UNAUTHORIZED'));
      await expectLater(
        session.submit(submitted),
        throwsA(isA<TravelFailure>()),
      );
      await pumpEventQueue();
      // The session ended (PM decision 15), but the stored key stays for
      // this account.
      expect(session.alias, isNull);
      final saved = await stored();
      expect(saved, isNotNull);
      expect(
        (jsonDecode(saved!) as Map<String, dynamic>)['key'],
        submitted.key,
      );
      expect(await session.signIn('traveler_A'), isTrue);
      expect(session.pendingPurchase?.key, submitted.key);
    });

    test(
      'a first request refused on a traveler field lets the key go',
      () async {
        answers.add(() => _invalidEmail);
        await expectLater(
          session.submit(SubmittedPurchase.start(_purchase)),
          throwsA(isA<TravelFailure>()),
        );
        expect(session.pendingPurchase, isNull);
        expect(await stored(), isNull);
      },
    );

    test('a first request refused with 403 keeps the key', () async {
      final submitted = SubmittedPurchase.start(_purchase);
      answers.add(() => _refusal(403, 'FORBIDDEN'));
      await expectLater(
        session.submit(submitted),
        throwsA(isA<TravelFailure>()),
      );
      expect(session.pendingPurchase?.key, submitted.key);
    });

    test('QUOTE_EXPIRED on a same-key retry releases the key', () async {
      final submitted = await lostFirstRequest();
      answers.add(() => _refusal(409, 'QUOTE_EXPIRED'));
      await expectLater(
        session.submit(submitted),
        throwsA(isA<TravelFailure>()),
      );
      expect(session.pendingPurchase, isNull);
      expect(await stored(), isNull);
    });
  });

  group('checkout recovery', () {
    late FakeTransport transport;
    late TravelerSession session;
    late List<Completer<Map<String, dynamic>>> answers;

    List<({String key, Map<String, dynamic>? body})> sent() => [
      for (final request in transport.requests)
        if (request.uri.path == '/v1/bookings')
          (key: request.headers['Idempotency-Key']!, body: request.body),
    ];

    /// Checkout pays once; the answer is lost, so the recovery screen shows
    /// "Retry same purchase".
    Future<void> lostPayment(WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 3200);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      transport = FakeTransport();
      session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      answers = [];
      transport.on('POST', '/v1/bookings', (_) {
        final answer = Completer<Map<String, dynamic>>();
        answers.add(answer);
        return answer.future;
      });
      final checkout = FakeCheckoutRepository();
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, checkout: checkout),
          home: CheckoutPage(
            session: session,
            repository: checkout,
            offer: hotelOffer,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        field('Contact email (optional)'),
        'traveler@example.test',
      );
      await tester.tap(find.byKey(const ValueKey('checkout-consent')));
      await tester.pump();
      await tester.tap(find.text('Pay USD 316.00'));
      await tester.pump();
      answers.single.completeError(
        const TravelFailure('offline', uncertain: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('Retry same purchase'), findsOneWidget);
    }

    testWidgets('a retry refused on a traveler field keeps the key and shows '
        'the field to correct; the corrected retry reuses the key', (
      tester,
    ) async {
      await lostPayment(tester);
      final key = sent().single.key;

      await tester.tap(find.text('Retry same purchase'));
      await tester.pump();
      answers.last.completeError(_invalidEmail);
      await tester.pumpAndSettle();

      // The key is kept and the page stays on recovery, never a fresh Pay.
      expect(session.pendingPurchase?.key, key);
      expect(find.text('Retry same purchase'), findsOneWidget);
      expect(find.textContaining('Pay USD'), findsNothing);
      // The email sent is shown again with the server's message under it.
      expect(find.text('traveler@example.test'), findsOneWidget);
      expect(find.text('Enter a valid contact email.'), findsOneWidget);

      await tester.enterText(
        field('Contact email (optional)'),
        'corrected@example.test',
      );
      await tester.tap(find.text('Retry same purchase'));
      await tester.pump();
      expect(sent(), hasLength(3));
      expect(sent().map((r) => r.key).toSet(), {key});
      expect(sent().last.body!['contactEmail'], 'corrected@example.test');
      expect(sent().last.body!['quoteId'], sent().first.body!['quoteId']);
      expect(
        sent().last.body!['acceptedTotalMinor'],
        sent().first.body!['acceptedTotalMinor'],
      );

      answers.last.complete(trip().toJson());
      await tester.pumpAndSettle();
      expect(session.pendingPurchase, isNull);
      expect(find.text('Trip receipt'), findsOneWidget);
    });

    testWidgets('an invalid correction is caught before it is sent', (
      tester,
    ) async {
      await lostPayment(tester);
      await tester.tap(find.text('Retry same purchase'));
      await tester.pump();
      answers.last.completeError(_invalidEmail);
      await tester.pumpAndSettle();

      await tester.enterText(field('Contact email (optional)'), 'not-an-email');
      await tester.tap(find.text('Retry same purchase'));
      await tester.pump();
      expect(sent(), hasLength(2));
      expect(session.pendingPurchase, isNotNull);
    });

    testWidgets('a retry answered 403 keeps the key on the recovery screen', (
      tester,
    ) async {
      await lostPayment(tester);
      final key = sent().single.key;
      await tester.tap(find.text('Retry same purchase'));
      await tester.pump();
      answers.last.completeError(_refusal(403, 'FORBIDDEN'));
      await tester.pumpAndSettle();
      expect(session.pendingPurchase?.key, key);
      expect(find.text('Retry same purchase'), findsOneWidget);
      expect(
        find.text('This item is not available to your account.'),
        findsOneWidget,
      );
      expect(find.textContaining('Pay USD'), findsNothing);
    });

    testWidgets('QUOTE_EXPIRED on the retry releases the key and asks for a '
        'fresh quote', (tester) async {
      await lostPayment(tester);
      await tester.tap(find.text('Retry same purchase'));
      await tester.pump();
      answers.last.completeError(_refusal(409, 'QUOTE_EXPIRED'));
      await tester.pumpAndSettle();
      expect(session.pendingPurchase, isNull);
      expect(find.text('Retry same purchase'), findsNothing);
      expect(
        find.text(
          'This offer expired. Request a fresh quote or choose another offer.',
        ),
        findsOneWidget,
      );
      expect(find.text('Request fresh quote'), findsOneWidget);
    });
  });
}
