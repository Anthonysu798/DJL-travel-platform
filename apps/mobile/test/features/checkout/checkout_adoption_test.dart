// Checkout on the design system's F1d components (docs/design/mobile.md
// 6.10, 7.3, 7.4; PM decisions 9, 74 and 79): the Retry-After wait as the
// price stub's footnote under the held action, the quote's face alone
// before a quote can be asked for, the toned tier block with its label and
// the generic terms in the quote's terms slot, the consent tile keyed
// itself, the stub following the keyboard both ways, and the payment
// choice's platform mark. Each behaviour is pinned allowed and denied.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/fixtures.dart';
import 'checkout_fixtures.dart';

void main() {
  late FakeTransport transport;
  late TravelerSession session;

  Future<void> pumpCheckout(
    WidgetTester tester, {
    Offer offer = hotelOffer,
    FakeCheckoutRepository? checkout,
    bool signedIn = true,
    TargetPlatform? platform,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.reset);
    // A fresh page, never the previous one's state.
    await tester.pumpWidget(const SizedBox());
    transport = FakeTransport();
    session = await testSession(
      transport: transport,
      signedInAs: signedIn ? 'traveler_A' : null,
    );
    final services = testServices(
      session,
      checkout: checkout ?? FakeCheckoutRepository(),
    );
    await tester.pumpWidget(
      TestApp(
        services: services,
        platform: platform,
        home: CheckoutPage(
          session: session,
          repository: services.checkout,
          offer: offer,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  PriceStub stub(WidgetTester tester) =>
      tester.widget<PriceStub>(priceStub().first);

  QuoteDocument document(WidgetTester tester) =>
      tester.widget<QuoteDocument>(find.byType(QuoteDocument));

  Future<void> consentAndPay(WidgetTester tester) async {
    final consent = find.byKey(const ValueKey('checkout-consent'));
    await tester.ensureVisible(consent);
    await tester.pumpAndSettle();
    await tester.tap(consent);
    await tester.pump();
    await tester.tap(find.text('Pay USD 316.00'));
    await tester.pump();
    await tester.pump();
  }

  /// The Retry-After line drawn inside the page's price stub.
  Finder stubWait(String text) =>
      find.descendant(of: priceStub().first, matching: find.text(text));

  group('the Retry-After wait is the stub\'s footnote (mobile.md 6.10)', () {
    testWidgets('on the quote: under the held "Request fresh quote", once, '
        'and gone with the wait', (tester) async {
      await pumpCheckout(
        tester,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async =>
              throw refusal(429, 'RATE_LIMITED', retryAfter: '3'),
        ),
      );
      expect(stub(tester).action, 'Request fresh quote');
      expect(stub(tester).onAction, isNull);
      expect(stub(tester).footnote, isNotNull);
      expect(stubWait('Try again in 3 seconds.'), findsOneWidget);
      expect(find.text('Try again in 3 seconds.'), findsOneWidget);
      // The failure notice keeps its sentence only.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('quote-failure')),
          matching: find.textContaining('Try again in'),
        ),
        findsNothing,
      );
      // Under the action, tabular, in the stub's quiet tone.
      expect(
        tester.getTopLeft(find.text('Try again in 3 seconds.')).dy,
        greaterThan(tester.getBottomLeft(find.text('Request fresh quote')).dy),
      );
      final line = tester.widget<WaitLine>(find.byType(WaitLine));
      expect(line.color, DjlColor.onInkQuiet);
      expect(line.announce, isTrue);
      await tester.pump(const Duration(seconds: 3));
      // PM decision 134 (1): the line keeps its room, empty and silent.
      expect((stub(tester).footnote! as WaitLine).ended, isTrue);
      expect(find.textContaining('Try again in'), findsNothing);
      expect(stub(tester).onAction, isNotNull);
    });

    testWidgets('on the same-purchase retry: under the held "Retry same '
        'purchase"', (tester) async {
      await pumpCheckout(tester);
      var calls = 0;
      transport.on('POST', '/v1/bookings', (_) {
        if (calls++ == 0) {
          throw const TravelFailure('offline', uncertain: true);
        }
        throw refusal(503, 'SERVICE_BUSY', retryAfter: '2');
      });
      await consentAndPay(tester);
      await tester.pumpAndSettle();
      expect(stub(tester).action, 'Retry same purchase');
      // No wait yet: the retry is offered and nothing sits under it.
      expect(stub(tester).footnote, isNull);
      expect(stub(tester).onAction, isNotNull);
      await tester.tap(find.text('Retry same purchase'));
      await tester.pump();
      await tester.pump();
      expect(stub(tester).action, 'Retry same purchase');
      expect(stub(tester).onAction, isNull);
      expect(stubWait('Try again in 2 seconds.'), findsOneWidget);
      // Not in the pending status card any more.
      expect(
        find.descendant(
          of: find.byType(StatusCard),
          matching: find.textContaining('Try again in'),
        ),
        findsNothing,
      );
      // The retry phase keeps its reserved labels (PM decision 74).
      expect(stub(tester).reserveLabels, [
        'Retry same purchase',
        'Checking purchase',
      ]);
      await tester.pump(const Duration(seconds: 2));
      // PM decision 134 (1): the line keeps its room, empty and silent.
      expect((stub(tester).footnote! as WaitLine).ended, isTrue);
      expect(stub(tester).onAction, isNotNull);
    });

    testWidgets('a refused offer\'s way back is never held: no footnote', (
      tester,
    ) async {
      await pumpCheckout(
        tester,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async =>
              throw refusal(409, 'SOLD_OUT', retryAfter: '30'),
        ),
      );
      expect(stub(tester).action, 'Choose another room');
      expect(stub(tester).onAction, isNotNull);
      expect(stub(tester).footnote, isNull);
      expect(find.textContaining('Try again in'), findsNothing);
    });

    testWidgets('the price details sheet\'s held Pay carries a quiet copy', (
      tester,
    ) async {
      await pumpCheckout(tester);
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw refusal(429, 'RATE_LIMITED', retryAfter: '2'),
      );
      await consentAndPay(tester);
      await tester.tap(
        find.descendant(of: priceStub(), matching: find.text(hotelOffer.title)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final foot = find.descendant(
        of: find.byType(PriceDetailsSheet),
        matching: priceStub(),
      );
      final quiet = find.descendant(
        of: foot,
        matching: find.byKey(const ValueKey('checkout-wait-quiet')),
      );
      expect(quiet, findsOneWidget);
      expect(tester.widget<WaitLine>(quiet).announce, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(quiet, findsNothing);
      // PM decision 134 (1): the line keeps its room, empty and silent.
      expect(
        (tester.widget<PriceStub>(foot).footnote! as WaitLine).ended,
        isTrue,
      );
    });
  });

  group('the quote document (QuoteDocument)', () {
    testWidgets('before a quote can be asked for it is the face alone', (
      tester,
    ) async {
      await pumpCheckout(tester, signedIn: false);
      expect(document(tester).faceOnly, isTrue);
      expect(find.text(hotelOffer.title), findsWidgets);
      expect(find.text('Final total'), findsNothing);

      await pumpCheckout(
        tester,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async => throw refusal(500, 'INTERNAL'),
        ),
      );
      expect(document(tester).faceOnly, isTrue);
      // The failure notice is the face's footer, inside the document.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('quote-document')),
          matching: find.byKey(const ValueKey('quote-failure')),
        ),
        findsOneWidget,
      );

      await pumpCheckout(tester, offer: unknownKindOffer);
      expect(document(tester).faceOnly, isTrue);
    });

    testWidgets('a quote has its money area', (tester) async {
      await pumpCheckout(tester);
      expect(document(tester).faceOnly, isFalse);
      expect(inPage(find.text('Final total')), findsOneWidget);
    });

    testWidgets('the tier is a labelled toned block; the generic terms take '
        'the terms slot under it', (tester) async {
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
      final tier = document(tester).tier! as TierBlock;
      expect(tier.label, 'Cancellation');
      expect(tier.tier, TierTone.fee);
      expect(tier.note, isNull);
      expect(tier.text, startsWith('USD 25.00 fee until'));
      expect(document(tester).terms, isA<KeptText>());
      expect(find.text('Synthetic refundable terms.'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Synthetic refundable terms.')).dy,
        greaterThan(tester.getBottomLeft(find.byType(TierBlock)).dy),
      );
    });

    testWidgets('a late tier carries its note and hides the generic terms', (
      tester,
    ) async {
      await pumpCheckout(
        tester,
        checkout: FakeCheckoutRepository(
          cancellation: const CancellationStatus(
            tier: 'late',
            feeMinor: 1500,
            deadlineAt: '2027-02-06T15:00:00.000Z',
            lateFeeMinor: 1500,
          ),
        ),
      );
      final tier = document(tester).tier! as TierBlock;
      expect(tier.label, 'Cancellation');
      expect(tier.tier, TierTone.late);
      expect(tier.note, 'Free cancellation has ended.');
      expect(document(tester).terms, isNull);
      expect(find.text('Synthetic refundable terms.'), findsNothing);
    });

    testWidgets('a quote without a tier shows its terms alone', (tester) async {
      await pumpCheckout(tester);
      expect(document(tester).tier, isNull);
      expect(find.byType(TierBlock), findsNothing);
      expect(find.text('Cancellation'), findsNothing);
      expect(document(tester).terms, isA<KeptText>());
    });
  });

  group('the consent tile carries checkout-consent itself', () {
    testWidgets('read and toggled by its key', (tester) async {
      await pumpCheckout(tester);
      final consent = find.byKey(const ValueKey('checkout-consent'));
      CheckboxListTile tile() => tester.widget<CheckboxListTile>(consent);
      expect(tile().value, isFalse);
      expect(tile().onChanged, isNotNull);
      await tester.tap(consent);
      await tester.pump();
      expect(tile().value, isTrue);
      expect(stub(tester).onAction, isNotNull);
    });

    testWidgets('held while a payment is checked', (tester) async {
      await pumpCheckout(tester);
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => pending<Map<String, dynamic>>(),
      );
      await consentAndPay(tester);
      final tile = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('checkout-consent')),
      );
      expect(tile.value, isTrue);
      expect(tile.onChanged, isNull);
      // Ends the held request before the test does.
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('the stub floats again when the keyboard closes; the field '
      'keeps its element and focus both ways', (tester) async {
    await pumpCheckout(tester);
    final name = field('Traveler name (optional)');
    await tester.tap(name);
    await tester.pump();
    final element = tester.element(name);
    Finder inScroll() => find.descendant(
      of: find.byType(SingleChildScrollView).first,
      matching: priceStub(),
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(inScroll(), findsOneWidget);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(inScroll(), findsNothing);
    expect(priceStub(), findsOneWidget);
    expect(tester.element(name), same(element));
    expect(tester.widget<TextField>(name).focusNode!.hasFocus, isTrue);
  });

  group('the payment choice marks its row the platform way', () {
    Finder checks() => find.descendant(
      of: find.byType(ChoiceGroup<TestPayment>),
      matching: find.byWidgetPredicate(
        (widget) => widget is TravelIcon && widget.icon == TravelIcons.check,
      ),
    );

    testWidgets('iOS: the chosen row carries the Ink disc with a white '
        'check; none after a decline', (tester) async {
      await pumpCheckout(tester, platform: TargetPlatform.iOS);
      expect(checks(), findsOneWidget);
      expect(find.byType(Radio<TestPayment>), findsNothing);
      // On the chosen row.
      final row = tester.getRect(find.text('Approved test payment'));
      expect(tester.getCenter(checks()).dy, closeTo(row.center.dy, 12));
      final mark = tester.widget<TravelIcon>(checks());
      expect(mark.color, DjlColor.onInk);
      await tester.tap(find.text('Declined test payment'));
      await tester.pump();
      final moved = tester.getRect(find.text('Declined test payment'));
      expect(checks(), findsOneWidget);
      expect(tester.getCenter(checks()).dy, closeTo(moved.center.dy, 12));

      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw const TravelFailure('payment_declined', status: 402),
      );
      final consent = find.byKey(const ValueKey('checkout-consent'));
      await tester.ensureVisible(consent);
      await tester.pumpAndSettle();
      await tester.tap(consent);
      await tester.pump();
      await tester.tap(find.text('Pay USD 316.00'));
      await tester.pumpAndSettle();
      expect(checks(), findsNothing);
    });

    testWidgets('Android: radios, no check mark', (tester) async {
      await pumpCheckout(tester, platform: TargetPlatform.android);
      expect(find.byType(Radio<TestPayment>), findsNWidgets(3));
      expect(checks(), findsNothing);
    });
  });
}
