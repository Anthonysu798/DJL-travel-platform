// Round 9, lane K (checkout and money), PM decision 132:
// (2)  checkout's Final total uses the receipt's money layout: the code and
//      the figure are unbreakable pieces that stack when they do not fit
//      side by side, and a figure wider than its line scales down instead
//      of wrapping inside ('USD 62' / '2.00'); every [Amount] does the same;
// (5)  checkout enters "Retry same purchase" only for the stored purchase
//      of the offer it opens; another offer is quoted as normal and its
//      stored purchase stays for My Trips' pending panel;
// (16) the "Checking payment" progress line keeps clear space under its
//      label at 200% and AX5;
// (19) a checkout section heading never renders smaller than its field
//      labels;
// (20) opening and closing Price details always shows a money stub.
import 'dart:async';
import 'dart:convert';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/data/checkout_repository.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart' show money;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/text_scan.dart' show paragraphsOnScreen;
import 'r6_text_scan_test.dart'
    show ScanDevice, launchScan, scanAndroid, scanIPhone, scanServices;
import 'trips/trip_fixtures.dart';
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import 'checkout/checkout_fixtures.dart';

/// The readers each platform is checked at: 100% and 200%, and on iOS the
/// largest accessibility size (AX5, 312%).
List<double> _scales(Device device) => [1.0, 2.0, if (device.ios) 3.12];

String _pct(double scale) => '${(scale * 100).round()}%';

/// Totals whose figures are 6 to 9 characters: "622.00", "-31.60" is not a
/// total, so the grouped "6,220.00" (8) and "62,200.00" (9) follow, with
/// "316.00" from the CU10 journey.
const _totals = [31600, 62200, 622000, 6220000];

/// Pumps checkout for the comp stay at [totalMinor] on [device], signed in
/// as traveler_A, optionally with [pending] stored for the account.
Future<(TravelerSession, FakeCheckoutRepository, FakeTransport)> _pumpCheckout(
  WidgetTester tester,
  Device device, {
  Reader reader = const Reader(),
  int totalMinor = 48600,
  Offer? offer,
  SubmittedPurchase? pending,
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
  if (pending != null) session.pendingPurchase = pending;
  if (held != null) {
    transport.on('POST', '/v1/bookings', (_) => held.future);
  }
  final checkout = FakeCheckoutRepository(
    onQuote: (_) async => compStayQuote(totalMinor: totalMinor),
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
          offer: offer ?? compStay(totalMinor: totalMinor),
        ),
      ),
    ),
  );
  await settle(tester);
  return (session, checkout, transport);
}

/// The Final total's amount paragraph ([text]) in the quote document.
Finder _finalTotal(String text) => find.descendant(
  of: find.descendant(
    of: find.byKey(const ValueKey('quote-document')),
    matching: find.byType(LedgerTotal),
  ),
  matching: find.byWidgetPredicate(
    (widget) => widget is RichText && widget.text.toPlainText() == text,
  ),
);

/// The line tops of [text]'s characters [start] to [end] in [paragraph].
Set<double> _tops(RenderParagraph paragraph, int start, int end) => {
  for (final box in paragraph.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: end),
  ))
    box.top.roundToDouble(),
};

/// Checks that [amount]'s paragraph keeps its figure on one line, its code
/// whole on one line, and stays inside [bounds]: the money layout of PM
/// decision 132 (2).
void _expectWholeFigure(
  WidgetTester tester,
  Finder amount,
  String text, {
  required Rect bounds,
  String reason = '',
}) {
  final paragraph = tester.renderObject<RenderParagraph>(amount);
  expect(paragraph.text.toPlainText(), text);
  final (code, figure) = Amount.split(text);
  final figureStart =
      text.length - figure.length + (figure.startsWith('-') ? 1 : 0);
  expect(
    _tops(paragraph, figureStart, text.length),
    hasLength(1),
    reason: '$reason: the figure of "$text" breaks across lines',
  );
  if (code != null) {
    final codeStart = text.indexOf(code);
    expect(
      _tops(paragraph, codeStart, codeStart + code.length),
      hasLength(1),
      reason: '$reason: the code of "$text" breaks',
    );
  }
  final drawn = tester.getRect(amount);
  expect(
    drawn.right,
    lessThanOrEqualTo(bounds.right + .5),
    reason: '$reason: "$text" is drawn past its line',
  );
  expect(drawn.left, greaterThanOrEqualTo(bounds.left - .5));
}

/// A money string as drawn: an optional minus, the currency code, the
/// spaces (or no-break spaces) after it, and the figure.
final _moneyPattern = RegExp(
  '(-?)([A-Z]{3})[ \u00A0\u2060]+(-?[0-9][0-9,]*(?:\\.[0-9]+)?)',
);

/// Every money figure on screen drawn across two lines, and every code
/// split from itself: "USD 31" / "6.00" (PM decision 132 (2)).
List<String> moneySplitsOnScreen() {
  final found = <String>[];
  for (final paragraph in paragraphsOnScreen()) {
    if (!paragraph.attached || !paragraph.hasSize) continue;
    final text = paragraph.text.toPlainText();
    for (final match in _moneyPattern.allMatches(text)) {
      final figureStart = match.end - match.group(3)!.length;
      for (final (start, end) in [
        (figureStart, match.end),
        (
          match.start + match.group(1)!.length,
          match.start + match.group(1)!.length + 3,
        ),
      ]) {
        final tops = <int>{};
        for (var i = start; i < end; i++) {
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: i, extentOffset: i + 1),
          );
          if (boxes.isEmpty || boxes.first.right - boxes.first.left <= 0) {
            continue;
          }
          tops.add(boxes.first.top.round());
        }
        if (tops.length > 1) {
          found.add('"${match.group(0)}" split in "$text"');
        }
      }
    }
  }
  return found;
}

/// Reads [moneySplitsOnScreen] down every vertical scroll view on screen.
Future<List<String>> scanMoney(WidgetTester tester) async {
  final found = <String>{...moneySplitsOnScreen()};
  final scrollables = find
      .byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
      )
      .evaluate()
      .map((element) => (element as StatefulElement).state as ScrollableState)
      .toList();
  for (final state in scrollables) {
    if (!state.mounted) continue;
    final position = state.position;
    if (!position.hasContentDimensions || position.maxScrollExtent <= 0) {
      continue;
    }
    final step = position.viewportDimension * .5;
    for (
      var offset = position.minScrollExtent;
      offset < position.maxScrollExtent + step;
      offset += step
    ) {
      if (!state.mounted) break;
      position.jumpTo(offset.clamp(0, position.maxScrollExtent));
      await tester.pump();
      found.addAll(moneySplitsOnScreen());
    }
  }
  return found.toList()..sort();
}

DateTime _now() => DateTime(2027, 1, 7, 9);

BuildContext _home(WidgetTester tester) =>
    tester.element(find.byType(TravelHome));

Future<void> _push(WidgetTester tester, AppRoute<Object?> route) async {
  AppNavigator.push(_home(tester), route);
  await tester.pumpAndSettle();
}

/// Scrolls the page until [finder] is built and in view, then taps it.
Future<void> _tapIn(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .hitTestable()
          .first,
    );
  }
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first, warnIfMissed: false);
  await tester.pumpAndSettle();
}

/// The money surfaces the audit reads at [total] (a figure of 6 to 9
/// characters): checkout quoted, with its price details sheet and with a
/// pending purchase, the stay detail and its sheet, the receipt confirmed
/// and cancelled with its refund tracker, the cancellation sheet, My Trips
/// and Explore.
List<
  (String, Future<AppServices> Function(), Future<void> Function(WidgetTester))
>
_moneySurfaces(int total) {
  final stay = compStay(totalMinor: total);
  FakeCheckoutRepository checkout() => FakeCheckoutRepository(
    onQuote: (_) async => compStayQuote(totalMinor: total),
    cancellation: CancellationStatus.fromJson(compFeeTier),
  );
  final confirmed = stayTrip(totalMinor: total);
  final cancelled = stayTrip(
    totalMinor: total,
    status: 'cancelled',
    refundStatus: 'settled',
    refundedMinor: total - 2500,
    cancellation: const {'tier': 'none'},
  );
  Future<AppServices> receipt(Trip trip) => scanServices(
    trips: FakeTripsRepository(
      onGet: (_) async => trip,
      onList: (_) async => TripPage(items: [trip], nextCursor: null),
      onCancellationQuote: (_) async => CancellationQuote.fromJson({
        'id': 'synthetic-cancel-quote',
        'tripId': trip.id,
        'feeMinor': 2500,
        'refundMinor': total - 2500,
        'currency': 'USD',
        'expiresAt': compExpiry,
        'tier': 'fee',
        'deadlineAt': '2027-01-07T20:00:00.000Z',
      }),
    ),
  );
  return [
    (
      'checkout quoted',
      () => scanServices(checkout: checkout(), today: compNow),
      (tester) => _push(tester, CheckoutRoute(stay)),
    ),
    (
      'checkout price details sheet',
      () => scanServices(checkout: checkout(), today: compNow),
      (tester) async {
        await _push(tester, CheckoutRoute(stay));
        await _tapIn(
          tester,
          find.descendant(
            of: priceStub().first,
            matching: find.text('The Harbourfront'),
          ),
        );
      },
    ),
    (
      'checkout pending purchase',
      () async {
        final transport = FakeTransport()
          ..on(
            'POST',
            '/v1/bookings',
            (_) => throw const TravelFailure('offline', uncertain: true),
          );
        return scanServices(
          transport: transport,
          checkout: checkout(),
          today: compNow,
        );
      },
      (tester) async {
        await _push(tester, CheckoutRoute(stay));
        await _tapIn(tester, find.byKey(const ValueKey('checkout-consent')));
        await _tapIn(tester, find.textContaining(RegExp(r'^Pay USD')));
      },
    ),
    (
      'stay detail',
      () => scanServices(today: compNow),
      (tester) => _push(tester, OfferDetailsRoute(stay)),
    ),
    (
      'stay price details sheet',
      () => scanServices(today: compNow),
      (tester) async {
        await _push(tester, OfferDetailsRoute(stay));
        await _tapIn(
          tester,
          find.descendant(of: priceStub(), matching: find.byType(Amount)),
        );
      },
    ),
    (
      'receipt confirmed',
      () => receipt(confirmed),
      (tester) async {
        AppNavigator.push(_home(tester), ReceiptRoute(confirmed));
        await tester.pumpAndSettle();
      },
    ),
    (
      'receipt cancelled with its refund',
      () => receipt(cancelled),
      (tester) async {
        AppNavigator.push(_home(tester), ReceiptRoute(cancelled));
        await tester.pumpAndSettle();
      },
    ),
    (
      'cancellation sheet',
      () => receipt(confirmed),
      (tester) async {
        AppNavigator.push(_home(tester), ReceiptRoute(confirmed));
        await tester.pumpAndSettle();
        await _tapIn(tester, find.text('Review cancellation'));
      },
    ),
    (
      'My Trips',
      () => receipt(confirmed),
      (tester) async {
        await tester.tap(find.text('My Trips').last);
        await tester.pumpAndSettle();
      },
    ),
    ('Home', () => scanServices(today: compNow), (tester) async {}),
    (
      'Explore',
      () => scanServices(today: compNow),
      (tester) async {
        await tester.tap(tab('Explore'));
        await tester.pumpAndSettle();
      },
    ),
    (
      'hotel results',
      () => scanServices(today: compNow),
      (tester) async {
        final services = AppScope.of(_home(tester));
        final search =
            HotelSearchController(repository: services.hotels, clock: _now)
              ..setDestination('Toronto')
              ..chooseRange(
                checkIn: DateTime(2027, 1, 9),
                checkOut: DateTime(2027, 1, 11),
              );
        addTearDown(search.dispose);
        await search.search();
        await _push(tester, HotelResultsRoute(search));
      },
    ),
    (
      'flight results',
      () => scanServices(today: compNow),
      (tester) async {
        final services = AppScope.of(_home(tester));
        final search = FlightSearchController(
          repository: services.flights,
          clock: _now,
        )..chooseDates(depart: DateTime(2027, 1, 10));
        addTearDown(search.dispose);
        await search.search();
        await _push(tester, FlightResultsRoute(search));
      },
    ),
    (
      'car results',
      () => scanServices(today: compNow),
      (tester) async {
        final services = AppScope.of(_home(tester));
        final search =
            CarSearchController(repository: services.cars, clock: _now)
              ..chooseDate(pickup: true, selection: DateTime(2027, 1, 9))
              ..chooseDate(pickup: false, selection: DateTime(2027, 1, 12));
        addTearDown(search.dispose);
        await search.search();
        await _push(tester, CarResultsRoute(search));
      },
    ),
  ];
}

void main() {
  group('decision 132 (2): the Final total never breaks inside its figure', () {
    for (final device in devices) {
      for (final scale in _scales(device)) {
        for (final total in _totals) {
          final text = money(total, 'USD');
          testWidgets('${device.name} ${_pct(scale)}: $text', (tester) async {
            await _pumpCheckout(
              tester,
              device,
              reader: Reader(textScale: scale),
              totalMinor: total,
            );
            final amount = _finalTotal(text);
            expect(amount, findsOneWidget);
            await tester.ensureVisible(amount);
            await tester.pump();
            final ledger = tester.getRect(
              find.descendant(
                of: find.byKey(const ValueKey('quote-document')),
                matching: find.byType(LedgerTotal),
              ),
            );
            _expectWholeFigure(
              tester,
              amount,
              text,
              bounds: ledger,
              reason: '${device.name} ${_pct(scale)}',
            );
            // Read as the exact formatted amount.
            expect(
              find.byWidgetPredicate(
                (w) => w is Semantics && w.properties.label == text,
              ),
              findsWidgets,
            );
          });
        }
      }
    }
  });

  group('decision 132 (5): checkout recovers only the stored purchase of '
      'the offer it opens', () {
    const pendingSentence =
        'Payment confirmation is pending. Retry to check the same purchase.';
    final stay = compStay();
    // The same stay on other dates: another offer for the same property.
    final otherDates = compStay(
      extra: const {
        'startDate': '2027-01-16',
        'endDate': '2027-01-18',
        'checkIn': '2027-01-16',
        'checkOut': '2027-01-18',
      },
    );
    SubmittedPurchase stored({String? offer, String quoteId = 'other-quote'}) =>
        SubmittedPurchase(
          'synthetic-stored-key',
          Purchase(
            quoteId: quoteId,
            paymentToken: 'tok_mock_success',
            acceptedTotalMinor: 31600,
          ),
          offer: offer,
        );

    List<String> bookingKeys(FakeTransport transport) => [
      for (final request in transport.requests)
        if (request.uri.path == '/v1/bookings')
          request.headers['Idempotency-Key']!,
    ];

    test('the offer key names the offer and the quote request', () {
      expect(checkoutOfferKey(stay), checkoutOfferKey(compStay()));
      expect(checkoutOfferKey(stay), isNot(checkoutOfferKey(otherDates)));
      expect(checkoutOfferKey(stay), isNot(checkoutOfferKey(compFare)));
      final read = SubmittedPurchase.fromJson(
        jsonDecode(jsonEncode(stored(offer: checkoutOfferKey(stay)).toJson()))
            as Map<String, dynamic>,
      );
      expect(read.offer, checkoutOfferKey(stay));
      // A purchase stored before the offer was recorded reads without one.
      final legacy = SubmittedPurchase.fromJson({
        'key': 'k',
        'purchase': const Purchase(
          quoteId: 'q',
          paymentToken: 'tok_mock_success',
          acceptedTotalMinor: 1,
        ).toJson(),
      });
      expect(legacy.offer, isNull);
      expect(stored().toJson().containsKey('offer'), isFalse);
    });

    for (final device in devices) {
      for (final scale in [1.0, 2.0]) {
        final at = '${device.name} ${_pct(scale)}';
        testWidgets('$at: the stored purchase of this offer opens in '
            '"Retry same purchase" with no new quote', (tester) async {
          final pending = stored(offer: checkoutOfferKey(stay));
          final (session, checkout, transport) = await _pumpCheckout(
            tester,
            device,
            reader: Reader(textScale: scale),
            offer: stay,
            pending: pending,
          );
          expect(checkout.quoted, isEmpty);
          expect(find.text(pendingSentence), findsOneWidget);
          expect(
            tester.widget<PriceStub>(priceStub().first).action,
            'Retry same purchase',
          );
          expect(session.pendingPurchase, same(pending));
          expect(bookingKeys(transport), isEmpty);
        });

        for (final (name, pending) in [
          (
            'another offer\'s stored purchase',
            stored(offer: checkoutOfferKey(otherDates)),
          ),
          ('a stored purchase with no recorded offer', stored()),
        ]) {
          testWidgets('$at: $name leaves this offer quoted as normal and '
              'stays for My Trips', (tester) async {
            final (session, checkout, transport) = await _pumpCheckout(
              tester,
              device,
              reader: Reader(textScale: scale),
              offer: stay,
              pending: pending,
            );
            expect(checkout.quoted, hasLength(1));
            expect(checkout.quoted.single.id, stay.id);
            expect(find.text(pendingSentence), findsNothing);
            expect(find.text('Retry same purchase'), findsNothing);
            expect(
              tester.widget<PriceStub>(priceStub().first).action,
              'Pay USD 486.00',
            );
            // The other purchase is untouched, for My Trips' pending panel.
            expect(session.pendingPurchase, same(pending));

            // Pay never replays the other purchase and never turns into its
            // recovery: the session refuses a second purchase until that
            // one is checked, and checkout says so above consent.
            final consent = find.byKey(const ValueKey('checkout-consent'));
            await tester.ensureVisible(consent);
            await settle(tester);
            await tester.tap(consent);
            await settle(tester);
            final pay = find.descendant(
              of: priceStub().first,
              matching: find.byType(FilledButton),
            );
            await tester.ensureVisible(pay);
            await tester.pump();
            await tester.tap(pay);
            await settle(tester);
            expect(bookingKeys(transport), isEmpty);
            expect(
              find.text(
                'Check your previous purchase before starting a new one.',
              ),
              findsOneWidget,
            );
            expect(find.text(pendingSentence), findsNothing);
            expect(find.text('Retry same purchase'), findsNothing);
            expect(session.pendingPurchase, same(pending));
          });
        }
      }

      testWidgets('${device.name}: a purchase started here stores its offer, '
          'and checkout opened again for it recovers it', (tester) async {
        final (session, _, transport) = await _pumpCheckout(
          tester,
          device,
          offer: stay,
        );
        transport.on(
          'POST',
          '/v1/bookings',
          (_) => throw const TravelFailure('offline', uncertain: true),
        );
        final consent = find.byKey(const ValueKey('checkout-consent'));
        await tester.ensureVisible(consent);
        await settle(tester);
        await tester.tap(consent);
        await settle(tester);
        final pay = find.descendant(
          of: priceStub().first,
          matching: find.byType(FilledButton),
        );
        await tester.ensureVisible(pay);
        await tester.pump();
        await tester.tap(pay);
        await settle(tester);
        final kept = session.pendingPurchase!;
        expect(kept.offer, checkoutOfferKey(stay));
        final raw = await const FlutterSecureStorage().read(
          key: 'djl.purchase.http://127.0.0.1:4300.traveler_A',
        );
        expect(
          (jsonDecode(raw!) as Map<String, dynamic>)['offer'],
          checkoutOfferKey(stay),
        );
        expect(find.text(pendingSentence), findsOneWidget);

        // A fresh checkout for the same offer (the app reopened) recovers
        // it; one for another offer quotes.
        final checkout = FakeCheckoutRepository(
          onQuote: (_) async => compStayQuote(),
          cancellation: CancellationStatus.fromJson(compFeeTier),
        );
        for (final (offer, recovers) in [(stay, true), (otherDates, false)]) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            AppScope(
              services: testServices(
                session,
                checkout: checkout,
                today: compNow,
              ),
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
          expect(
            find.text(pendingSentence),
            recovers ? findsOneWidget : findsNothing,
          );
          expect(
            tester.widget<PriceStub>(priceStub().first).action,
            recovers ? 'Retry same purchase' : 'Pay USD 486.00',
          );
        }
        expect(checkout.quoted, hasLength(1));
        expect(session.pendingPurchase, same(kept));
      });
    }
  });

  group('decision 132 (16): the "Checking payment" line keeps clear space '
      'under its label', () {
    for (final device in devices) {
      for (final scale in _scales(device)) {
        for (final reduce in [false, true]) {
          testWidgets('${device.name} ${_pct(scale)}'
              '${reduce ? ' reduced motion' : ''}', (tester) async {
            final held = Completer<Map<String, dynamic>>();
            await _pumpCheckout(
              tester,
              device,
              reader: Reader(textScale: scale, reduceMotion: reduce),
              held: held,
            );
            final pill = find.descendant(
              of: priceStub().first,
              matching: find.byType(FilledButton),
            );
            final consent = find.byKey(const ValueKey('checkout-consent'));
            await tester.ensureVisible(consent);
            await settle(tester);
            await tester.tap(consent);
            await settle(tester);
            await tester.ensureVisible(pill);
            await tester.pump();
            final restHeight = tester.getSize(pill).height;
            await tester.tap(pill);
            await settle(tester);
            final label = find.descendant(
              of: priceStub().first,
              matching: find.text('Checking payment'),
            );
            final paragraph = tester.renderObject<RenderParagraph>(label);
            final drawn = paragraph.textScaler.scale(
              paragraph.text.style!.fontSize!,
            );
            // The space the line keeps at 100% (3 pt under a 15.5 pt label),
            // grown with the label.
            final clear = 3 * drawn / 15.5;
            final text = tester.getRect(label);
            final line = tester.getRect(find.byType(BusyLine).first);
            final box = tester.getRect(pill);
            expect(
              line.top - text.bottom,
              greaterThanOrEqualTo(clear - .01),
              reason: 'the line crowds the label',
            );
            expect(
              box.bottom - line.bottom,
              greaterThanOrEqualTo(clear - .01),
              reason: 'the line crowds the pill\'s edge',
            );
            // Centred under the label, inside the pill.
            expect(line.center.dx, closeTo(text.center.dx, .5));
            expect(box.contains(line.topLeft), isTrue);
            // Nothing moves as Pay turns to "Checking payment".
            expect(tester.getSize(pill).height, restHeight);
            if (scale == 1.0) {
              // At 100% the stub is as it was (decision 125 (8)).
              expect(line.top - text.bottom, closeTo(3, .01));
              expect(box.height, 52);
            }
            held.complete({});
            await tester.pumpWidget(const SizedBox());
          });
        }
      }
    }
  });

  group('decision 132 (20): opening and closing Price details always shows '
      'a money stub', () {
    /// The page's own stub and the sheet's, by where they sit.
    Finder sheetStub() => find.descendant(
      of: find.byType(PriceDetailsSheet),
      matching: find.byType(PriceStub),
    );
    Finder pageStub() =>
        find.byWidgetPredicate((w) => w is PriceStub && !w.sheetOpen);

    /// A stub's facts (its amount, or checkout's title): the part a tap
    /// opens or closes the sheet with, and where the stub is drawn.
    Finder facts(Finder stub) => find
        .descendant(
          of: stub,
          matching: find.byWidgetPredicate(
            (w) => w is Amount || (w is Text && w.data == 'The Harbourfront'),
          ),
        )
        .first;

    /// Pumps frame by frame until the sheet has settled open or gone, and
    /// checks every frame: while the sheet is up its stub is drawn exactly
    /// over the page's (which never moves), so one always shows.
    Future<int> watch(
      WidgetTester tester,
      Rect rest, {
      required bool open,
    }) async {
      var frames = 0;
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(milliseconds: 8));
        frames++;
        expect(tester.getRect(facts(pageStub())), rest, reason: 'frame $i');
        if (sheetStub().evaluate().isNotEmpty) {
          final drawn = tester.getRect(facts(sheetStub()));
          expect(
            (drawn.top - rest.top).abs() < .5 &&
                (drawn.left - rest.left).abs() < .5,
            isTrue,
            reason:
                'frame $i (${open ? 'opening' : 'closing'}): the sheet\'s '
                'stub is drawn at $drawn, the page\'s rests at $rest',
          );
        }
        if (!tester.binding.hasScheduledFrame) break;
      }
      return frames;
    }

    for (final device in [scanIPhone, scanAndroid]) {
      for (final reduce in [false, true]) {
        for (final (name, open)
            in <(String, Future<void> Function(WidgetTester))>[
              (
                'stay detail',
                (tester) => _push(tester, OfferDetailsRoute(compStay())),
              ),
              (
                'checkout',
                (tester) => _push(tester, CheckoutRoute(compStay())),
              ),
            ]) {
          testWidgets(
            '${device.name}${reduce ? ' reduced motion' : ''}: $name',
            (tester) async {
              final services = await scanServices(today: compNow);
              tester.platformDispatcher.accessibilityFeaturesTestValue =
                  FakeAccessibilityFeatures(disableAnimations: reduce);
              addTearDown(
                tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
              );
              await launchScan(tester, device, 1.0, services);
              await open(tester);
              final rest = tester.getRect(facts(pageStub()));
              await tester.tap(facts(pageStub()));
              final opening = await watch(tester, rest, open: true);
              if (!reduce) {
                expect(opening, greaterThan(3), reason: 'the sheet slides');
              }
              await tester.pumpAndSettle();
              expect(find.byType(PriceDetailsSheet), findsOneWidget);
              // At rest the sheet's stub is drawn as laid out, where the
              // page's rests (decision 125 (8)), and takes taps there.
              expect(tester.getRect(facts(sheetStub())), rest);
              await tester.tap(facts(sheetStub()));
              await watch(tester, rest, open: false);
              await tester.pumpAndSettle();
              expect(find.byType(PriceDetailsSheet), findsNothing);
              expect(tester.getRect(facts(pageStub())), rest);
            },
            variant: TargetPlatformVariant.only(device.platform),
          );
        }
      }
    }
  });

  group('decision 132 (19): a checkout section heading never renders '
      'smaller than its field labels', () {
    /// The size [text] is drawn at: its style's size through the scaler its
    /// paragraph draws with.
    double drawnSize(WidgetTester tester, String text) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText() == text,
        ),
      );
      final style = paragraph.text.style!;
      return paragraph.textScaler.scale(style.fontSize!);
    }

    for (final device in devices) {
      for (final scale in [1.0, 1.5, 2.0, if (device.ios) 3.12]) {
        testWidgets('${device.name} ${_pct(scale)}: "Traveler details" and '
            '"Test payment"', (tester) async {
          await _pumpCheckout(tester, device, reader: Reader(textScale: scale));
          for (final (heading, labels) in [
            (
              'Traveler details',
              ['Traveler name (optional)', 'Contact email (optional)'],
            ),
            (
              'Test payment',
              [for (final option in TestPayment.values) option.label],
            ),
          ]) {
            final size = drawnSize(tester, heading);
            for (final label in labels) {
              expect(
                size,
                greaterThanOrEqualTo(drawnSize(tester, label) - .01),
                reason: '"$heading" is drawn smaller than "$label"',
              );
            }
            // Below the size where the cap meets the labels, the heading
            // keeps its capped size exactly (decision 124).
            if (scale <= 1.5) {
              expect(size, closeTo(DjlType.compactSize(19) * scale, .01));
            }
          }
          // Still a heading for screen readers.
          expect(
            find.byWidgetPredicate(
              (w) =>
                  w is Semantics &&
                  (w.properties.header ?? false) &&
                  w.child is FitText &&
                  (w.child! as FitText).text == 'Traveler details',
            ),
            findsOneWidget,
          );
        });
      }
    }
  });

  group('decision 132 (2) audit: no money figure on a money screen breaks '
      'inside', () {
    for (final (device, scale) in <(ScanDevice, double)>[
      (scanIPhone, 1.0),
      (scanIPhone, 2.0),
      (scanIPhone, 3.12),
      (scanAndroid, 1.0),
      (scanAndroid, 2.0),
    ]) {
      for (final total in [62200, 6220000]) {
        for (final (name, services, open) in _moneySurfaces(total)) {
          testWidgets(
            '${device.name} ${_pct(scale)} $name at ${money(total, 'USD')}',
            (tester) async {
              await launchScan(tester, device, scale, await services());
              await open(tester);
              expect(await scanMoney(tester), isEmpty);
              expect(tester.takeException(), isNull);
            },
            variant: TargetPlatformVariant.only(device.platform),
          );
        }
      }
    }
  });

  group('decision 132 (2): every Amount keeps its code and figure whole', () {
    // Any line: the widths a money row, a card, a stub or a total may give
    // an amount, at every reader, on both platforms.
    for (final device in devices) {
      for (final scale in _scales(device)) {
        testWidgets('${device.name} ${_pct(scale)}: figM, figL and figXL '
            'from 80 to 360 wide', (tester) async {
          applyDevice(tester, device, Reader(textScale: scale));
          await tester.runAsync(loadBrandFonts);
          const texts = [
            'USD 316.00',
            'USD 6,220.00',
            'USD 62,200.00',
            '-USD 25.00',
          ];
          const widths = [80.0, 140.0, 220.0, 360.0];
          late DjlType t;
          await tester.pumpWidget(
            themed(
              device,
              Builder(
                builder: (context) {
                  t = DjlType.of(context);
                  return const SizedBox();
                },
              ),
            ),
          );
          for (final style in [t.figM, t.figL, t.figXL]) {
            for (final width in widths) {
              await tester.pumpWidget(
                themed(
                  device,
                  Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: width,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final text in texts)
                            Amount(text, figure: style, key: ValueKey(text)),
                        ],
                      ),
                    ),
                  ),
                ),
              );
              for (final text in texts) {
                final amount = find.descendant(
                  of: find.byKey(ValueKey(text)),
                  matching: find.byType(RichText),
                );
                _expectWholeFigure(
                  tester,
                  amount,
                  text,
                  bounds: Rect.fromLTWH(0, 0, width, 1e6),
                  reason:
                      '${style.fontSize} at $width, ${_pct(scale)} on '
                      '${device.name}',
                );
              }
            }
          }
        });
      }
    }

    testWidgets('an amount that fits keeps its own size and layout', (
      tester,
    ) async {
      await tester.runAsync(loadBrandFonts);
      await tester.pumpWidget(
        themed(
          iPhone17Pro,
          const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 300, child: Amount('USD 486.00')),
          ),
        ),
      );
      final box = tester.renderObject<RenderFitAmount>(find.byType(FitAmount));
      expect(box.scale, 1);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byType(RichText),
      );
      expect(box.size, paragraph.size);
    });
  });
}
