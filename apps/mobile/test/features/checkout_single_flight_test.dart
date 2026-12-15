import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

/// PM decision 20: mobile checkout is single-flight and never stacks. A
/// double tap on "Review final quote" opens one checkout; after a purchase
/// the receipt leaves no checkout beneath it, so Back from the receipt lands
/// on the offer details and a second purchase is never one Back away.

const _review = 'Review final quote';
const _pay = 'Pay USD 316.00';

void main() {
  late FakeTransport transport;
  late TravelerSession session;
  late FakeCheckoutRepository checkout;
  late List<Completer<Map<String, dynamic>>> bookings;

  List<String> sentKeys() => [
    for (final request in transport.requests)
      if (request.uri.path == '/v1/bookings')
        request.headers['Idempotency-Key']!,
  ];

  /// Every CheckoutPage in the tree, including one hidden under another
  /// route (offstage), which a stacked checkout would be.
  Finder checkouts() => find.byType(CheckoutPage, skipOffstage: false);

  /// Home with one button that opens the offer details, so the stack is
  /// home -> details -> checkout, as in the app.
  Future<void> pumpApp(
    WidgetTester tester, {
    Future<Quote> Function(Offer offer)? onQuote,
    bool answerBookings = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    transport = FakeTransport();
    session = await testSession(transport: transport, signedInAs: 'traveler_A');
    bookings = [];
    transport.on('POST', '/v1/bookings', (_) {
      if (answerBookings) return trip(id: 'synthetic-trip').toJson();
      final answer = Completer<Map<String, dynamic>>();
      bookings.add(answer);
      return answer.future;
    });
    checkout = FakeCheckoutRepository(onQuote: onQuote);
    await tester.pumpWidget(
      TestApp(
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

  Future<void> pay(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
    await tester.tap(find.text(_pay));
    await tester.pumpAndSettle();
  }

  testWidgets('a double tap on "Review final quote" opens one checkout', (
    tester,
  ) async {
    await pumpApp(tester);
    final review = find.text(_review);
    // Two taps in the same frame (a fast double tap on Android), then a third
    // while the checkout route animates in.
    final point = tester.getCenter(review.hitTestable());
    await tester.tapAt(point);
    // A second physical tap can already hit the route's pointer barrier.
    await tester.tapAt(point);
    await tester.pump();
    await tester.tapAt(point);
    await tester.pumpAndSettle();

    expect(checkouts(), findsOneWidget);
    expect(checkout.quoted, hasLength(1));

    // Back from that single checkout returns to the details, not to a
    // second checkout.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(checkouts(), findsNothing);
    expect(find.text('Hotel details'), findsOneWidget);
  });

  testWidgets('two accessibility taps on "Review final quote" (TalkBack, '
      'or an automation double click) open one checkout', (tester) async {
    // Accessibility actions are not stopped by the pointer absorber the
    // navigator raises for the frame after a push: two clicks delivered
    // before the next frame pushed two checkouts with the unguarded button
    // (one way the Android stack under the receipt can arise).
    final semantics = tester.ensureSemantics();
    await pumpApp(tester);
    final id = tester.getSemantics(find.text(_review)).id;
    // What TalkBack or an automation click sends: a tap action on the node.
    final owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
    void click() => owner.performAction(id, SemanticsAction.tap);
    // Two clicks delivered before the next frame, then a third while the
    // checkout animates in.
    click();
    click();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    click();
    await tester.pumpAndSettle();

    expect(checkouts(), findsOneWidget);
    expect(checkout.quoted, hasLength(1));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Hotel details'), findsOneWidget);
    expect(checkouts(), findsNothing);
    semantics.dispose();
  });

  testWidgets('once its checkout has closed, the offer opens checkout again', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text(_review));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(checkouts(), findsNothing);

    await tester.tap(find.text(_review));
    await tester.pumpAndSettle();
    expect(checkouts(), findsOneWidget);
    expect(checkout.quoted, hasLength(2));
  });

  testWidgets('openCheckout refuses a second push while the first is on the '
      'stack', (tester) async {
    await pumpApp(tester);
    final details = tester.element(find.text(_review));
    expect(AppNavigator.openCheckout(details, hotelOffer), isTrue);
    expect(AppNavigator.openCheckout(details, hotelOffer), isFalse);
    await tester.pumpAndSettle();
    expect(checkouts(), findsOneWidget);
    // Another offer is not blocked by this one.
    final other = Offer.fromJson({...hotelOffer.toJson(), 'id': 'other-hotel'});
    final top = tester.element(find.text('Checkout'));
    expect(AppNavigator.openCheckout(top, other), isTrue);
    await tester.pumpAndSettle();
    expect(checkouts(), findsNWidgets(2));
  });

  testWidgets('after a purchase, Back from the receipt lands on the details '
      'and no second purchase can be reached', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text(_review));
    await tester.pumpAndSettle();
    await pay(tester);

    expect(find.byType(ReceiptPage), findsOneWidget);
    expect(find.text('Trip receipt'), findsOneWidget);
    expect(sentKeys(), hasLength(1));
    // No checkout is left under the receipt.
    expect(checkouts(), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Hotel details'), findsOneWidget);
    expect(checkouts(), findsNothing);
    expect(find.text(_pay), findsNothing);

    // Back again leaves the details for home: there is no checkout anywhere
    // in the history to pay a second time.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Open offer'), findsOneWidget);
    expect(backControl(), findsNothing);
    expect(sentKeys(), hasLength(1));
  });

  testWidgets('a receipt removes every checkout beneath it, even two that '
      'were stacked', (tester) async {
    // Reproduces the Android report: two live checkouts on the stack (pushed
    // without the guard). Paying the top one must not leave the other one
    // under the receipt.
    await pumpApp(tester);
    final details = tester.element(find.text(_review));
    unawaited(AppNavigator.push(details, const CheckoutRoute(hotelOffer)));
    await tester.pumpAndSettle();
    final first = tester.element(find.text('Checkout'));
    unawaited(AppNavigator.push(first, const CheckoutRoute(hotelOffer)));
    await tester.pumpAndSettle();
    expect(checkouts(), findsNWidgets(2));

    await pay(tester);
    expect(find.text('Trip receipt'), findsOneWidget);
    expect(checkouts(), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Hotel details'), findsOneWidget);
    expect(checkouts(), findsNothing);
    expect(sentKeys(), hasLength(1));
  });

  testWidgets('the fresh-quote path is single-flight too', (tester) async {
    var calls = 0;
    final second = Completer<Quote>();
    await pumpApp(
      tester,
      onQuote: (_) {
        calls++;
        if (calls == 1) {
          return Future.error(
            TravelFailure.fromResponse(409, {
              'error': {'code': 'QUOTE_EXPIRED', 'message': 'x'},
            }),
          );
        }
        return second.future;
      },
    );
    await tester.tap(find.text(_review));
    await tester.pumpAndSettle();
    final fresh = find.text('Request fresh quote');
    expect(fresh, findsOneWidget);

    // A double tap on "Request fresh quote" asks for one quote.
    await tester.tap(fresh);
    await tester.tap(fresh, warnIfMissed: false);
    await tester.pump();
    expect(calls, 2);
    expect(find.text('Request fresh quote'), findsNothing);

    second.complete(hotelQuote);
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(checkouts(), findsOneWidget);

    // The fresh quote pays once, and Back from the receipt lands on the
    // details.
    await pay(tester);
    expect(find.text('Trip receipt'), findsOneWidget);
    expect(sentKeys(), hasLength(1));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Hotel details'), findsOneWidget);
    expect(checkouts(), findsNothing);
  });

  testWidgets('a double tap on "Retry same purchase" sends one request with '
      'the same key, and its receipt leaves no checkout behind', (
    tester,
  ) async {
    await pumpApp(tester, answerBookings: false);
    await tester.tap(find.text(_review));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
    await tester.tap(find.text(_pay));
    await tester.pump();
    bookings.single.completeError(
      const TravelFailure('offline', uncertain: true),
    );
    await tester.pumpAndSettle();
    final retry = find.text('Retry same purchase');
    expect(retry, findsOneWidget);

    await tester.tap(retry);
    await tester.tap(retry, warnIfMissed: false);
    await tester.pump();
    expect(sentKeys(), hasLength(2));
    expect(sentKeys().toSet(), hasLength(1));

    bookings.last.complete(trip(id: 'synthetic-trip').toJson());
    await tester.pumpAndSettle();
    expect(find.text('Trip receipt'), findsOneWidget);
    expect(checkouts(), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Hotel details'), findsOneWidget);
    expect(sentKeys(), hasLength(2));
  });
}
