// Checkout rules pinned by the P4 review (docs/design/mobile.md 5, 6.10,
// 6.15, 7.3; PM decisions 74 and 75): the price stub reserves the labels of
// its current phase only and sits beside its facts on a phone, an in-page
// stub clears the home indicator, a document title never breaks inside a
// word, a failed quote request reads as offline or as an error in the money
// area, and the price details sheet follows the Retry-After wait.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/offer_kind.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/checkout/presentation/widgets/checkout_document.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../goldens/harness.dart';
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
    Size size = const Size(420, 2400),
    double padBottom = 0,
    bool reduceMotion = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    if (padBottom > 0) {
      tester.view.padding = FakeViewPadding(bottom: padBottom);
      tester.view.viewPadding = FakeViewPadding(bottom: padBottom);
    }
    addTearDown(tester.view.reset);
    // A fresh page, never the previous one's state.
    await tester.pumpWidget(const SizedBox());
    transport = FakeTransport();
    session = await testSession(transport: transport, signedInAs: 'traveler_A');
    final services = testServices(
      session,
      checkout: checkout ?? FakeCheckoutRepository(),
    );
    await tester.pumpWidget(
      TestApp(
        services: services,
        disableAnimations: reduceMotion,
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

  group('the stub reserves its phase only (PM decision 74)', () {
    testWidgets('paying, then the test verification', (tester) async {
      await pumpCheckout(tester);
      expect(stub(tester).reserveLabels, [
        'Pay USD 316.00',
        'Checking payment',
      ]);
      transport.on(
        'POST',
        '/v1/bookings',
        (_) =>
            throw const TravelFailure('payment_step_up_required', status: 402),
      );
      await consentAndPay(tester);
      await tester.pumpAndSettle();
      expect(stub(tester).action, 'Complete test verification');
      expect(stub(tester).reserveLabels, [
        'Complete test verification',
        'Checking payment',
      ]);
    });

    testWidgets('the retry, and nothing reserved for a one-label phase', (
      tester,
    ) async {
      await pumpCheckout(tester);
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw const TravelFailure('offline', uncertain: true),
      );
      await consentAndPay(tester);
      await tester.pumpAndSettle();
      expect(stub(tester).action, 'Retry same purchase');
      expect(stub(tester).reserveLabels, [
        'Retry same purchase',
        'Checking purchase',
      ]);

      await pumpCheckout(
        tester,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async =>
              throw const TravelFailure('quote_expired', status: 409),
        ),
      );
      expect(stub(tester).action, 'Request fresh quote');
      expect(stub(tester).reserveLabels, isEmpty);
    });

    testWidgets('on a phone at 100% the stub sits beside its facts', (
      tester,
    ) async {
      await tester.runAsync(loadBrandFonts);
      applyDevice(tester, iPhone17Pro, const Reader());
      tester.view.physicalSize = iPhone17Pro.physical;
      transport = FakeTransport();
      session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      final repository = FakeCheckoutRepository(
        onQuote: (_) async => compStayQuote(),
      );
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, checkout: repository, today: compNow),
          platform: TargetPlatform.iOS,
          home: CheckoutPage(
            session: session,
            repository: repository,
            offer: compStay(),
          ),
        ),
      );
      await settle(tester);
      final perforation = tester.widget<Perforation>(
        find.descendant(of: priceStub(), matching: find.byType(Perforation)),
      );
      // Side by side: the perforation stands upright between the facts and
      // the action (stacked, it lies flat under the facts).
      expect(perforation.vertical, isTrue);
      expect(
        find.descendant(of: priceStub(), matching: find.text('Pay USD 486.00')),
        findsOneWidget,
      );
    });
  });

  testWidgets('an in-page stub clears the home indicator at the end of the '
      'page', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const inset = 34.0;
    await pumpCheckout(tester, size: const Size(420, 900), padBottom: inset);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(SingleChildScrollView).first,
        matching: priceStub(),
      ),
      findsOneWidget,
    );
    final pay = find.descendant(
      of: priceStub(),
      matching: find.bySubtype<ButtonStyleButton>(),
    );
    expect(
      tester.getBottomLeft(priceStub()).dy,
      lessThanOrEqualTo(900 - inset),
    );
    expect(tester.getBottomLeft(pay).dy, lessThanOrEqualTo(900 - inset));
  });

  group('a title never breaks inside a word (PM decision 75)', () {
    const photo = AssetImage('assets/images/stays/harbourfront.webp');
    // Beside the 56 pt photo the document keeps its 20 pt padding on each
    // side and a 12 pt gap.
    const beside = DjlSpace.lg * 2 + facePhotoSide + DjlSpace.sm;

    /// The widest word of [title] in the quote title's style at [scale]
    /// (measured, so the rule holds for whatever font is loaded), and
    /// [facePhoto] for a document as wide as [width] makes of it.
    Future<(double, ImageProvider?)> photoAt(
      WidgetTester tester,
      String title, {
      required double scale,
      required double Function(double widest) width,
    }) async {
      final face = OfferFace(
        title: title,
        subtitle: '',
        caption: '',
        photo: photo,
      );
      late double widest;
      ImageProvider? shown;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Builder(
              builder: (context) {
                widest = 0;
                for (final word in title.split(' ')) {
                  final painter = TextPainter(
                    text: TextSpan(text: word, style: quoteTitleStyle(context)),
                    textDirection: TextDirection.ltr,
                    textScaler: MediaQuery.textScalerOf(context),
                  )..layout();
                  if (painter.width > widest) widest = painter.width;
                  painter.dispose();
                }
                shown = facePhoto(context, face, width(widest));
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      return (widest, shown);
    }

    testWidgets('the photo stays while every word fits beside it', (
      tester,
    ) async {
      for (final scale in const [1.0, 1.3, 1.5]) {
        final (_, kept) = await photoAt(
          tester,
          'The Harbourfront',
          scale: scale,
          width: (widest) => widest + beside,
        );
        expect(kept, photo, reason: 'at ${scale}x');
      }
    });

    testWidgets('a word that would not fit beside it drops the photo, on '
        'the page too', (tester) async {
      late double widest;
      for (final scale in const [1.0, 1.3, 1.5]) {
        final (measured, kept) = await photoAt(
          tester,
          'The Harbourfront',
          scale: scale,
          width: (widest) => widest + beside - 1,
        );
        expect(kept, isNull, reason: 'at ${scale}x');
        widest = measured;
      }
      // From 175% the photo leaves whatever the title.
      final (_, large) = await photoAt(
        tester,
        'A B',
        scale: 1.75,
        width: (widest) => widest + 2000,
      );
      expect(large, isNull);

      Future<void> page(double width) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: width,
                    child: quoteFace(OfferFace.of(compStay(), OfferKind.hotel)),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      // widest is "Harbourfront" at 150%.
      await page(widest + beside - 1);
      expect(find.byType(PhotoFrame), findsNothing);
      expect(find.text('The Harbourfront'), findsOneWidget);
      await page(widest + beside + 1);
      expect(find.byType(PhotoFrame), findsOneWidget);
    });
  });

  group('a failed quote request reads in the money area (mobile.md 6.15)', () {
    InlineNotice notice(WidgetTester tester) => tester.widget<InlineNotice>(
      find.byKey(const ValueKey('quote-failure')),
    );

    testWidgets('a lost connection is a Warning with the wifi-off glyph', (
      tester,
    ) async {
      await pumpCheckout(
        tester,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async =>
              throw const TravelFailure('offline', uncertain: true),
        ),
      );
      expect(notice(tester).tone, DjlTone.warning);
      expect(notice(tester).icon, TravelIcons.offline);
      expect(
        notice(tester).message,
        'Connection interrupted. Check your connection and try again.',
      );
      expect(stub(tester).action, 'Request fresh quote');
      expect(stub(tester).onAction, isNotNull);
      expect(inPage(find.byKey(const ValueKey('quote-document'))), findsOne);
    });

    testWidgets('any other failure is an Error; a refused offer is not a '
        'failure', (tester) async {
      await pumpCheckout(
        tester,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async => throw refusal(500, 'INTERNAL'),
        ),
      );
      expect(notice(tester).tone, DjlTone.error);
      expect(notice(tester).icon, isNull);

      await pumpCheckout(
        tester,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async =>
              throw const TravelFailure('sold_out', status: 409),
        ),
      );
      expect(find.byKey(const ValueKey('quote-failure')), findsNothing);
      expect(
        find.descendant(
          of: find.byType(StatusCard),
          matching: find.text(
            'This offer is unavailable. Go back to choose another.',
          ),
        ),
        findsOneWidget,
      );
    });
  });

  for (final reduceMotion in const [false, true]) {
    testWidgets('a decline brings the payment group into view '
        '${reduceMotion ? 'at once under reduced motion' : 'with a scroll'}', (
      tester,
    ) async {
      await pumpCheckout(
        tester,
        size: const Size(420, 1000),
        reduceMotion: reduceMotion,
      );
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
      final scroll = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      scroll.jumpTo(0);
      await tester.pump();
      await tester.tap(find.text('Pay USD 316.00'));
      for (var frame = 0; frame < 3; frame++) {
        await tester.pump();
      }
      expect(
        find.text(
          'The test payment was declined. Choose another test payment and '
          'try again.',
        ),
        findsOneWidget,
      );
      if (reduceMotion) {
        // No animation: the group is in view on the frame after the answer.
        expect(scroll.pixels, greaterThan(0));
      } else {
        expect(scroll.pixels, 0);
        await tester.pump(const Duration(milliseconds: 300));
        expect(scroll.pixels, greaterThan(0));
      }
    });
  }

  testWidgets('a decline clears the payment choice, name and email; a '
      'step-up keeps them (PM decision 61 (9))', (tester) async {
    for (final code in const ['payment_step_up_required', 'payment_declined']) {
      await pumpCheckout(tester);
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw TravelFailure(code, status: 402),
      );
      await tester.enterText(
        field('Traveler name (optional)'),
        'Sample Traveler',
      );
      await tester.enterText(
        field('Contact email (optional)'),
        'traveler@example.com',
      );
      await consentAndPay(tester);
      await tester.pumpAndSettle();
      String text(String label) =>
          tester.widget<TextField>(field(label)).controller!.text;
      final group = tester.widget<ChoiceGroup<TestPayment>>(
        find.byType(ChoiceGroup<TestPayment>),
      );
      final declined = code == 'payment_declined';
      expect(
        text('Traveler name (optional)'),
        declined ? '' : 'Sample Traveler',
      );
      expect(
        text('Contact email (optional)'),
        declined ? '' : 'traveler@example.com',
      );
      expect(group.value, declined ? isNull : TestPayment.approved);
    }
  });

  testWidgets('"Back to results" after a purchase conflict returns to the '
      'results route, past the offer details', (tester) async {
    await pumpCheckout(tester);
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
          builder: (_) => const Scaffold(body: Text('The offer details')),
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
            repository: FakeCheckoutRepository(),
            offer: hotelOffer,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    transport.on(
      'POST',
      '/v1/bookings',
      (_) => throw refusal(
        409,
        'QUOTE_USED',
        message: 'This quote already belongs to a booking. Check My Trips.',
      ),
    );
    await consentAndPay(tester);
    await tester.pumpAndSettle();
    expect(find.text('Check My Trips'), findsOneWidget);
    await tester.tap(find.text('Back to results'));
    await tester.pumpAndSettle();
    expect(find.text('Stays in Belize City'), findsOneWidget);
    expect(find.text('The offer details'), findsNothing);
    expect(find.byType(CheckoutPage), findsNothing);
  });

  testWidgets('the price details sheet offers Pay once a Retry-After wait '
      'ends', (tester) async {
    await pumpCheckout(tester);
    var calls = 0;
    transport.on('POST', '/v1/bookings', (_) {
      calls++;
      throw refusal(429, 'RATE_LIMITED', retryAfter: '2');
    });
    await consentAndPay(tester);
    expect(calls, 1);
    await tester.tap(
      find.descendant(of: priceStub(), matching: find.text(hotelOffer.title)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final foot = find.descendant(
      of: find.byType(PriceDetailsSheet),
      matching: priceStub(),
    );
    expect(tester.widget<PriceStub>(foot).onAction, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.widget<PriceStub>(foot).onAction, isNotNull);
  });
}
