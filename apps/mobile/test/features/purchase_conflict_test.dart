import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

/// PM decision 24, with decision 29's key rule: a purchase answered 409
/// IDEMPOTENCY_CONFLICT or QUOTE_USED ends checkout in a terminal state like
/// the web's (the message, "Check My Trips" and "Back to results"), clears
/// the quote and Pay and never pays for that quote again there. The stored
/// purchase key is RELEASED, on a first request and on a same-key retry
/// alike (from checkout or My Trips), so the same account can then start
/// and pay for another offer on this device. Uncertain and denied outcomes
/// keep the key exactly as before.

const _storageKey = 'djl.purchase.http://127.0.0.1:4300.traveler_A';

TravelFailure _refusal(int status, String code) =>
    TravelFailure.fromResponse(status, {
      'error': {'code': code, 'message': 'x'},
    });

// PM decision 59: the API's own sentences (bookings/service.mjs), verbatim.
const _conflictMessage =
    'This purchase key already belongs to a different request.';
const _quoteUsedMessage =
    'This quote already belongs to a booking. Check My Trips.';

/// Another stay the same account buys after a conflict.
final _otherOffer = hotelOfferWith(
  id: 'mock-hotel-reef',
  title: 'Synthetic Reef Stay',
);
const _otherQuote = Quote(
  id: 'synthetic-quote-reef',
  offerId: 'mock-hotel-reef',
  currency: 'USD',
  totalMinor: 29900,
  expiresAt: '2027-01-01T00:00:00Z',
  terms: 'Synthetic nonrefundable terms.',
);

void main() {
  test('IDEMPOTENCY_CONFLICT has its own traveler message', () {
    expect(
      TravelFailure.messageForCode('idempotency_conflict'),
      _conflictMessage,
    );
    expect(_refusal(409, 'IDEMPOTENCY_CONFLICT').message, _conflictMessage);
    expect(_refusal(409, 'QUOTE_USED').message, _quoteUsedMessage);
  });

  test('both conflicts release the key on a first request and on a retry '
      '(PM decision 29)', () {
    for (final code in ['IDEMPOTENCY_CONFLICT', 'QUOTE_USED']) {
      final problem = _refusal(409, code);
      expect(keepsPurchaseKey(problem, retrying: false), isFalse, reason: code);
      expect(keepsPurchaseKey(problem, retrying: true), isFalse, reason: code);
    }
    // The other 409s let the key go too: nothing was booked with it.
    expect(
      keepsPurchaseKey(_refusal(409, 'QUOTE_EXPIRED'), retrying: false),
      isFalse,
    );
    expect(
      keepsPurchaseKey(_refusal(409, 'PRICE_CHANGED'), retrying: false),
      isFalse,
    );
    // Uncertain and denied outcomes still keep it, first try or retry.
    for (final retrying in [false, true]) {
      for (final problem in [
        const TravelFailure('offline', uncertain: true),
        _refusal(500, 'INTERNAL'),
        _refusal(503, 'UNAVAILABLE'),
        _refusal(401, 'UNAUTHORIZED'),
        _refusal(403, 'FORBIDDEN'),
      ]) {
        expect(
          keepsPurchaseKey(problem, retrying: retrying),
          isTrue,
          reason: '${problem.code} retrying=$retrying',
        );
      }
    }
  });

  test(
    'TravelerSession.submit: a conflict releases the stored key, a later '
    'purchase with a new key is sent, and an uncertain one keeps its key',
    () async {
      final transport = FakeTransport();
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      final outcomes = <Object>[
        _refusal(409, 'IDEMPOTENCY_CONFLICT'),
        const TravelFailure('offline', uncertain: true),
      ];
      transport.on('POST', '/v1/bookings', (_) {
        if (outcomes.isNotEmpty) throw outcomes.removeAt(0);
        return trip().toJson();
      });
      SubmittedPurchase start(String quote) => SubmittedPurchase.start(
        Purchase(
          quoteId: quote,
          paymentToken: 'tok_mock_success',
          acceptedTotalMinor: 31600,
        ),
      );

      await expectLater(
        session.submit(start('synthetic-quote')),
        throwsA(
          isA<TravelFailure>().having(
            (f) => f.code,
            'code',
            'idempotency_conflict',
          ),
        ),
      );
      expect(session.pendingPurchase, isNull);
      expect(await const FlutterSecureStorage().read(key: _storageKey), isNull);

      // Another offer: sent with its own key, never purchase_unresolved.
      final other = start('synthetic-quote-reef');
      await expectLater(
        session.submit(other),
        throwsA(
          isA<TravelFailure>().having((f) => f.uncertain, 'uncertain', isTrue),
        ),
      );
      expect(session.pendingPurchase?.key, other.key);
      expect(
        await const FlutterSecureStorage().read(key: _storageKey),
        contains(other.key),
      );
      // While that outcome is uncertain, a third purchase is still refused.
      await expectLater(
        session.submit(start('synthetic-quote-3')),
        throwsA(
          isA<TravelFailure>().having(
            (f) => f.code,
            'code',
            'purchase_unresolved',
          ),
        ),
      );
      expect((await session.submit(other)).id, 'synthetic-trip');
      expect(session.pendingPurchase, isNull);
      final keys = [
        for (final request in transport.requests)
          if (request.uri.path == '/v1/bookings')
            request.headers['Idempotency-Key'],
      ];
      expect(keys, hasLength(3));
      expect(keys[1], other.key);
      expect(keys[2], other.key);
      expect(keys[0], isNot(other.key));
    },
  );

  // Independent review: the session ended while a purchase was in flight and
  // the same account signed in again, which restored the key from storage.
  // A conflict then deleted the stored key but left the restored copy in
  // memory, so the account's next checkout was refused with
  // purchase_unresolved until the app restarted.
  group('the same account signs in again while a purchase is in flight', () {
    const storageKey = _storageKey;
    final first = SubmittedPurchase.start(
      const Purchase(
        quoteId: 'synthetic-quote',
        paymentToken: 'tok_mock_success',
        acceptedTotalMinor: 31600,
      ),
    );

    Future<(TravelerSession, FakeTransport, Future<Trip>)> race(
      Completer<Map<String, dynamic>> answer,
    ) async {
      final transport = FakeTransport();
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      var calls = 0;
      transport.on('POST', '/v1/bookings', (_) {
        if (calls++ == 0) return answer.future;
        return trip(id: 'synthetic-trip-reef').toJson();
      });
      final pending = session.submit(first);
      await pumpEventQueue();
      session.api.onUnauthorized!();
      await pumpEventQueue();
      expect(await session.signIn('traveler_A'), isTrue);
      // Restored from storage by the new sign-in.
      expect(session.pendingPurchase?.key, first.key);
      return (session, transport, pending);
    }

    for (final code in ['IDEMPOTENCY_CONFLICT', 'QUOTE_USED']) {
      test('$code releases the restored key too, and another offer is '
          'sent with a new key', () async {
        final answer = Completer<Map<String, dynamic>>();
        final (session, transport, pending) = await race(answer);
        answer.completeError(_refusal(409, code));
        await expectLater(pending, throwsA(isA<TravelFailure>()));
        expect(
          await const FlutterSecureStorage().read(key: storageKey),
          isNull,
        );
        expect(session.pendingPurchase, isNull);

        final other = SubmittedPurchase.start(
          const Purchase(
            quoteId: 'synthetic-quote-reef',
            paymentToken: 'tok_mock_success',
            acceptedTotalMinor: 29900,
          ),
        );
        expect((await session.submit(other)).id, 'synthetic-trip-reef');
        final keys = [
          for (final request in transport.requests)
            if (request.uri.path == '/v1/bookings')
              request.headers['Idempotency-Key'],
        ];
        expect(keys, [first.key, other.key]);
      });
    }

    test('an uncertain outcome keeps the restored key', () async {
      final answer = Completer<Map<String, dynamic>>();
      final (session, _, pending) = await race(answer);
      answer.completeError(const TravelFailure('offline', uncertain: true));
      await expectLater(pending, throwsA(isA<TravelFailure>()));
      expect(session.pendingPurchase?.key, first.key);
      expect(
        await const FlutterSecureStorage().read(key: storageKey),
        contains(first.key),
      );
      await expectLater(
        session.submit(
          SubmittedPurchase.start(
            const Purchase(
              quoteId: 'synthetic-quote-reef',
              paymentToken: 'tok_mock_success',
              acceptedTotalMinor: 29900,
            ),
          ),
        ),
        throwsA(
          isA<TravelFailure>().having(
            (f) => f.code,
            'code',
            'purchase_unresolved',
          ),
        ),
      );
    });
  });

  group('checkout', () {
    late FakeTransport transport;
    late TravelerSession session;
    late FakeCheckoutRepository checkout;
    late FakeTripsRepository trips;
    late List<Completer<Map<String, dynamic>>> answers;

    List<String> sentKeys() => [
      for (final request in transport.requests)
        if (request.uri.path == '/v1/bookings')
          request.headers['Idempotency-Key']!,
    ];

    List<String?> sentQuotes() => [
      for (final request in transport.requests)
        if (request.uri.path == '/v1/bookings')
          request.body?['quoteId'] as String?,
    ];

    Future<String?> stored() =>
        const FlutterSecureStorage().read(key: _storageKey);

    Future<void> setUpSession(WidgetTester tester) async {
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
      checkout = FakeCheckoutRepository(
        onQuote: (offer) async =>
            offer.id == _otherOffer.id ? _otherQuote : hotelQuote,
      );
      trips = FakeTripsRepository();
    }

    Future<void> pumpCheckout(WidgetTester tester) async {
      await setUpSession(tester);
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, checkout: checkout, trips: trips),
          home: CheckoutPage(
            session: session,
            repository: checkout,
            offer: hotelOffer,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> pumpHome(WidgetTester tester) async {
      await setUpSession(tester);
      await tester.pumpWidget(
        TravelApp(
          services: testServices(session, checkout: checkout, trips: trips),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openCheckout(WidgetTester tester, Offer offer) async {
      expect(
        AppNavigator.openCheckout(
          tester.element(find.byType(HomeShell)),
          offer,
        ),
        isTrue,
      );
      await tester.pumpAndSettle();
    }

    Future<void> pay(WidgetTester tester, {String total = 'USD 316.00'}) async {
      await tester.tap(find.byKey(const ValueKey('checkout-consent')));
      await tester.pump();
      await tester.tap(find.text('Pay $total'));
      await tester.pump();
    }

    void expectTerminal(String message) {
      expect(find.text(message), findsOneWidget);
      expect(
        action('Check My Trips', kind: ActionKind.primary),
        findsOneWidget,
      );
      expect(
        action('Back to results', kind: ActionKind.secondary),
        findsOneWidget,
      );
      // No quote, Pay, fresh quote or retry on this screen.
      expect(find.textContaining('Pay USD'), findsNothing);
      expect(find.text('Final total'), findsNothing);
      expect(find.text('Request fresh quote'), findsNothing);
      expect(find.text('Retry same purchase'), findsNothing);
      expect(find.byKey(const ValueKey('checkout-consent')), findsNothing);
    }

    Future<void> expectReleased() async {
      expect(session.pendingPurchase, isNull);
      expect(await stored(), isNull);
    }

    for (final (code, message) in [
      ('IDEMPOTENCY_CONFLICT', _conflictMessage),
      ('QUOTE_USED', _quoteUsedMessage),
    ]) {
      testWidgets('409 $code on the first attempt shows the terminal state, '
          'releases the key and makes no further purchase call', (
        tester,
      ) async {
        await pumpCheckout(tester);
        await pay(tester);
        final key = sentKeys().single;
        expect(await stored(), contains(key));
        answers.single.completeError(_refusal(409, code));
        await tester.pumpAndSettle();

        expectTerminal(message);
        await expectReleased();

        // Nothing on the screen pays again; time passing changes nothing.
        await tester.pump(const Duration(minutes: 30));
        await tester.pumpAndSettle();
        expect(sentKeys(), [key]);
        expect(checkout.quoted, hasLength(1));
        expectTerminal(message);
      });
    }

    for (final code in ['IDEMPOTENCY_CONFLICT', 'QUOTE_USED']) {
      testWidgets('a same-key retry answered $code ends in the terminal '
          'state and releases the key', (tester) async {
        await pumpCheckout(tester);
        await pay(tester);
        answers.single.completeError(
          const TravelFailure('offline', uncertain: true),
        );
        await tester.pumpAndSettle();
        final key = sentKeys().single;
        // The uncertain outcome keeps the key for the same-key retry.
        expect(session.pendingPurchase?.key, key);
        expect(await stored(), contains(key));
        expect(find.text('Retry same purchase'), findsOneWidget);

        await tester.tap(find.text('Retry same purchase'));
        await tester.pump();
        answers.last.completeError(_refusal(409, code));
        await tester.pumpAndSettle();

        expectTerminal(
          code == 'QUOTE_USED' ? _quoteUsedMessage : _conflictMessage,
        );
        expect(sentKeys(), [key, key]);
        await expectReleased();
      });
    }

    for (final (label, problem) in [
      ('a lost connection', const TravelFailure('offline', uncertain: true)),
      ('a 5xx', _refusal(502, 'BAD_GATEWAY')),
      ('a 401', _refusal(401, 'UNAUTHORIZED')),
      ('a 403', _refusal(403, 'FORBIDDEN')),
    ]) {
      testWidgets('$label still keeps the key, with no terminal state', (
        tester,
      ) async {
        await pumpCheckout(tester);
        await pay(tester);
        final key = sentKeys().single;
        answers.single.completeError(problem);
        await tester.pumpAndSettle();
        expect(find.text('Back to results'), findsNothing);
        expect(find.text('Check My Trips'), findsNothing);
        expect(await stored(), contains(key));
        if (!problem.denied) {
          expect(session.pendingPurchase?.key, key);
          expect(find.text('Retry same purchase'), findsOneWidget);
        }
      });
    }

    testWidgets('a 202 pending booking is handled as before: the pending '
        'trip opens its receipt, never the terminal state', (tester) async {
      await pumpHome(tester);
      await openCheckout(tester, hotelOffer);
      await pay(tester);
      // 202 carries the pending trip itself, so the outcome is known and
      // its key is let go, as before decision 29.
      answers.single.complete(
        trip(status: 'pending', paymentStatus: 'authorized').toJson(),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutPage), findsNothing);
      expect(find.byType(ReceiptPage), findsOneWidget);
      expect(find.text('Check My Trips'), findsNothing);
      await expectReleased();
    });

    testWidgets('a 409 with another code is not terminal', (tester) async {
      await pumpCheckout(tester);
      await pay(tester);
      answers.single.completeError(_refusal(409, 'QUOTE_EXPIRED'));
      await tester.pumpAndSettle();
      expect(find.text('Check My Trips'), findsNothing);
      expect(find.text('Back to results'), findsNothing);
      expect(find.text('Request fresh quote'), findsOneWidget);
      expect(session.pendingPurchase, isNull);
    });

    testWidgets('after a conflict, "Back to results" returns home and the '
        'same account pays for a different offer with a new key', (
      tester,
    ) async {
      await pumpHome(tester);
      await openCheckout(tester, hotelOffer);
      await pay(tester);
      final first = sentKeys().single;
      answers.single.completeError(_refusal(409, 'IDEMPOTENCY_CONFLICT'));
      await tester.pumpAndSettle();
      expectTerminal(_conflictMessage);

      await tester.tap(find.text('Back to results'));
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutPage), findsNothing);
      expect(find.byType(HomeShell), findsOneWidget);
      expect(
        tester.widget<DjlTabBar>(find.byType(DjlTabBar)).selected,
        DjlSection.home,
      );

      await openCheckout(tester, _otherOffer);
      // The price stub repeats the offer's title (PM decision 61): once in
      // the page body and once in the stub.
      expect(inPage(find.text('Synthetic Reef Stay')), findsOneWidget);
      expect(
        find.descendant(
          of: priceStub(),
          matching: find.text('Synthetic Reef Stay'),
        ),
        findsOneWidget,
      );
      // A fresh checkout, not the recovery of the released key.
      expect(find.text('Retry same purchase'), findsNothing);
      await pay(tester, total: 'USD 299.00');
      expect(
        find.text(TravelFailure.messageForCode('purchase_unresolved')),
        findsNothing,
      );
      expect(sentKeys(), hasLength(2));
      final second = sentKeys().last;
      expect(second, isNot(first));
      expect(sentQuotes(), ['synthetic-quote', 'synthetic-quote-reef']);
      expect(await stored(), contains(second));
      answers.last.complete(trip(id: 'synthetic-trip-reef').toJson());
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutPage), findsNothing);
      expect(find.byType(ReceiptPage), findsOneWidget);
      await expectReleased();
    });

    testWidgets('"Check My Trips" opens the My Trips tab, with no recovery '
        'of the released key', (tester) async {
      await pumpHome(tester);
      expect(
        tester.widget<DjlTabBar>(find.byType(DjlTabBar)).selected,
        DjlSection.home,
      );
      await openCheckout(tester, hotelOffer);
      await pay(tester);
      answers.single.completeError(_refusal(409, 'QUOTE_USED'));
      await tester.pumpAndSettle();
      expectTerminal(_quoteUsedMessage);

      await tester.tap(find.text('Check My Trips'));
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutPage), findsNothing);
      expect(
        tester.widget<DjlTabBar>(find.byType(DjlTabBar)).selected,
        DjlSection.trips,
      );
      expect(find.text('My Trips'), findsWidgets);
      expect(trips.cursors, isNotEmpty);
      expect(find.text('Retry same purchase'), findsNothing);
      expect(sentKeys(), hasLength(1));
      await expectReleased();
    });

    for (final code in ['IDEMPOTENCY_CONFLICT', 'QUOTE_USED']) {
      testWidgets('"Retry same purchase" in My Trips answered $code releases '
          'the key, then another offer can be paid', (tester) async {
        await pumpHome(tester);
        await openCheckout(tester, hotelOffer);
        await pay(tester);
        final key = sentKeys().single;
        answers.single.completeError(
          const TravelFailure('offline', uncertain: true),
        );
        await tester.pumpAndSettle();
        expect(find.text('Retry same purchase'), findsOneWidget);

        AppNavigator.openMyTrips(tester.element(find.byType(CheckoutPage)));
        await tester.pumpAndSettle();
        expect(find.byType(CheckoutPage), findsNothing);
        final listed = trips.cursors.length;
        await tester.tap(find.text('Retry same purchase'));
        await tester.pump();
        expect(sentKeys(), [key, key]);
        answers.last.completeError(_refusal(409, code));
        await tester.pumpAndSettle();

        await expectReleased();
        expect(find.text('Retry same purchase'), findsNothing);
        expect(
          find.text(
            code == 'QUOTE_USED' ? _quoteUsedMessage : _conflictMessage,
          ),
          findsOneWidget,
        );
        // The booking the key belongs to is read again.
        expect(trips.cursors.length, greaterThan(listed));

        // The same account can now pay for another offer.
        await tester.tap(tab('Explore'));
        await tester.pumpAndSettle();
        await openCheckout(tester, _otherOffer);
        await pay(tester, total: 'USD 299.00');
        expect(sentKeys(), hasLength(3));
        expect(sentKeys().last, isNot(key));
        expect(sentQuotes().last, 'synthetic-quote-reef');
      });
    }

    for (final (label, problem) in [
      ('a lost connection', const TravelFailure('offline', uncertain: true)),
      ('a 5xx', _refusal(503, 'UNAVAILABLE')),
      ('a 403', _refusal(403, 'FORBIDDEN')),
    ]) {
      testWidgets('"Retry same purchase" in My Trips answered by $label '
          'still keeps the key', (tester) async {
        await pumpHome(tester);
        await openCheckout(tester, hotelOffer);
        await pay(tester);
        final key = sentKeys().single;
        answers.single.completeError(
          const TravelFailure('offline', uncertain: true),
        );
        await tester.pumpAndSettle();
        AppNavigator.openMyTrips(tester.element(find.byType(CheckoutPage)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Retry same purchase'));
        await tester.pump();
        expect(sentKeys(), [key, key]);
        answers.last.completeError(problem);
        await tester.pumpAndSettle();
        expect(session.pendingPurchase?.key, key);
        expect(await stored(), contains(key));
        expect(find.text('Retry same purchase'), findsOneWidget);
        expect(find.text(problem.message), findsOneWidget);
      });
    }

    testWidgets('outside the home shell "Check My Trips" and "Back to '
        'results" return home', (tester) async {
      for (final action in ['Check My Trips', 'Back to results']) {
        await setUpSession(tester);
        await tester.pumpWidget(
          TestApp(
            key: ValueKey(action),
            services: testServices(session, checkout: checkout, trips: trips),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      AppNavigator.openCheckout(context, hotelOffer),
                  child: const Text('Open checkout'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open checkout'));
        await tester.pumpAndSettle();
        await pay(tester);
        answers.single.completeError(_refusal(409, 'IDEMPOTENCY_CONFLICT'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
        expect(find.byType(CheckoutPage), findsNothing, reason: action);
        expect(find.text('Open checkout'), findsOneWidget, reason: action);
      }
    });

    // Independent review (wave 2h): VoiceOver was not told about the terminal
    // state. The focused Pay disappears and iOS does not read live regions,
    // so the message is announced there, as for a declined payment.
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('$platform: the conflict message reaches the screen reader', (
        tester,
      ) async {
        await setUpSession(tester);
        final announcements = <String>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockDecodedMessageHandler(SystemChannels.accessibility, (
          message,
        ) async {
          if (message is Map && message['type'] == 'announce') {
            announcements.add((message['data'] as Map)['message'] as String);
          }
          return null;
        });
        addTearDown(
          () => messenger.setMockDecodedMessageHandler(
            SystemChannels.accessibility,
            null,
          ),
        );
        await tester.pumpWidget(
          TestApp(
            platform: platform,
            services: testServices(session, checkout: checkout, trips: trips),
            home: CheckoutPage(
              session: session,
              repository: checkout,
              offer: hotelOffer,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await pay(tester);
        answers.single.completeError(_refusal(409, 'IDEMPOTENCY_CONFLICT'));
        await tester.pumpAndSettle();
        expectTerminal(_conflictMessage);
        // Android reads the Notice's live region; iOS gets the announcement.
        expect(
          tester.getSemantics(find.text(_conflictMessage)),
          containsSemantics(isLiveRegion: true),
        );
        expect(
          announcements,
          platform == TargetPlatform.iOS ? [_conflictMessage] : isEmpty,
        );
      });
    }

    // Independent review (wave 2h): a conflict answered after the session
    // ended stayed on the page for whoever signed in next, so another
    // account saw the IDEMPOTENCY_CONFLICT sentence and no checkout.
    testWidgets('a conflict answered after the session ended does not follow '
        'another account', (tester) async {
      await pumpCheckout(tester);
      await pay(tester);
      final key = sentKeys().single;
      session.api.onUnauthorized!();
      await tester.pumpAndSettle();
      answers.single.completeError(_refusal(409, 'QUOTE_USED'));
      await tester.pumpAndSettle();
      expect(find.text('Check My Trips'), findsNothing);
      // The answer was definitive, so traveler_A's key is released too.
      expect(await stored(), isNull);

      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
      expect(await session.signIn('traveler_B'), isTrue);
      await tester.pumpAndSettle();
      expect(session.pendingPurchase, isNull);
      expect(find.text('Check My Trips'), findsNothing);
      expect(find.text(_quoteUsedMessage), findsNothing);
      // A session opened while checkout showed sign-in: a fresh quote for
      // the new account (PM decision 81), and no purchase sent for it.
      expect(
        action('Pay USD 316.00', kind: ActionKind.primary),
        findsOneWidget,
      );
      expect(sentKeys(), [key]);
    });

    testWidgets('the same account signing in again finds the terminal state, '
        'never a new quote or Pay for that offer', (tester) async {
      await pumpCheckout(tester);
      await pay(tester);
      final key = sentKeys().single;
      session.api.onUnauthorized!();
      await tester.pumpAndSettle();
      answers.single.completeError(_refusal(409, 'IDEMPOTENCY_CONFLICT'));
      await tester.pumpAndSettle();

      expect(await session.signIn('traveler_A'), isTrue);
      await tester.pumpAndSettle();
      await expectReleased();
      expectTerminal(_conflictMessage);
      expect(checkout.quoted, hasLength(1));
      expect(sentKeys(), [key]);
    });

    for (final (width, scale) in [(390.0, 2.0), (320.0, 1.0)]) {
      testWidgets('the terminal state fits at ${width.toInt()} px and '
          '${(scale * 100).toInt()}% text', (tester) async {
        await pumpCheckout(tester);
        await pay(tester);
        answers.single.completeError(_refusal(409, 'QUOTE_USED'));
        await tester.pumpAndSettle();
        tester.view.physicalSize = Size(width, 844);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final button = tester.getRect(
          action('Check My Trips', kind: ActionKind.primary),
        );
        expect(button.left, greaterThanOrEqualTo(0));
        expect(button.right, lessThanOrEqualTo(width));
        expect(button.height, greaterThanOrEqualTo(48));
        final back = tester.getRect(
          action('Back to results', kind: ActionKind.secondary),
        );
        expect(back.left, greaterThanOrEqualTo(0));
        expect(back.right, lessThanOrEqualTo(width));
        expect(back.height, greaterThanOrEqualTo(48));
        expectTerminal(_quoteUsedMessage);
      });
    }

    testWidgets('the home shell unregisters its My Trips tab when it leaves', (
      tester,
    ) async {
      await setUpSession(tester);
      await tester.pumpWidget(
        TravelApp(services: testServices(session, trips: trips)),
      );
      await tester.pumpAndSettle();
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      expect(AppNavigator.myTripsOf(navigator), isNotNull);
      await tester.pumpWidget(const SizedBox());
      expect(AppNavigator.myTripsOf(navigator), isNull);
    });
  });
}
