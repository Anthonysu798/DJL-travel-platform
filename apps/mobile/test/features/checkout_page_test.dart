import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/ui/fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/sign_in_driver.dart';
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

void main() {
  late FakeTransport transport;
  late TravelerSession session;

  Future<AppServices> setUpCheckout(
    WidgetTester tester, {
    required Offer offer,
    FakeCheckoutRepository? checkout,
    bool signedIn = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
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
        home: CheckoutPage(
          session: session,
          repository: services.checkout,
          offer: offer,
          showDemoProfiles: services.showDemoProfiles,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return services;
  }

  Finder payButton() => action('Pay USD 316.00', kind: ActionKind.primary);

  testWidgets('pay stays disabled until the total and terms are accepted', (
    tester,
  ) async {
    await setUpCheckout(tester, offer: hotelOffer);
    expect(
      find.text('I accept the total of USD 316.00 and the booking terms.'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(payButton()).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
    expect(tester.widget<FilledButton>(payButton()).onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
    expect(tester.widget<FilledButton>(payButton()).onPressed, isNull);
  });

  testWidgets('pay is disabled while the purchase is being checked', (
    tester,
  ) async {
    await setUpCheckout(tester, offer: hotelOffer);
    final pending = Completer<Map<String, dynamic>>();
    var purchases = 0;
    transport.on('POST', '/v1/bookings', (_) {
      purchases++;
      return pending.future;
    });
    transport.on('GET', '/v1/trips/synthetic-trip', (_) => trip().toJson());
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
    await tester.tap(payButton());
    await tester.pump();

    final checking = action('Checking payment', kind: ActionKind.primary);
    expect(tester.widget<FilledButton>(checking).onPressed, isNull);
    await tester.tap(checking, warnIfMissed: false);
    await tester.pump();
    expect(purchases, 1);

    pending.complete(trip().toJson());
    await tester.pumpAndSettle();
    expect(find.text('Trip receipt'), findsOneWidget);
  });

  testWidgets('an invalid optional email blocks payment with an inline error', (
    tester,
  ) async {
    await setUpCheckout(tester, offer: hotelOffer);
    var purchases = 0;
    transport.on('POST', '/v1/bookings', (_) {
      purchases++;
      return trip().toJson();
    });
    await tester.enterText(
      field('Contact email (optional)'),
      'traveler@example',
    );
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
    await tester.tap(payButton());
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Enter a contact email like name@example.com, or leave it blank.',
      ),
      findsOneWidget,
    );
    expect(purchases, 0);
    final email = tester.widget<TextField>(field('Contact email (optional)'));
    expect(email.focusNode!.hasFocus, isTrue);
  });

  testWidgets('a valid purchase opens the receipt with trimmed details', (
    tester,
  ) async {
    await setUpCheckout(tester, offer: hotelOffer);
    Map<String, dynamic>? sent;
    transport.on('POST', '/v1/bookings', (request) {
      sent = request.body;
      expect(request.headers['Idempotency-Key'], isNotEmpty);
      return trip().toJson();
    });
    transport.on('GET', '/v1/trips/synthetic-trip', (_) => trip().toJson());
    await tester.enterText(
      field('Traveler name (optional)'),
      '  Example Traveler ',
    );
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
    await tester.tap(payButton());
    await tester.pumpAndSettle();

    expect(sent, {
      'quoteId': 'synthetic-quote',
      'paymentToken': 'tok_mock_success',
      'acceptedTotalMinor': 31600,
      'passengerName': 'Example Traveler',
    });
    expect(find.text('Trip receipt'), findsOneWidget);
    expect(statusPill('Booking confirmed'), findsOneWidget);
  });

  testWidgets('saved details prefill the form on request', (tester) async {
    await setUpCheckout(
      tester,
      offer: hotelOffer,
      checkout: FakeCheckoutRepository(
        onSaved: () async => const Account(
          saved: true,
          name: 'Example Traveler',
          email: 'traveler@example.com',
        ),
      ),
    );
    await tester.tap(find.text('Use saved details'));
    await tester.pump();
    expect(find.text('Example Traveler'), findsOneWidget);
    expect(find.text('traveler@example.com'), findsOneWidget);
  });

  testWidgets('a repriced quote says so and still needs consent', (
    tester,
  ) async {
    await setUpCheckout(
      tester,
      offer: hotelOffer,
      checkout: FakeCheckoutRepository(
        onQuote: (_) async => const Quote(
          id: 'repriced',
          offerId: 'mock-hotel',
          currency: 'USD',
          totalMinor: 33000,
          expiresAt: '2027-01-01T00:00:00Z',
          terms: 'Synthetic refundable terms.',
        ),
      ),
    );
    expect(
      find.text('New quote. The previous total was USD 316.00.'),
      findsOneWidget,
    );
    final pay = action('Pay USD 330.00', kind: ActionKind.primary);
    expect(tester.widget<FilledButton>(pay).onPressed, isNull);
  });

  testWidgets('a sold-out flight offers the flight-specific way back', (
    tester,
  ) async {
    await setUpCheckout(
      tester,
      offer: flightOffer,
      checkout: FakeCheckoutRepository(
        onQuote: (_) async =>
            throw const TravelFailure('sold_out', status: 409),
      ),
    );
    expect(
      find.text('This offer is unavailable. Go back to choose another.'),
      findsOneWidget,
    );
    expect(find.text('Back to flight search'), findsOneWidget);
  });

  testWidgets('an unknown kind fails closed without requesting a quote', (
    tester,
  ) async {
    final checkout = FakeCheckoutRepository();
    await setUpCheckout(tester, offer: unknownKindOffer, checkout: checkout);
    expect(checkout.quoted, isEmpty);
    expect(
      find.textContaining('not available in this version'),
      findsOneWidget,
    );
    expect(find.textContaining('Pay'), findsNothing);
    expect(find.text('Back to flight search'), findsNothing);
  });

  testWidgets('signed out checkout asks for sign-in before quoting', (
    tester,
  ) async {
    final checkout = FakeCheckoutRepository();
    await setUpCheckout(
      tester,
      offer: hotelOffer,
      checkout: checkout,
      signedIn: false,
    );
    expect(checkout.quoted, isEmpty);
    await openSignIn(tester);
    expect(find.text('Sign in with email'), findsOneWidget);

    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
    await tester.tap(find.text('Sign in as Traveler B'));
    await tester.pumpAndSettle();
    expect(checkout.quoted, [hotelOffer]);
    expect(payButton(), findsOneWidget);
  });

  group('server field errors and Retry-After', () {
    TravelFailure refused(String code, String message, String field) =>
        TravelFailure.fromResponse(400, {
          'error': {'code': code, 'message': message, 'field': field},
        });

    BrandField input(WidgetTester tester, String label) =>
        tester.widget<BrandField>(fieldBlock(label));

    bool enabled(WidgetTester tester, String label) =>
        tester
            .widget<ButtonStyleButton>(
              find.ancestor(
                of: find.text(label),
                matching: find.bySubtype<ButtonStyleButton>(),
              ),
            )
            .onPressed !=
        null;

    testWidgets('a refused traveler name shows under the name input', (
      tester,
    ) async {
      await setUpCheckout(tester, offer: hotelOffer);
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw refused(
          'INVALID_TRAVELER',
          'Enter a valid passenger name.',
          'passengerName',
        ),
      );
      await tester.enterText(
        field('Traveler name (optional)'),
        'Synthetic Traveler',
      );
      await tester.tap(find.byKey(const ValueKey('checkout-consent')));
      await tester.pump();
      await tester.tap(payButton());
      await tester.pumpAndSettle();

      expect(
        input(tester, 'Traveler name (optional)').error,
        'Enter a valid passenger name.',
      );
      expect(input(tester, 'Contact email (optional)').error, isNull);
      expect(find.text('Enter a valid passenger name.'), findsOneWidget);
      expect(find.textContaining('passengerName'), findsNothing);
      final name = tester.widget<TextField>(field('Traveler name (optional)'));
      expect(name.focusNode!.hasFocus, isTrue);
    });

    testWidgets('a refused contact email shows under the email input', (
      tester,
    ) async {
      await setUpCheckout(tester, offer: hotelOffer);
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw refused(
          'INVALID_TRAVELER',
          'Enter a valid contact email.',
          'contactEmail',
        ),
      );
      await tester.tap(find.byKey(const ValueKey('checkout-consent')));
      await tester.pump();
      await tester.tap(payButton());
      await tester.pumpAndSettle();
      expect(
        input(tester, 'Contact email (optional)').error,
        'Enter a valid contact email.',
      );
      expect(input(tester, 'Traveler name (optional)').error, isNull);
    });

    testWidgets('a refusal without a known field stays a page notice', (
      tester,
    ) async {
      await setUpCheckout(tester, offer: hotelOffer);
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw refused(
          'INVALID_QUANTITY',
          'A car rental has one driver.',
          'quantity',
        ),
      );
      await tester.tap(find.byKey(const ValueKey('checkout-consent')));
      await tester.pump();
      await tester.tap(payButton());
      await tester.pumpAndSettle();
      expect(find.text('A car rental has one driver.'), findsOneWidget);
      expect(input(tester, 'Traveler name (optional)').error, isNull);
      expect(input(tester, 'Contact email (optional)').error, isNull);
    });

    testWidgets('a pickup that started sends the traveler back to search', (
      tester,
    ) async {
      await setUpCheckout(
        tester,
        offer: carOffer,
        checkout: FakeCheckoutRepository(onQuote: (_) async => carQuote),
      );
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw refused(
          'INVALID_DATES',
          'Choose a pickup time in the future.',
          'pickupDate',
        ),
      );
      await tester.enterText(field('Lead driver name'), 'Synthetic Driver');
      // The car form is long enough that consent starts below the pay bar.
      await tester.ensureVisible(
        find.byKey(const ValueKey('checkout-consent')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('checkout-consent')));
      await tester.pump();
      await tester.tap(action('Pay USD 132.21', kind: ActionKind.primary));
      await tester.pumpAndSettle();
      expect(find.text('Choose a pick-up time in the future.'), findsOneWidget);
      expect(find.text('Back to car search'), findsOneWidget);
      expect(find.textContaining('Pay USD'), findsNothing);
      expect(find.textContaining('pickupDate'), findsNothing);
    });

    testWidgets('a quote refused for its dates offers another car', (
      tester,
    ) async {
      await setUpCheckout(
        tester,
        offer: carOffer,
        checkout: FakeCheckoutRepository(
          onQuote: (_) async => throw refused(
            'INVALID_DATES',
            'Choose a drop-off after pickup.',
            'endDate',
          ),
        ),
      );
      expect(find.text('Choose a drop-off after pick-up.'), findsOneWidget);
      expect(find.text('Back to car search'), findsOneWidget);
      expect(find.text('Request fresh quote'), findsNothing);
    });

    testWidgets('Retry-After holds a fresh quote with a countdown', (
      tester,
    ) async {
      var calls = 0;
      final checkout = FakeCheckoutRepository(
        onQuote: (_) async {
          if (calls++ == 0) {
            throw TravelFailure.fromResponse(429, {
              'error': {'code': 'RATE_LIMITED', 'message': 'x'},
            }, retryAfter: '2');
          }
          return hotelQuote;
        },
      );
      await setUpCheckout(tester, offer: hotelOffer, checkout: checkout);
      expect(find.text('Try again in 2 seconds.'), findsOneWidget);
      expect(enabled(tester, 'Request fresh quote'), isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('Try again in'), findsNothing);
      expect(enabled(tester, 'Request fresh quote'), isTrue);
      await tester.tap(find.text('Request fresh quote'));
      await tester.pumpAndSettle();
      expect(checkout.quoted, hasLength(2));
      expect(payButton(), findsOneWidget);
    });

    testWidgets('a busy purchase waits before the same purchase is retried', (
      tester,
    ) async {
      await setUpCheckout(tester, offer: hotelOffer);
      var purchases = 0;
      transport.on('POST', '/v1/bookings', (_) {
        if (purchases++ == 0) {
          throw TravelFailure.fromResponse(503, {
            'error': {'code': 'SERVICE_BUSY', 'message': 'x'},
          }, retryAfter: '3');
        }
        return trip().toJson();
      });
      await tester.tap(find.byKey(const ValueKey('checkout-consent')));
      await tester.pump();
      await tester.tap(payButton());
      await tester.pump();
      await tester.pump();
      expect(find.text('Retry same purchase'), findsOneWidget);
      expect(find.text('Try again in 3 seconds.'), findsOneWidget);
      expect(enabled(tester, 'Retry same purchase'), isFalse);
      await tester.tap(find.text('Retry same purchase'), warnIfMissed: false);
      await tester.pump();
      expect(purchases, 1);
      await tester.pump(const Duration(seconds: 3));
      expect(enabled(tester, 'Retry same purchase'), isTrue);
      await tester.tap(find.text('Retry same purchase'));
      await tester.pumpAndSettle();
      expect(purchases, 2);
      expect(find.text('Trip receipt'), findsOneWidget);
    });
  });
}
