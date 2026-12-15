import 'dart:async';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/data/checkout_repository.dart';
import 'package:djl_travel/features/trips/data/trips_repository.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/sign_in_driver.dart';
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

/// PM decision 15 (mobile). The traveler API ends a session after 15 idle
/// minutes (services/api/src/security/core.mjs), so the fresh quote a
/// traveler requests after waiting out a cancellation deadline can be
/// answered 401. The app used to treat that like an account switch and pop
/// every screen back to Explore without a word (the silent pop seen in Wave
/// 2e). Now an auth failure says "Your session ended. Sign in again." and
/// returns to sign-in: checkout signs in on its own page, any other screen
/// closes and the sign-in screen opens.

const _ended = 'Your session ended. Sign in again.';
const _unauthorized = TravelFailure('unauthorized', status: 401);

void main() {
  late FakeTransport transport;
  late TravelerSession session;

  NavigatorState navigator(WidgetTester tester) =>
      tester.state<NavigatorState>(find.byType(Navigator).first);

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    transport = FakeTransport();
    session = await testSession(transport: transport, signedInAs: 'traveler_A');
    await tester.pumpWidget(
      TravelApp(
        services: testServices(
          session,
          // The real repositories, so a 401 runs through TravelApi.
          checkout: ApiCheckoutRepository(session.api),
          trips: ApiTripsRepository(session.api),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a 401 on the quote keeps checkout open and asks to sign in', (
    tester,
  ) async {
    await pumpApp(tester);
    var quotes = 0;
    transport
      ..on('POST', '/v1/quotes', (_) {
        if (quotes++ == 0) throw _unauthorized;
        return hotelQuote.toJson();
      })
      ..on('GET', '/v1/account', (_) => {'saved': false});
    navigator(tester).pushNamed(
      CheckoutRoute.pathName,
      arguments: const CheckoutRoute(hotelOffer),
    );
    await tester.pumpAndSettle();

    expect(session.alias, isNull);
    expect(session.ended, isTrue);
    // Not popped: checkout is still the screen under the sign-in sheet (the
    // Android full-screen dialog puts it offstage), with the reason.
    expect(find.text('Checkout', skipOffstage: false), findsOneWidget);
    expect(find.text(hotelOffer.title, skipOffstage: false), findsOneWidget);
    expect(find.text(_ended), findsOneWidget);
    await openSignIn(tester);
    expect(find.text('Sign in with email'), findsOneWidget);
    expect(find.text('Find a stay'), findsNothing);
    expect(find.textContaining('Pay USD', skipOffstage: false), findsNothing);

    // Signing in again quotes on the same page.
    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
    await tester.tap(find.text('Sign in as Traveler A'));
    await tester.pumpAndSettle();
    expect(session.ended, isFalse);
    expect(quotes, 2);
    expect(find.text('Checkout'), findsOneWidget);
    expect(find.text(_ended), findsNothing);
    expect(find.text('Pay USD 316.00'), findsOneWidget);
  });

  testWidgets('what was entered for the ended session is cleared', (
    tester,
  ) async {
    await pumpApp(tester);
    transport
      ..on('POST', '/v1/quotes', (_) => hotelQuote.toJson())
      ..on('GET', '/v1/account', (_) => {'saved': false});
    navigator(tester).pushNamed(
      CheckoutRoute.pathName,
      arguments: const CheckoutRoute(hotelOffer),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      field('Traveler name (optional)'),
      'Synthetic Traveler',
    );
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();

    // Any authenticated call refused with 401 ends the session.
    transport.on('GET', '/v1/trips', (_) => throw _unauthorized);
    await expectLater(
      session.api.client.trips(),
      throwsA(isA<TravelFailure>()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Checkout', skipOffstage: false), findsOneWidget);
    expect(find.text(_ended), findsOneWidget);

    // Only the first session expired. The new Home inbox fetches B's
    // trips as soon as B signs in, including under a checkout route.
    transport.on('GET', '/v1/trips', (_) => {'items': [], 'nextCursor': null});
    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
    await openSignIn(tester);
    await tester.tap(find.text('Sign in as Traveler B'));
    await tester.pumpAndSettle();
    // A fresh quote and an empty form: nothing typed or accepted for the
    // ended session carries over.
    expect(find.text('Synthetic Traveler'), findsNothing);
    expect(session.alias, 'traveler_B');
    final consent = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('checkout-consent')),
    );
    expect(consent.value, isFalse);
  });

  testWidgets('late saved details from A cannot prefill checkout for B', (
    tester,
  ) async {
    await pumpApp(tester);
    final old = Completer<Map<String, dynamic>>();
    var reads = 0;
    transport
      ..on('POST', '/v1/quotes', (_) => hotelQuote.toJson())
      ..on(
        'GET',
        '/v1/account',
        (_) => reads++ == 0 ? old.future : {'saved': false},
      )
      ..on('GET', '/v1/trips', (_) => {'items': [], 'nextCursor': null});
    navigator(tester).pushNamed(
      CheckoutRoute.pathName,
      arguments: const CheckoutRoute(hotelOffer),
    );
    await tester.pumpAndSettle();
    expect(reads, 1);
    session.api.onUnauthorized!();
    await tester.pumpAndSettle();
    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
    await openSignIn(tester);
    await tester.tap(find.text('Sign in as Traveler B'));
    await tester.pumpAndSettle();
    expect(session.alias, 'traveler_B');
    expect(reads, 2);
    old.complete({
      'saved': true,
      'name': 'Synthetic A',
      'email': 'a@example.invalid',
    });
    await tester.pumpAndSettle();
    expect(find.text('Use saved details'), findsNothing);
    expect(find.text('Checkout'), findsOneWidget);
  });

  testWidgets('a 401 on the purchase keeps its key for the same account', (
    tester,
  ) async {
    await pumpApp(tester);
    final keys = <String>[];
    transport
      ..on('POST', '/v1/quotes', (_) => hotelQuote.toJson())
      ..on('GET', '/v1/account', (_) => {'saved': false})
      ..on('POST', '/v1/bookings', (request) {
        keys.add(request.headers['Idempotency-Key']!);
        if (keys.length == 1) throw _unauthorized;
        return trip().toJson();
      });
    navigator(tester).pushNamed(
      CheckoutRoute.pathName,
      arguments: const CheckoutRoute(hotelOffer),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
    await tester.tap(find.text('Pay USD 316.00'));
    await tester.pumpAndSettle();
    expect(find.text('Checkout', skipOffstage: false), findsOneWidget);
    expect(find.text(_ended), findsOneWidget);

    // The same traveler signs in again: the purchase that may have been
    // sent is recovered with its own key, never a new one.
    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
    await openSignIn(tester);
    await tester.tap(find.text('Sign in as Traveler A'));
    await tester.pumpAndSettle();
    expect(session.pendingPurchase?.key, keys.single);
    // The 401 that ended the old session is not shown as a failure of the
    // new one (review regression: "Sign in to continue." used to stay next
    // to "Retry same purchase" after signing in again).
    expect(find.text('Retry same purchase'), findsOneWidget);
    expect(find.text('Sign in to continue.'), findsNothing);
    await tester.tap(find.text('Retry same purchase'));
    await tester.pumpAndSettle();
    expect(keys, hasLength(2));
    expect(keys.toSet(), hasLength(1));
    expect(find.text('Trip receipt'), findsOneWidget);
  });

  testWidgets('a 401 elsewhere closes the screen and opens sign-in with the '
      'reason', (tester) async {
    await pumpApp(tester);
    var reads = 0;
    // The receipt reads the trip when it opens; the session has ended by
    // the time the traveler refreshes it.
    transport.on('GET', '/v1/trips/synthetic-trip', (_) {
      if (reads++ == 0) return trip().toJson();
      throw _unauthorized;
    });
    final receipt = ReceiptRoute(trip());
    navigator(tester).pushNamed(receipt.path, arguments: receipt);
    await tester.pumpAndSettle();
    expect(find.text('Trip receipt'), findsOneWidget);

    await tester.tap(find.text('Refresh status'));
    await tester.pumpAndSettle();
    expect(session.alias, isNull);
    // The private receipt is gone; the sign-in screen says why.
    expect(find.text('Trip receipt'), findsNothing);
    expect(find.text(_ended), findsOneWidget);
    await openSignIn(tester);
    expect(find.text('Sign in with email'), findsOneWidget);

    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
    await tester.tap(find.text('Sign in as Traveler A'));
    await tester.pumpAndSettle();
    expect(session.alias, 'traveler_A');
    expect(find.text(_ended), findsNothing);
    expect(
      tester.widget<DjlTabBar>(find.byType(DjlTabBar)).selected,
      DjlSection.explore,
    );
  });

  testWidgets('signing out still returns home without a sign-in screen', (
    tester,
  ) async {
    await pumpApp(tester);
    transport
      ..on('DELETE', '/v1/session', (_) => <String, dynamic>{})
      ..on('GET', '/v1/trips/synthetic-trip', (_) => trip().toJson());
    final receipt = ReceiptRoute(trip());
    navigator(tester).pushNamed(receipt.path, arguments: receipt);
    await tester.pumpAndSettle();
    await session.signOut();
    await tester.pumpAndSettle();
    expect(session.ended, isFalse);
    expect(find.text('Trip receipt'), findsNothing);
    expect(find.text(_ended), findsNothing);
    expect(
      tester.widget<DjlTabBar>(find.byType(DjlTabBar)).selected,
      DjlSection.home,
    );
  });
}
