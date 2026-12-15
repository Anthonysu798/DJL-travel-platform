// Round 6, lane L2 (checkout and money), PM decision 125:
// (2) money is formatted like the web's money(): en-CA grouping with the
//     currency code, on every surface and in every spoken label;
// (1) a decline clears the consent with the payment choice, name and email;
// (4) Back from a receipt never opens checkout: once a purchase has a
//     receipt, checkout is gone from the stack;
// (8) the iOS checkout dock sizes Pay to its label and keeps the title
//     whole; "Checking payment" shows a visible, centred progress with its
//     label centred; the price details sheet's stub rests where the page's
//     stub rests;
// (10) the consent row can always scroll fully above the floating stub.
import 'dart:async';
import 'dart:math' as math;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart'
    show StayPrice, money;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import 'checkout/checkout_fixtures.dart';

const _platforms = [TargetPlatform.iOS, TargetPlatform.android];

String _name(TargetPlatform platform) => platform.name;

/// The web's money() output for each case, generated once with Node 24
/// (`Intl.NumberFormat("en-CA", {style: "currency", currency,
/// currencyDisplay: "code"})`, `minor / 10 ** maximumFractionDigits`), with
/// its U+00A0 between code and figure written here as U+00A0.
const _web = <(int, String, String)>[
  (0, 'USD', 'USD 0.00'),
  (5, 'USD', 'USD 0.05'),
  (99, 'USD', 'USD 0.99'),
  (100, 'USD', 'USD 1.00'),
  (31600, 'USD', 'USD 316.00'),
  (46100, 'USD', 'USD 461.00'),
  (100000, 'USD', 'USD 1,000.00'),
  (175400, 'USD', 'USD 1,754.00'),
  (123456789, 'USD', 'USD 1,234,567.89'),
  (99999999999, 'USD', 'USD 999,999,999.99'),
  (-5, 'USD', '-USD 0.05'),
  (-175400, 'USD', '-USD 1,754.00'),
  (0, 'CAD', 'CAD 0.00'),
  (5, 'CAD', 'CAD 0.05'),
  (20000, 'CAD', 'CAD 200.00'),
  (175400, 'CAD', 'CAD 1,754.00'),
  (123456789, 'CAD', 'CAD 1,234,567.89'),
  (175400, 'EUR', 'EUR 1,754.00'),
  (0, 'JPY', 'JPY 0'),
  (5, 'JPY', 'JPY 5'),
  (175400, 'JPY', 'JPY 175,400'),
  (123456789, 'JPY', 'JPY 123,456,789'),
  (175400, 'KRW', 'KRW 175,400'),
  (1754, 'KWD', 'KWD 1.754'),
  (1234567, 'BHD', 'BHD 1,234.567'),
];

/// WCAG relative luminance and contrast.
double _luminance(Color color) {
  double channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// The Ink capsule of the [index]th price stub: the ticket-shaped box.
Rect _capsule(WidgetTester tester, {int index = 0}) {
  final stub = priceStub().at(index);
  final ink = find.descendant(
    of: stub,
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is DecoratedBox &&
          widget.decoration is ShapeDecoration &&
          (widget.decoration as ShapeDecoration).shape is TicketBorder,
    ),
  );
  return tester.getRect(ink.first);
}

/// The stub's action pill (the stock button inside the DjlPill).
Finder _stubPill({int index = 0}) => find.descendant(
  of: priceStub().at(index),
  matching: find.byType(FilledButton),
);

void main() {
  group('decision 125 (2): money as the web formats it', () {
    test('minor units, grouped, with the currency code', () {
      expect(money(0, 'USD'), 'USD 0.00');
      expect(money(5, 'USD'), 'USD 0.05');
      expect(money(99, 'USD'), 'USD 0.99');
      expect(money(100, 'USD'), 'USD 1.00');
      expect(money(100000, 'USD'), 'USD 1,000.00');
      expect(money(175400, 'USD'), 'USD 1,754.00');
      expect(money(123456789, 'USD'), 'USD 1,234,567.89');
      expect(money(175400, 'CAD'), 'CAD 1,754.00');
      expect(money(99999, 'CAD'), 'CAD 999.99');
    });

    test('parity with the web money() for every listed amount (the web '
        'writes a no-break space between code and figure; the comparison '
        'reads it as a space)', () {
      for (final (minor, currency, web) in _web) {
        expect(
          money(minor, currency),
          web.replaceAll(' ', ' '),
          reason: '$minor $currency',
        );
      }
    });

    for (final platform in _platforms) {
      testWidgets('${_name(platform)}: a grouped total is drawn and spoken '
          'grouped on checkout', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(420, 2400);
        addTearDown(tester.view.reset);
        final semantics = tester.ensureSemantics();
        final transport = FakeTransport();
        final session = await testSession(
          transport: transport,
          signedInAs: 'traveler_A',
        );
        final offer = compStay(totalMinor: 175400);
        final checkout = FakeCheckoutRepository(
          onQuote: (_) async => compStayQuote(totalMinor: 175400),
        );
        await tester.pumpWidget(
          TestApp(
            platform: platform,
            services: testServices(session, checkout: checkout, today: compNow),
            home: CheckoutPage(
              session: session,
              repository: checkout,
              offer: offer,
            ),
          ),
        );
        await tester.pumpAndSettle();
        // The final total: one Amount, read as the formatted string.
        expect(find.bySemanticsLabel(RegExp(r'USD 1,754\.00')), findsWidgets);
        expect(find.bySemanticsLabel(RegExp(r'USD 1754')), findsNothing);
        // The stub's Pay and the consent sentence carry it too.
        expect(find.text('Pay USD 1,754.00'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp(r'^Pay USD 1,754\.00$')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            RegExp(r'I accept the total of USD 1,754\.00 and the booking'),
          ),
          findsOneWidget,
        );
        semantics.dispose();
      });
    }

    testWidgets('a booking line reads a grouped amount as an amount', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StayPrice(
              payNow: 175400,
              payAtProperty: 2500,
              currency: 'USD',
            ),
          ),
        ),
      );
      // Each amount is one Amount (code and figure), spoken whole.
      for (final amount in ['USD 1,754.00', 'USD 25.00', 'USD 1,779.00']) {
        expect(
          find.byWidgetPredicate((w) => w is Amount && w.text == amount),
          findsOneWidget,
          reason: amount,
        );
      }
    });
  });

  group('decision 125 (1): a decline clears consent with the payment, name '
      'and email', () {
    for (final platform in _platforms) {
      testWidgets('${_name(platform)}: payment, name, email and consent '
          'cleared together', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(420, 2400);
        addTearDown(tester.view.reset);
        final transport = FakeTransport();
        final session = await testSession(
          transport: transport,
          signedInAs: 'traveler_A',
        );
        final checkout = FakeCheckoutRepository();
        transport.on(
          'POST',
          '/v1/bookings',
          (_) => throw const TravelFailure('payment_declined', status: 402),
        );
        await tester.pumpWidget(
          TestApp(
            platform: platform,
            services: testServices(session, checkout: checkout),
            home: CheckoutPage(
              session: session,
              repository: checkout,
              offer: hotelOffer,
            ),
          ),
        );
        await tester.pumpAndSettle();
        ConsentRow consent() =>
            tester.widget<ConsentRow>(find.byType(ConsentRow));
        ChoiceGroup<TestPayment> group() =>
            tester.widget(find.byType(ChoiceGroup<TestPayment>));
        FilledButton pay() => tester.widget<FilledButton>(_stubPill());
        // First entry: the default payment is chosen, consent is not.
        expect(group().value, TestPayment.approved);
        expect(consent().value, isFalse);
        expect(pay().onPressed, isNull);

        await tester.enterText(
          field('Traveler name (optional)'),
          'Sample Traveler',
        );
        await tester.enterText(
          field('Contact email (optional)'),
          'traveler@example.com',
        );
        final box = find.byKey(const ValueKey('checkout-consent'));
        await tester.ensureVisible(box);
        await tester.pumpAndSettle();
        await tester.tap(box);
        await tester.pump();
        expect(consent().value, isTrue);
        await tester.tap(find.text('Pay USD 316.00'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'The test payment was declined. Choose another test payment and '
            'try again.',
          ),
          findsOneWidget,
        );
        String text(String label) =>
            tester.widget<TextField>(field(label)).controller!.text;
        expect(group().value, isNull);
        expect(text('Traveler name (optional)'), isEmpty);
        expect(text('Contact email (optional)'), isEmpty);
        expect(consent().value, isFalse);
        expect(pay().onPressed, isNull);

        // Choosing a payment alone does not enable Pay: consent is given
        // again.
        await tester.tap(find.text('Approved test payment'));
        await tester.pump();
        expect(pay().onPressed, isNull);
        await tester.tap(box);
        await tester.pump();
        expect(pay().onPressed, isNotNull);
      });
    }
  });

  group('decision 125 (4): Back from a receipt never opens checkout', () {
    late FakeTransport transport;
    late FakeCheckoutRepository checkout;
    late Completer<Map<String, dynamic>>? held;

    int purchases() => transport.requests
        .where((request) => request.uri.path == '/v1/bookings')
        .length;

    Finder checkouts() => find.byType(CheckoutPage, skipOffstage: false);

    Future<void> openApp(WidgetTester tester, TargetPlatform platform) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 2600);
      addTearDown(tester.view.reset);
      transport = FakeTransport();
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      held = null;
      transport.on('POST', '/v1/bookings', (_) {
        if (held case final held?) return held.future;
        return trip().toJson();
      });
      checkout = FakeCheckoutRepository();
      await tester.pumpWidget(
        TestApp(
          platform: platform,
          services: testServices(session, checkout: checkout),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () =>
                      AppNavigator.push(context, OfferDetailsRoute(hotelOffer)),
                  child: const Text('Open offer'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open offer'));
      await tester.pumpAndSettle();
      expect(find.text('Hotel details'), findsOneWidget);
    }

    /// Opens checkout from the page's stub, or from the price details sheet
    /// the stub's facts open.
    Future<void> review(WidgetTester tester, {required bool fromSheet}) async {
      if (fromSheet) {
        await tester.tap(
          find.descendant(of: priceStub().first, matching: find.byType(Amount)),
        );
        await tester.pumpAndSettle();
        expect(priceStub(), findsNWidgets(2));
        await tester.tap(find.text('Review final quote').last);
      } else {
        await tester.tap(find.text('Review final quote'));
      }
      await tester.pumpAndSettle();
      expect(find.text('Checkout'), findsOneWidget);
    }

    /// Consents, opens checkout's price details sheet and pays from its
    /// stub: the sheet is still closing when the purchase answers.
    Future<void> payFromSheet(WidgetTester tester, {bool twice = false}) async {
      final consent = find.byKey(const ValueKey('checkout-consent'));
      await tester.ensureVisible(consent);
      await tester.pumpAndSettle();
      await tester.tap(consent);
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: priceStub().first,
          matching: find.text(hotelOffer.title),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Price details'), findsOneWidget);
      final pay = find.text('Pay USD 316.00').last;
      final node = twice ? tester.getSemantics(pay).id : null;
      await tester.tap(pay);
      if (node != null) {
        // A second activation before the next frame (TalkBack, Switch
        // Control or an automation click), on the closing sheet's Pay.
        tester.binding.renderViews.first.owner!.semanticsOwner!.performAction(
          node,
          SemanticsAction.tap,
        );
      }
      await tester.pump();
    }

    /// System Back (Android's Back, the iOS edge swipe's pop), then frames
    /// without settling: a revealed checkout would keep its ring turning.
    Future<void> systemBack(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    void expectDetailsOnly(WidgetTester tester) {
      expect(find.text('Hotel details'), findsOneWidget);
      expect(checkouts(), findsNothing);
      expect(find.text('Checkout'), findsNothing);
      // No new quote was requested, and one purchase was sent.
      expect(checkout.quoted, hasLength(1));
      expect(purchases(), 1);
    }

    for (final platform in _platforms) {
      final name = _name(platform);

      testWidgets('$name: pay from the price details sheet, then Back', (
        tester,
      ) async {
        await openApp(tester, platform);
        await review(tester, fromSheet: false);
        await payFromSheet(tester);
        await tester.pumpAndSettle();
        expect(find.byType(ReceiptPage), findsOneWidget);
        // Checkout left the stack once the receipt covered it.
        expect(checkouts(), findsNothing);
        await systemBack(tester);
        expectDetailsOnly(tester);
      });

      testWidgets('$name: after a text size change on the receipt', (
        tester,
      ) async {
        await openApp(tester, platform);
        await review(tester, fromSheet: false);
        await payFromSheet(tester);
        await tester.pumpAndSettle();
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        tester.platformDispatcher.textScaleFactorTestValue = 1;
        await tester.pumpAndSettle();
        await systemBack(tester);
        expectDetailsOnly(tester);
      });

      testWidgets('$name: after the app is paused and resumed during the '
          'purchase', (tester) async {
        await openApp(tester, platform);
        await review(tester, fromSheet: false);
        held = Completer();
        await payFromSheet(tester);
        final binding = tester.binding;
        for (final state in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          binding.handleAppLifecycleStateChanged(state);
        }
        held!.complete(trip().toJson());
        await tester.pump();
        for (final state in const [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpAndSettle();
        expect(find.byType(ReceiptPage), findsOneWidget);
        await systemBack(tester);
        expectDetailsOnly(tester);
      });

      testWidgets('$name: after cancelling on the receipt', (tester) async {
        await openApp(tester, platform);
        await review(tester, fromSheet: false);
        await payFromSheet(tester);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Review cancellation'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm cancellation'));
        await tester.pumpAndSettle();
        expect(find.text('Booking cancelled'), findsWidgets);
        await systemBack(tester);
        expectDetailsOnly(tester);
      });

      testWidgets('$name: checkout entered from the price details sheet', (
        tester,
      ) async {
        await openApp(tester, platform);
        await review(tester, fromSheet: true);
        await payFromSheet(tester);
        await tester.pumpAndSettle();
        expect(find.byType(ReceiptPage), findsOneWidget);
        expect(checkouts(), findsNothing);
        await systemBack(tester);
        expectDetailsOnly(tester);
      });

      testWidgets('$name: a second tap on the sheet\'s Pay never closes the '
          'page under it', (tester) async {
        await openApp(tester, platform);
        await review(tester, fromSheet: false);
        final semantics = tester.ensureSemantics();
        held = Completer();
        await payFromSheet(tester, twice: true);
        // Checkout stays on the stack while its payment is checked: the
        // second activation closed nothing more than the sheet.
        expect(find.text('Checkout'), findsOneWidget);
        expect(
          ModalRoute.of(tester.element(find.byType(CheckoutPage)))!.isActive,
          isTrue,
        );
        expect(checkouts(), findsOneWidget);
        held!.complete(trip().toJson());
        await tester.pumpAndSettle();
        expect(find.byType(ReceiptPage), findsOneWidget);
        await systemBack(tester);
        expectDetailsOnly(tester);
        semantics.dispose();
      });
    }
  });

  group('decision 125 (8): the iOS checkout dock', () {
    Future<void> pumpDock(
      WidgetTester tester,
      Device device, {
      Reader reader = const Reader(),
      Completer<Map<String, dynamic>>? held,
    }) async {
      await tester.runAsync(loadBrandFonts);
      applyDevice(tester, device, reader);
      tester.view.physicalSize = device.physical;
      final transport = FakeTransport();
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      if (held != null) {
        transport.on('POST', '/v1/bookings', (_) => held.future);
      }
      final checkout = FakeCheckoutRepository(
        onQuote: (_) async => compStayQuote(),
        cancellation: CancellationStatus.fromJson(compFeeTier),
      );
      await tester.pumpWidget(
        AppScope(
          services: testServices(session, checkout: checkout, today: compNow),
          child: themed(
            device,
            CheckoutPage(
              session: session,
              repository: checkout,
              offer: compStay(),
            ),
          ),
        ),
      );
      await settle(tester);
    }

    Future<void> consent(WidgetTester tester) async {
      final box = find.byKey(const ValueKey('checkout-consent'));
      await tester.ensureVisible(box);
      await settle(tester);
      await tester.tap(box);
      await settle(tester);
    }

    double labelWidth(WidgetTester tester, String label) {
      final t = DjlType.of(tester.element(priceStub().first));
      final painter = TextPainter(
        text: TextSpan(text: label, style: t.button),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    RenderParagraph title(WidgetTester tester) =>
        tester.renderObject<RenderParagraph>(
          find.descendant(
            of: priceStub().first,
            matching: find.text('The Harbourfront'),
          ),
        );

    testWidgets('iOS 100%: "The Harbourfront" whole beside a Pay sized to '
        'its labels, with Pay disabled and enabled', (tester) async {
      await pumpDock(tester, iPhone17Pro);
      // The pill holds its widest phase label and its margins, no more.
      final widest = math.max(
        labelWidth(tester, 'Pay USD 486.00'),
        labelWidth(tester, 'Checking payment'),
      );
      for (final enabled in [false, true]) {
        if (enabled) await consent(tester);
        final pay = tester.widget<FilledButton>(_stubPill());
        expect(pay.onPressed, enabled ? isNotNull : isNull);
        final paragraph = title(tester);
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(paragraph.text.toPlainText(), 'The Harbourfront');
        // One line, as the comp draws it.
        expect(
          paragraph
              .getBoxesForSelection(
                const TextSelection(baseOffset: 0, extentOffset: 16),
              )
              .map((box) => box.top)
              .toSet(),
          hasLength(1),
        );
        expect(
          tester.getSize(_stubPill()).width,
          moreOrLessEquals((widest + 20).ceilToDouble() + 1, epsilon: .01),
        );
        // Side by side: the vertical perforation's notches.
        final border =
            (tester
                            .widget<DecoratedBox>(
                              find
                                  .descendant(
                                    of: priceStub().first,
                                    matching: find.byWidgetPredicate(
                                      (w) =>
                                          w is DecoratedBox &&
                                          w.decoration is ShapeDecoration,
                                    ),
                                  )
                                  .first,
                            )
                            .decoration
                        as ShapeDecoration)
                    .shape
                as TicketBorder;
        expect(border.notchX, isNotNull);
      }
    });

    testWidgets('iOS: a title too long for one line takes two before an '
        'ellipsis, never split inside a word', (tester) async {
      await tester.runAsync(loadBrandFonts);
      applyDevice(tester, iPhone17Pro, const Reader());
      tester.view.physicalSize = iPhone17Pro.physical;
      await tester.pumpWidget(
        themed(
          iPhone17Pro,
          const Align(
            alignment: Alignment.bottomCenter,
            child: PriceStub(
              lead: 'The Harbourfront Residences and Marina Suites',
              caption: 'Jan 8 – 10 · 2 nights',
              action: 'Pay USD 486.00',
              leadIsAmount: false,
              reserveLabels: ['Pay USD 486.00', 'Checking payment'],
              onOpen: _noop,
              onAction: _noop,
            ),
          ),
        ),
      );
      await settle(tester);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text('The Harbourfront Residences and Marina Suites'),
      );
      final lines = paragraph
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 45),
          )
          .map((box) => box.top)
          .toSet();
      expect(lines, hasLength(2));
      expect(paragraph.didExceedMaxLines, isTrue);
    });

    // PM decision 129 (13) extends decision 125 (8)'s dock sizing to
    // Android: Pay sized to its labels (no ring's room), the title whole.
    testWidgets('Android 100%: the dock sizes Pay to its labels and shows '
        '"The Harbourfront" whole (PM decision 129 (13))', (tester) async {
      await pumpDock(tester, androidPhone);
      final widest = math.max(
        labelWidth(tester, 'Pay USD 486.00'),
        labelWidth(tester, 'Checking payment'),
      );
      expect(
        tester.getSize(_stubPill()).width,
        moreOrLessEquals((widest + 20).ceilToDouble() + 1, epsilon: .01),
      );
      final paragraph = title(tester);
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(paragraph.text.toPlainText(), 'The Harbourfront');
    });

    for (final device in devices) {
      for (final reduce in [false, true]) {
        testWidgets('${device.name}${reduce ? ' reduced motion' : ''}: '
            '"Checking payment" centred over a visible, centred progress, '
            'the pill\'s width kept', (tester) async {
          final held = Completer<Map<String, dynamic>>();
          await pumpDock(
            tester,
            device,
            reader: Reader(reduceMotion: reduce),
            held: held,
          );
          await consent(tester);
          final rest = tester.getRect(_stubPill());
          await tester.tap(find.text('Pay USD 486.00'));
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          final pill = tester.getRect(_stubPill());
          expect(pill, rest);
          final label = tester.getRect(
            find.descendant(
              of: priceStub().first,
              matching: find.text('Checking payment'),
            ),
          );
          // The label is centred in the pill, both ways.
          expect(
            label.center.dx,
            moreOrLessEquals(pill.center.dx, epsilon: .5),
          );
          expect(
            label.center.dy,
            moreOrLessEquals(pill.center.dy, epsilon: .5),
          );
          // No ring beside it; the progress line is centred under it,
          // inside the pill, at its full size.
          expect(
            find.descendant(
              of: priceStub().first,
              matching: find.byType(CircularProgressIndicator),
            ),
            findsNothing,
          );
          final progress = find.descendant(
            of: priceStub().first,
            matching: find.byType(BusyLine),
          );
          expect(progress, findsOneWidget);
          final line = tester.getRect(progress);
          expect(line.size, const Size(BusyLine.length, BusyLine.thickness));
          expect(line.center.dx, moreOrLessEquals(pill.center.dx, epsilon: .5));
          expect(line.top, greaterThanOrEqualTo(label.bottom));
          expect(line.bottom, lessThanOrEqualTo(pill.bottom - 4));
          // Visible: Ink on Lemon, well above the 3:1 a graphic needs, and
          // a whole segment at every moment.
          final color = tester.widget<BusyLine>(progress).color;
          expect(_contrast(color, DjlColor.lemon), greaterThan(4.5));
          for (var phase = 0.0; phase <= 1; phase += .125) {
            final (start, end) = BusyLine.segmentAt(phase);
            expect(start, greaterThanOrEqualTo(0));
            expect(end, lessThanOrEqualTo(1));
            expect(end - start, moreOrLessEquals(BusyLine.segment));
          }
          expect(BusyLine.segmentAt(null), (0.0, BusyLine.stillValue));
          // Still under reduced motion: nothing asks for another frame.
          await tester.pump(const Duration(milliseconds: 500));
          expect(tester.binding.hasScheduledFrame, reduce ? isFalse : isTrue);
          held.complete(trip().toJson());
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  });

  group('decision 125 (8): the price details sheet\'s stub rests where the '
      'page\'s stub rests', () {
    Widget app(Device device, AppServices services, Widget home) => AppScope(
      services: services,
      child: MaterialApp(
        theme: travelAppTheme(platform: device.platform),
        onGenerateRoute: AppRouter.onGenerateRoute,
        onUnknownRoute: AppRouter.onUnknownRoute,
        builder: (context, child) => DjlReaderSettings(child: child!),
        home: home,
      ),
    );

    for (final device in devices) {
      testWidgets('${device.name} 100%: hotel detail', (tester) async {
        await tester.runAsync(loadBrandFonts);
        applyDevice(tester, device, const Reader());
        tester.view.physicalSize = device.physical;
        final session = await testSession(signedInAs: 'traveler_A');
        await tester.pumpWidget(
          app(
            device,
            testServices(session),
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => AppNavigator.push(
                      context,
                      OfferDetailsRoute(hotelOffer),
                    ),
                    child: const Text('Open offer'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open offer'));
        await tester.pumpAndSettle();
        final page = _capsule(tester);
        await tester.tap(
          find.descendant(of: priceStub().first, matching: find.byType(Amount)),
        );
        await tester.pumpAndSettle();
        expect(find.text('Price details'), findsWidgets);
        expect(priceStub(), findsNWidgets(2));
        final sheet = _capsule(tester, index: 1);
        expect(sheet.top, moreOrLessEquals(page.top, epsilon: .5));
        expect(sheet.bottom, moreOrLessEquals(page.bottom, epsilon: .5));
        expect(sheet.left, moreOrLessEquals(page.left, epsilon: .5));
        expect(sheet.right, moreOrLessEquals(page.right, epsilon: .5));
      });

      testWidgets('${device.name} 100%: checkout', (tester) async {
        await tester.runAsync(loadBrandFonts);
        applyDevice(tester, device, const Reader());
        tester.view.physicalSize = device.physical;
        final session = await testSession(signedInAs: 'traveler_A');
        final checkout = FakeCheckoutRepository(
          onQuote: (_) async => compStayQuote(),
        );
        await tester.pumpWidget(
          app(
            device,
            testServices(session, checkout: checkout, today: compNow),
            CheckoutPage(
              session: session,
              repository: checkout,
              offer: compStay(),
            ),
          ),
        );
        await settle(tester);
        final page = _capsule(tester);
        await tester.tap(
          find.descendant(
            of: priceStub().first,
            matching: find.text('The Harbourfront'),
          ),
        );
        await settle(tester);
        expect(priceStub(), findsNWidgets(2));
        final sheet = _capsule(tester, index: 1);
        expect(sheet.top, moreOrLessEquals(page.top, epsilon: .5));
        expect(sheet.bottom, moreOrLessEquals(page.bottom, epsilon: .5));
        expect(sheet.left, moreOrLessEquals(page.left, epsilon: .5));
        expect(sheet.right, moreOrLessEquals(page.right, epsilon: .5));
        await tester.pumpWidget(const SizedBox());
      });
    }
  });

  group('decision 125 (10): the consent row scrolls fully above the stub', () {
    final offers = <(String, Offer, Quote)>[
      ('hotel', hotelOffer, hotelQuote),
      ('flight', flightOffer, compFareQuoteFor(flightOffer)),
      ('car', carOffer, carQuote),
    ];
    for (final device in devices) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        for (final (kind, offer, quote) in offers) {
          testWidgets('${device.name} ${(scale * 100).round()}% $kind', (
            tester,
          ) async {
            await tester.runAsync(loadBrandFonts);
            applyDevice(tester, device, Reader(textScale: scale));
            tester.view.physicalSize = device.physical;
            final session = await testSession(signedInAs: 'traveler_A');
            final checkout = FakeCheckoutRepository(
              onQuote: (_) async => quote,
            );
            await tester.pumpWidget(
              AppScope(
                services: testServices(session, checkout: checkout),
                child: themed(
                  device,
                  CheckoutPage(
                    session: session,
                    repository: checkout,
                    offer: offer,
                  ),
                ),
              ),
            );
            await settle(tester);
            final scroll = tester
                .state<ScrollableState>(
                  find
                      .descendant(
                        of: find.byType(CheckoutPage),
                        matching: find.byType(Scrollable),
                      )
                      .first,
                )
                .position;
            scroll.jumpTo(scroll.maxScrollExtent);
            await settle(tester);
            final consent = tester.getRect(
              find.byKey(const ValueKey('consent-card')),
            );
            final stub = _capsule(tester);
            expect(
              consent.bottom,
              lessThanOrEqualTo(stub.top),
              reason: 'consent $consent, stub $stub',
            );
            // The whole row is on screen, and the checkbox's centre takes
            // the tap.
            final box = find.byKey(const ValueKey('checkout-consent'));
            final hit = tester.hitTestOnBinding(tester.getCenter(box));
            expect(
              hit.path.any((entry) => entry.target == tester.renderObject(box)),
              isTrue,
            );
            await tester.pumpWidget(const SizedBox());
          });
        }
      }
    }
  });
}

void _noop() {}

/// A quote for [offer] at its own total, held well past the test clock.
Quote compFareQuoteFor(Offer offer) => Quote(
  id: 'synthetic-${offer.kind}-quote',
  offerId: offer.id,
  currency: offer.currency,
  totalMinor: offer.totalMinor,
  expiresAt: '2027-01-07T15:15:00Z',
  terms: offer.terms,
);
