// Checkout's redesigned states (docs/design/mobile.md 6.10, 6.3, 6.15, 7 and
// 8): where each message sits, what the price stub offers, the sheets the
// page raises, and the platform details (haptics, announcements, the stub
// moving into the page). The behaviour itself is pinned by the older
// checkout tests; these cover what the redesign adds.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/fixtures.dart';
import 'checkout_fixtures.dart';

const _expired =
    'This offer expired. Request a fresh quote or choose another offer.';
const _declined =
    'The test payment was declined. Choose another test payment and try again.';
const _stepUp = 'Complete mock payment verification to continue.';

void main() {
  late FakeTransport transport;
  late TravelerSession session;
  late List<MethodCall> platformCalls;
  late List<String> announcements;

  /// Pumps checkout for [offer] on a tall phone, the price stub floating.
  Future<AppServices> pumpCheckout(
    WidgetTester tester, {
    Offer offer = hotelOffer,
    FakeCheckoutRepository? checkout,
    bool signedIn = true,
    TargetPlatform? platform,
    Size size = const Size(420, 2400),
    DateTime? today,
    bool settle = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    transport = FakeTransport();
    session = await testSession(
      transport: transport,
      signedInAs: signedIn ? 'traveler_A' : null,
    );
    platformCalls = [];
    announcements = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      platformCalls.add(call);
      return null;
    });
    messenger.setMockDecodedMessageHandler(SystemChannels.accessibility, (
      message,
    ) async {
      if (message is Map && message['type'] == 'announce') {
        announcements.add((message['data'] as Map)['message'] as String);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockDecodedMessageHandler(
        SystemChannels.accessibility,
        null,
      );
    });
    final services = testServices(
      session,
      checkout: checkout ?? FakeCheckoutRepository(),
      today: today,
    );
    await tester.pumpWidget(
      TestApp(
        services: services,
        platform: platform,
        home: CheckoutPage(
          session: session,
          repository: services.checkout,
          offer: offer,
          showDemoProfiles: true,
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
    return services;
  }

  Iterable<String> haptics() => [
    for (final call in platformCalls)
      if (call.method == 'HapticFeedback.vibrate') call.arguments as String,
  ];

  PriceStub stub(WidgetTester tester) =>
      tester.widget<PriceStub>(priceStub().first);

  Future<void> consent(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
  }

  Future<void> pay(WidgetTester tester, {String total = 'USD 316.00'}) async {
    await tester.tap(find.text('Pay $total'));
    await tester.pump();
    await tester.pump();
  }

  group('the quote document and the stub', () {
    testWidgets('requesting: a skeleton total and a Pay with no amount', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final quote = Completer<Quote>();
      await pumpCheckout(
        tester,
        checkout: FakeCheckoutRepository(onQuote: (_) => quote.future),
        settle: false,
      );
      await tester.pump();
      expect(find.bySemanticsLabel('Requesting final quote'), findsOneWidget);
      // The offer's total is never shown as the quote.
      expect(find.text('USD 316.00'), findsNothing);
      expect(stub(tester).action, 'Pay');
      expect(stub(tester).onAction, isNull);
      // The pay phase without its amount (PM decision 74).
      expect(stub(tester).reserveLabels, ['Pay', 'Checking payment']);
      quote.complete(hotelQuote);
      await tester.pumpAndSettle();
      expect(inPage(find.text('USD 316.00')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the stub reserves the labels of its paying phase', (
      tester,
    ) async {
      await pumpCheckout(tester);
      // PM decision 74: the pay phase's labels only.
      expect(stub(tester).reserveLabels, [
        'Pay USD 316.00',
        'Checking payment',
      ]);
      expect(stub(tester).lead, hotelOffer.title);
      expect(stub(tester).caption, 'Feb 6 – 8 · 2 nights');
    });

    testWidgets('a stay paid partly at the property shows what the quote '
        'binds', (tester) async {
      final offer = Offer.fromJson({
        ...hotelOffer.toJson(),
        'propertyFeeMinor': 1500,
      });
      await pumpCheckout(tester, offer: offer);
      expect(find.text('Pay now'), findsOneWidget);
      expect(find.text('Pay at property'), findsOneWidget);
      expect(find.text('USD 15.00'), findsOneWidget);
      expect(find.text('Stay total'), findsOneWidget);
      expect(find.text('USD 331.00'), findsOneWidget);
      expect(find.text('Final total'), findsOneWidget);
      // Consent and Pay bind the online total.
      expect(
        find.text('I accept the total of USD 316.00 and the booking terms.'),
        findsOneWidget,
      );
      expect(find.text('Pay USD 316.00'), findsOneWidget);
    });

    testWidgets('a flight shows each leg between its airports', (tester) async {
      await pumpCheckout(
        tester,
        offer: flightOffer,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async => const Quote(
            id: 'q',
            offerId: 'mock-flight',
            currency: 'USD',
            totalMinor: 44500,
            expiresAt: '2027-01-01T00:00:00Z',
            terms: 'Synthetic fare rules.',
          ),
        ),
      );
      final route = tester.widget<DatedRoute>(find.byType(DatedRoute));
      expect(route.semanticLabel, contains('YYZ'));
      expect(route.semanticLabel, contains('08:10'));
      expect(route.semanticLabel, contains('4 h 55 min'));
      expect(find.text('Synthetic fare rules.'), findsOneWidget);
    });

    testWidgets('a kind this build cannot show has no stub', (tester) async {
      await pumpCheckout(tester, offer: unknownKindOffer);
      expect(priceStub(), findsNothing);
    });

    testWidgets('from 150% text the stub sits in the page after consent', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpCheckout(tester, size: const Size(420, 6000));
      final scroll = find.byType(SingleChildScrollView).first;
      expect(
        find.descendant(of: scroll, matching: priceStub()),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(priceStub()).dy,
        greaterThan(
          tester.getBottomLeft(find.byKey(const ValueKey('consent-card'))).dy,
        ),
      );
      // Not inside the page body that inPage() reads.
      expect(inPage(priceStub()), findsNothing);
    });

    testWidgets('with the keyboard open the stub moves into the page and the '
        'focused field keeps its focus', (tester) async {
      await pumpCheckout(tester);
      final name = field('Traveler name (optional)');
      await tester.tap(name);
      await tester.pump();
      final element = tester.element(name);
      expect(
        find.descendant(
          of: find.byType(SingleChildScrollView).first,
          matching: priceStub(),
        ),
        findsNothing,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SingleChildScrollView).first,
          matching: priceStub(),
        ),
        findsOneWidget,
      );
      expect(tester.element(name), same(element));
      expect(tester.widget<TextField>(name).focusNode!.hasFocus, isTrue);
    });

    testWidgets('the bar draws its hairline once the page scrolls under it', (
      tester,
    ) async {
      await pumpCheckout(tester, size: const Size(420, 800));
      bool hairline() =>
          tester.widget<DjlNavBar>(find.byType(DjlNavBar)).hairline;
      expect(hairline(), isFalse);
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(hairline(), isTrue);
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      expect(hairline(), isFalse);
    });
  });

  group('payment messages sit with the payment', () {
    testWidgets('step-up: the note in the group, the label, the verified '
        'token', (tester) async {
      await pumpCheckout(tester);
      final tokens = <String?>[];
      transport.on('POST', '/v1/bookings', (request) {
        tokens.add(request.body?['paymentToken'] as String?);
        if (tokens.length == 1) {
          throw const TravelFailure('payment_step_up_required', status: 402);
        }
        return trip().toJson();
      });
      transport.on('GET', '/v1/trips/synthetic-trip', (_) => trip().toJson());
      await consent(tester);
      await pay(tester);
      await tester.pumpAndSettle();
      expect(find.text(_stepUp), findsOneWidget);
      // The note is inside the payment section, above the choices.
      expect(
        tester.getTopLeft(find.text(_stepUp)).dy,
        lessThan(tester.getTopLeft(find.text('Approved test payment')).dy),
      );
      expect(
        tester.getTopLeft(find.text(_stepUp)).dy,
        greaterThan(tester.getTopLeft(find.text('Test payment')).dy),
      );
      await tester.tap(find.text('Complete test verification'));
      await tester.pumpAndSettle();
      expect(tokens, ['tok_mock_success', 'tok_mock_step_up_complete']);
      expect(find.text('Trip receipt'), findsOneWidget);
      // The success haptic accompanies the receipt.
      expect(haptics(), contains('HapticFeedbackType.mediumImpact'));
    });

    testWidgets('choosing another payment after step-up asks to pay again', (
      tester,
    ) async {
      await pumpCheckout(tester);
      transport.on(
        'POST',
        '/v1/bookings',
        (_) =>
            throw const TravelFailure('payment_step_up_required', status: 402),
      );
      await consent(tester);
      await pay(tester);
      await tester.pumpAndSettle();
      expect(find.text('Complete test verification'), findsOneWidget);
      await tester.tap(find.text('Declined test payment'));
      await tester.pumpAndSettle();
      expect(find.text('Pay USD 316.00'), findsOneWidget);
      expect(find.text(_stepUp), findsNothing);
      expect(find.text('Complete test verification'), findsNothing);
    });

    testWidgets('leaving verification never approves the new method or '
        'reuses the abandoned challenge', (tester) async {
      await pumpCheckout(tester);
      final tokens = <String?>[];
      transport.on('POST', '/v1/bookings', (request) {
        tokens.add(request.body?['paymentToken'] as String?);
        throw const TravelFailure('payment_step_up_required', status: 402);
      });
      await tester.tap(find.text('Test payment with verification'));
      await tester.pumpAndSettle();
      await consent(tester);
      await pay(tester);
      await tester.pumpAndSettle();
      expect(find.text(_stepUp), findsOneWidget);
      await consent(tester);
      await tester.pumpAndSettle();
      expect(stub(tester).onAction, isNull);
      await tester.tap(find.text('Approved test payment'));
      await tester.pumpAndSettle();
      expect(find.text(_stepUp), findsNothing);
      expect(stub(tester).onAction, isNull);
      await tester.tap(find.text('Test payment with verification'));
      await tester.pumpAndSettle();
      expect(find.text('Complete test verification'), findsNothing);
      expect(tokens, ['tok_mock_step_up']);
      await consent(tester);
      await pay(tester);
      await tester.pumpAndSettle();
      expect(tokens, ['tok_mock_step_up', 'tok_mock_step_up']);
      expect(find.text(_stepUp), findsOneWidget);
    });

    testWidgets('declined: the message tops the group, nothing is chosen, the '
        'group scrolls into view with the warning haptic', (tester) async {
      await pumpCheckout(tester, size: const Size(420, 1000));
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw const TravelFailure('payment_declined', status: 402),
      );
      await tester.enterText(field('Traveler name (optional)'), 'Alex');
      await tester.ensureVisible(
        find.byKey(const ValueKey('checkout-consent')),
      );
      await tester.pumpAndSettle();
      final scroll = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      scroll.jumpTo(0);
      await tester.pump();
      // Pay from the stub without scrolling back: the page brings the
      // payment group to the traveler.
      await tester.ensureVisible(
        find.byKey(const ValueKey('checkout-consent')),
      );
      await tester.pumpAndSettle();
      await consent(tester);
      scroll.jumpTo(0);
      await tester.pump();
      await pay(tester);
      await tester.pumpAndSettle();
      expect(scroll.pixels, greaterThan(0));
      expect(find.text(_declined), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(_declined)).dy,
        lessThan(tester.getTopLeft(find.text('Approved test payment')).dy),
      );
      expect(haptics(), contains('HapticFeedbackType.heavyImpact'));
      // No choice is made and Pay waits for one; consent is cleared with it
      // (PM decision 125 (1)), so Pay waits for consent too.
      final group = tester.widget<ChoiceGroup<TestPayment>>(
        find.byType(ChoiceGroup<TestPayment>),
      );
      expect(group.value, isNull);
      expect(stub(tester).onAction, isNull);
      await tester.tap(find.text('Approved test payment'));
      await tester.pumpAndSettle();
      expect(find.text(_declined), findsNothing);
      expect(stub(tester).onAction, isNull);
      await tester.ensureVisible(
        find.byKey(const ValueKey('checkout-consent')),
      );
      await tester.pumpAndSettle();
      await consent(tester);
      await tester.pumpAndSettle();
      expect(stub(tester).onAction, isNotNull);
    });

    testWidgets('a refusal Retry-After holds: the notice above consent, the '
        'countdown under the held Pay, Pay waits', (tester) async {
      await pumpCheckout(tester);
      var calls = 0;
      transport.on('POST', '/v1/bookings', (_) {
        if (calls++ == 0) throw refusal(429, 'RATE_LIMITED', retryAfter: '2');
        return trip().toJson();
      });
      transport.on('GET', '/v1/trips/synthetic-trip', (_) => trip().toJson());
      await consent(tester);
      await pay(tester);
      await tester.pump();
      expect(find.text('Too many attempts.'), findsOneWidget);
      expect(find.text('Try again in 2 seconds.'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Too many attempts.')).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey('consent-card'))).dy,
        ),
      );
      // The countdown is the stub's footnote, under its held Pay (mobile.md
      // 6.10), and not in the page.
      expect(
        find.descendant(
          of: priceStub(),
          matching: find.text('Try again in 2 seconds.'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('Try again in 2 seconds.')).dy,
        greaterThan(tester.getBottomLeft(find.text('Pay USD 316.00')).dy),
      );
      expect(stub(tester).onAction, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('Try again in'), findsNothing);
      expect(stub(tester).onAction, isNotNull);
      await pay(tester);
      await tester.pumpAndSettle();
      expect(find.text('Trip receipt'), findsOneWidget);
    });

    testWidgets('a "Checking payment" status is read while it runs', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpCheckout(tester);
      final answer = Completer<Map<String, dynamic>>();
      transport.on('POST', '/v1/bookings', (_) => answer.future);
      await consent(tester);
      await pay(tester);
      final live = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.liveRegion == true &&
            widget.properties.label == 'Checking payment',
      );
      expect(live, findsOneWidget);
      // Inputs are held while the payment is checked.
      expect(
        tester
            .widget<BrandField>(fieldBlock('Contact email (optional)'))
            .readOnly,
        isTrue,
      );
      answer.completeError(
        const TravelFailure('payment_declined', status: 402),
      );
      await tester.pumpAndSettle();
      expect(live, findsNothing);
      semantics.dispose();
    });
  });

  group('recovery', () {
    testWidgets('the status card keeps the accepted total; a traveler-field '
        'refusal it cannot place stays above the fields', (tester) async {
      await pumpCheckout(tester);
      var calls = 0;
      transport.on('POST', '/v1/bookings', (_) {
        if (calls++ == 0) {
          throw const TravelFailure('offline', uncertain: true);
        }
        throw refusal(400, 'INVALID_TRAVELER');
      });
      await consent(tester);
      await pay(tester);
      await tester.pumpAndSettle();
      expect(find.text('Accepted online total'), findsOneWidget);
      expect(
        find.text(
          'Connection interrupted. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      expect(stub(tester).action, 'Retry same purchase');
      await tester.tap(find.text('Retry same purchase'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Correct the traveler details, then retry the same purchase.',
        ),
        findsOneWidget,
      );
      const unplaced =
          'Check the traveler name and contact email, then try again.';
      expect(find.text(unplaced), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(unplaced)).dy,
        lessThan(tester.getTopLeft(fieldBlock('Traveler name (optional)')).dy),
      );
    });
  });

  group('the way back', () {
    testWidgets('"Choose another room" returns to the results route', (
      tester,
    ) async {
      await pumpCheckout(
        tester,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async =>
              throw const TravelFailure('sold_out', status: 409),
        ),
      );
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: HotelResultsRoute.pathName),
            builder: (_) => const Scaffold(body: Text('Stays in Belize City')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: CheckoutRoute.pathName),
            builder: (_) => CheckoutPage(
              session: session,
              repository: FakeCheckoutRepository(
                onQuote: (_) async =>
                    throw const TravelFailure('sold_out', status: 409),
              ),
              offer: hotelOffer,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('This offer is unavailable. Go back to choose another.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Choose another room'));
      await tester.pumpAndSettle();
      expect(find.text('Stays in Belize City'), findsOneWidget);
      expect(find.byType(CheckoutPage), findsNothing);
    });
  });

  group('price details', () {
    testWidgets('the stub opens what the quote binds; Pay from its foot', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpCheckout(
        tester,
        checkout: FakeCheckoutRepository(
          cancellation: const CancellationStatus(
            tier: 'fee',
            feeMinor: 2500,
            deadlineAt: '2027-02-05T21:00:00.000Z',
          ),
        ),
      );
      final sent = <String?>[];
      transport.on('POST', '/v1/bookings', (request) {
        sent.add(request.body?['quoteId'] as String?);
        return trip().toJson();
      });
      transport.on('GET', '/v1/trips/synthetic-trip', (_) => trip().toJson());
      // The custom action screen readers offer on the stub's facts.
      final facts = tester.getSemantics(
        find.descendant(of: priceStub(), matching: find.text(hotelOffer.title)),
      );
      expect(
        facts,
        containsSemantics(
          customActions: [
            const CustomSemanticsAction(label: showPriceDetailsLabel),
          ],
        ),
      );
      await tester.tap(
        find.descendant(of: priceStub(), matching: find.text(hotelOffer.title)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Price details'), findsOneWidget);
      final sheet = find.byType(PriceDetailsSheet);
      expect(
        find.descendant(of: sheet, matching: find.text('Final total')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('USD 316.00')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.textContaining('fee until')),
        findsOneWidget,
      );
      // No offer breakdown: a reprice would make it stale.
      expect(find.text('Base price'), findsNothing);
      final foot = find.descendant(of: sheet, matching: priceStub());
      expect(tester.widget<PriceStub>(foot).onAction, isNull);
      // The chevron closes it again.
      await tester.tap(
        find.descendant(of: foot, matching: find.text(hotelOffer.title)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Price details'), findsNothing);

      await consent(tester);
      await tester.tap(
        find.descendant(of: priceStub(), matching: find.text(hotelOffer.title)),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(PriceDetailsSheet),
          matching: find.text('Pay USD 316.00'),
        ),
      );
      await tester.pumpAndSettle();
      expect(sent, ['synthetic-quote']);
      expect(find.text('Trip receipt'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a quote that expires closes the sheet; the alert is '
        'announced on iOS', (tester) async {
      const deadline = '2027-01-07T09:10:00.000Z';
      await pumpCheckout(
        tester,
        platform: TargetPlatform.iOS,
        today: DateTime.parse('2027-01-07T09:00:00.000Z').toLocal(),
        checkout: FakeCheckoutRepository(
          onQuote: (_) async => const Quote(
            id: 'q',
            offerId: 'mock-hotel',
            currency: 'USD',
            totalMinor: 31600,
            expiresAt: deadline,
            terms: 'Synthetic refundable terms.',
          ),
        ),
      );
      await tester.tap(
        find.descendant(of: priceStub(), matching: find.text(hotelOffer.title)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Price details'), findsOneWidget);
      await tester.pump(const Duration(minutes: 10));
      await tester.pumpAndSettle();
      expect(find.text('Price details'), findsNothing);
      expect(find.text(_expired), findsOneWidget);
      expect(stub(tester).action, 'Request fresh quote');
      expect(announcements, [_expired]);
      expect(haptics(), contains('HapticFeedbackType.heavyImpact'));
    });
  });

  group('sign-in over checkout', () {
    const ended = TravelerSession.endedMessage;

    testWidgets('a session the server ends raises the sheet; closed, the page '
        'says why under the invitation', (tester) async {
      await pumpCheckout(tester);
      session.api.onUnauthorized!();
      await tester.pumpAndSettle();
      expect(find.text('Sign in with email'), findsOneWidget);
      expect(find.text(ended), findsOneWidget);
      // The page keeps the offer's face; nothing to pay while signed out.
      // (Under the Android full-screen sign-in dialog the page is offstage.)
      expect(find.text(hotelOffer.title, skipOffstage: false), findsOneWidget);
      expect(find.byType(PriceStub, skipOffstage: false), findsNothing);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in with email'), findsNothing);
      expect(find.text(ended), findsOneWidget);
      expect(find.byKey(InvitationBlock.signInKey), findsOneWidget);
      expect(find.text(checkoutSignInLead), findsOneWidget);
    });

    testWidgets('a fresh quote after the session ended says the earlier '
        'quote no longer holds and asks for agreement again', (tester) async {
      var quotes = 0;
      final checkout = FakeCheckoutRepository(
        onQuote: (_) async => Quote(
          id: 'q${++quotes}',
          offerId: 'mock-hotel',
          currency: 'USD',
          totalMinor: 31600,
          expiresAt: '2027-01-07T09:10:00.000Z',
          terms: 'Synthetic refundable terms.',
        ),
      );
      await pumpCheckout(
        tester,
        platform: TargetPlatform.iOS,
        checkout: checkout,
      );
      expect(find.text(quoteRenewedMessage), findsNothing);
      session.api.onUnauthorized!();
      await tester.pumpAndSettle();
      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
      expect(await session.signIn('traveler_A'), isTrue);
      await tester.pumpAndSettle();
      expect(quotes, 2);
      expect(find.text(quoteRenewedMessage), findsOneWidget);
      expect(announcements, contains(quoteRenewedMessage));
      expect(stub(tester).action, 'Pay USD 316.00');
    });

    testWidgets('a first sign-in on checkout shows no renewed-quote notice', (
      tester,
    ) async {
      await pumpCheckout(tester, signedIn: false);
      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
      expect(await session.signIn('traveler_B'), isTrue);
      await tester.pumpAndSettle();
      expect(find.text(quoteRenewedMessage), findsNothing);
    });

    testWidgets('"Create account" opens the sheet in that mode', (
      tester,
    ) async {
      await pumpCheckout(tester, signedIn: false);
      await tester.tap(find.widgetWithText(TextButton, 'Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Create your account'), findsOneWidget);
    });

    testWidgets('signing in elsewhere closes the sheet and requests a fresh '
        'quote (PM decision 81)', (tester) async {
      final checkout = FakeCheckoutRepository();
      await pumpCheckout(tester, signedIn: false, checkout: checkout);
      await tester.tap(find.byKey(InvitationBlock.signInKey));
      await tester.pumpAndSettle();
      expect(find.text('Sign in with email'), findsOneWidget);
      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
      expect(await session.signIn('traveler_B'), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Sign in with email'), findsNothing);
      expect(checkout.quoted, [hotelOffer]);
      expect(find.text('Request fresh quote'), findsNothing);
      expect(stub(tester).action, 'Pay USD 316.00');
    });

    testWidgets('a sheet under another screen is removed in place', (
      tester,
    ) async {
      await pumpCheckout(tester, signedIn: false);
      await tester.tap(find.byKey(InvitationBlock.signInKey));
      await tester.pumpAndSettle();
      final sheet = tester.element(find.text('Sign in with email'));
      unawaited(
        showDialog<void>(
          context: sheet,
          builder: (_) => const AlertDialog(content: Text('Above the sheet')),
        ),
      );
      await tester.pumpAndSettle();
      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
      expect(await session.signIn('traveler_B'), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Sign in with email'), findsNothing);
      expect(find.text('Above the sheet'), findsOneWidget);
    });

    testWidgets('signing out on purpose shows the invitation, no sheet', (
      tester,
    ) async {
      await pumpCheckout(tester);
      transport.on('DELETE', '/v1/session', (_) => <String, dynamic>{});
      await session.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Sign in with email'), findsNothing);
      expect(find.byKey(InvitationBlock.signInKey), findsOneWidget);
      expect(find.text(ended), findsNothing);
    });
  });
}
