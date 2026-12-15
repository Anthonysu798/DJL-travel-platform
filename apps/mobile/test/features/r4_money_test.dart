// Round R4, money and state (PM decisions 101, 103, 106 and 111, finish
// review F7, F9, F11 and F15, motion review MF3, MF4 and MF5):
//
// - checkout freezes in its purchase-complete state while the receipt route
//   covers it, on both platforms, with normal and reduced motion (both
//   reduced-motion sources, decision 104);
// - the receipt's status header keeps its height from pending to confirmed,
//   its pill never shows two labels at once, and "Refresh status" stays put;
// - the refund tracker's pill row keeps one height and its fill runs 240 ms
//   on the state curve only on a visible page;
// - the booking reference (the trip id) is shown whole in the code role up
//   to 1.5x, selectable, with Copy and "Copied";
// - the iOS toast and the Android snackbar set their words in Geist with no
//   debug underline;
// - Account's Traveler details row and the saved-details page read one
//   source, again on opening and on resume.
import 'dart:async';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/data/account_repository.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:djl_travel/features/account/presentation/pages/profile_style.dart';
import 'package:djl_travel/features/account/presentation/pages/saved_details_page.dart';
import 'package:djl_travel/features/account/presentation/view_models/saved_details_source.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/features/trips/presentation/widgets/receipt_parts.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import '../support/icons.dart';
import 'trips/trip_fixtures.dart';

/// How the reader has set motion: normal, or reduced through the ambient
/// MediaQuery, or reduced through the platform's accessibility features
/// (Android Remove animations, iOS Reduce Motion; PM decision 104).
enum _Motion { normal, mediaQuery, platform }

/// The app as these tests drive it: the production router and the app's own
/// theme with its page transitions. Unlike [TestApp] it leaves the
/// platform's reduced-motion setting alone, so [_Motion.platform] reaches
/// the screens.
class _App extends StatelessWidget {
  const _App({
    required this.services,
    required this.home,
    required this.platform,
    this.motion = _Motion.normal,
  });

  final AppServices services;
  final Widget home;
  final TargetPlatform platform;
  final _Motion motion;

  @override
  Widget build(BuildContext context) => AppScope(
    services: services,
    child: MaterialApp(
      theme: travelAppTheme(platform: platform),
      onGenerateRoute: AppRouter.onGenerateRoute,
      onUnknownRoute: AppRouter.onUnknownRoute,
      builder: (context, child) {
        final data = MediaQuery.of(context);
        return MediaQuery(
          data: data.copyWith(
            supportsAnnounce: true,
            disableAnimations: motion == _Motion.mediaQuery
                ? true
                : data.disableAnimations,
          ),
          child: child!,
        );
      },
      home: home,
    ),
  );
}

/// Sets [motion]'s platform side and the test view's size and text scale.
void _reader(
  WidgetTester tester, {
  _Motion motion = _Motion.normal,
  Size size = const Size(402, 874),
  double scale = 1,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  if (motion == _Motion.platform) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          disableAnimations: true,
          reduceMotion: true,
        );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
}

String _platformName(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? 'iOS' : 'Android';

const _platforms = [TargetPlatform.iOS, TargetPlatform.android];

// ---------------------------------------------------------------------------
// F9 and MF3: checkout frozen while the receipt covers it (decision 106).
// ---------------------------------------------------------------------------

const _pay = 'Pay USD 316.00';
const _name = 'Example Traveler';
const _email = 'traveler@example.com';

/// Everything a test needs from an open checkout.
class _Checkout {
  _Checkout(this.transport, this.session, this.bookings);

  final FakeTransport transport;
  final TravelerSession session;
  final List<Completer<Map<String, dynamic>>> bookings;
}

/// Home, then the offer details, then checkout, as in the app, with every
/// purchase held until the test answers it.
Future<_Checkout> _openCheckout(
  WidgetTester tester, {
  required TargetPlatform platform,
  _Motion motion = _Motion.normal,
}) async {
  _reader(tester, motion: motion);
  final transport = FakeTransport();
  final session = await testSession(
    transport: transport,
    signedInAs: 'traveler_A',
  );
  final bookings = <Completer<Map<String, dynamic>>>[];
  transport.on('POST', '/v1/bookings', (_) {
    final answer = Completer<Map<String, dynamic>>();
    bookings.add(answer);
    return answer.future;
  });
  transport.on('GET', '/v1/trips/synthetic-trip', (_) => trip().toJson());
  final services = testServices(session);
  await tester.pumpWidget(
    _App(
      services: services,
      platform: platform,
      motion: motion,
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
  await tester.tap(find.text('Review final quote'));
  await tester.pumpAndSettle();
  expect(find.byType(CheckoutPage), findsOneWidget);
  return _Checkout(transport, session, bookings);
}

Finder _checkout() => find.byType(CheckoutPage, skipOffstage: false);

Finder _inCheckout(Finder finder) =>
    find.descendant(of: _checkout(), matching: finder, skipOffstage: false);

/// Fills the form, accepts the total, scrolls the page down (a reset would
/// jump it back to the top) and pays. Returns the scroll offset.
Future<double> _fillAndPay(WidgetTester tester) async {
  await tester.enterText(field('Traveler name (optional)'), _name);
  await tester.enterText(field('Contact email (optional)'), _email);
  await tester.pump();
  final page = _inCheckout(find.byType(Scrollable)).first;
  await tester.drag(page, const Offset(0, -240));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('checkout-consent')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('checkout-consent')));
  await tester.pump();
  final offset = tester.state<ScrollableState>(page).position.pixels;
  expect(offset, greaterThan(0));
  await tester.tap(find.descendant(of: priceStub(), matching: find.text(_pay)));
  await tester.pump();
  return offset;
}

/// What the outgoing checkout shows while it is frozen.
void _expectFrozen(
  WidgetTester tester, {
  required double offset,
  required String action,
}) {
  expect(_inCheckout(find.text('Request fresh quote')), findsNothing);
  final stub = tester.widget<PriceStub>(
    _inCheckout(find.byType(PriceStub)).first,
  );
  expect(stub.action, action);
  expect(stub.busy, isTrue);
  expect(
    tester
        .state<ScrollableState>(_inCheckout(find.byType(Scrollable)).first)
        .position
        .pixels,
    offset,
  );
}

/// The form as the traveler left it: name, email, payment and consent.
void _expectFormKept(WidgetTester tester) {
  final fields = _inCheckout(find.byType(TextField));
  expect(tester.widget<TextField>(fields.at(0)).controller!.text, _name);
  expect(tester.widget<TextField>(fields.at(1)).controller!.text, _email);
  expect(
    tester
        .widget<ChoiceGroup<TestPayment>>(
          _inCheckout(find.byType(ChoiceGroup<TestPayment>)),
        )
        .value,
    TestPayment.approved,
  );
  expect(
    tester.widget<ConsentRow>(_inCheckout(find.byType(ConsentRow))).value,
    isTrue,
  );
}

/// Pumps frame by frame (16 ms) until the checkout is gone, checking every
/// frame with [check]. Returns how many frames showed the checkout and the
/// receipt together.
Future<int> _framesUntilGone(WidgetTester tester, void Function() check) async {
  var together = 0;
  for (var frame = 0; frame < 240; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
    if (_checkout().evaluate().isEmpty) return together;
    check();
    if (find.byType(ReceiptPage, skipOffstage: false).evaluate().isNotEmpty) {
      together++;
    }
  }
  fail('the checkout was never removed');
}

void _checkoutFreezeTests() {
  group('F9 and MF3: checkout freezes until the receipt has covered it', () {
    for (final platform in _platforms) {
      for (final motion in _Motion.values) {
        testWidgets('${_platformName(platform)}, ${motion.name} motion: '
            'every frame of the purchase-to-receipt transition shows the '
            'form, the scroll and "Checking payment" as they were', (
          tester,
        ) async {
          final open = await _openCheckout(
            tester,
            platform: platform,
            motion: motion,
          );
          final offset = await _fillAndPay(tester);
          _expectFrozen(tester, offset: offset, action: 'Checking payment');
          _expectFormKept(tester);

          open.bookings.single.complete(trip().toJson());
          final together = await _framesUntilGone(tester, () {
            _expectFrozen(tester, offset: offset, action: 'Checking payment');
            _expectFormKept(tester);
          });
          // The receipt came in over the frozen page, which then left.
          expect(together, greaterThan(0));
          await tester.pumpAndSettle();
          expect(find.text('Trip receipt'), findsOneWidget);
          expect(_checkout(), findsNothing);
          expect(open.session.pendingPurchase, isNull);
        });
      }

      testWidgets('${_platformName(platform)}: a same-key retry that books '
          'stays on "Checking purchase" and the pending document until the '
          'receipt covers it', (tester) async {
        final open = await _openCheckout(tester, platform: platform);
        await tester.ensureVisible(
          find.byKey(const ValueKey('checkout-consent')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('checkout-consent')));
        await tester.pump();
        await tester.tap(
          find.descendant(of: priceStub(), matching: find.text(_pay)),
        );
        await tester.pump();
        open.bookings.single.completeError(
          const TravelFailure('offline', uncertain: true),
        );
        await tester.pumpAndSettle();
        final retry = find.text('Retry same purchase');
        expect(retry, findsOneWidget);
        await tester.tap(retry);
        await tester.pump();
        final offset = tester
            .state<ScrollableState>(_inCheckout(find.byType(Scrollable)).first)
            .position
            .pixels;
        _expectFrozen(tester, offset: offset, action: 'Checking purchase');

        open.bookings.last.complete(trip().toJson());
        final together = await _framesUntilGone(tester, () {
          _expectFrozen(tester, offset: offset, action: 'Checking purchase');
          expect(
            _inCheckout(
              find.text(
                'Payment confirmation is pending. Retry to check the same '
                'purchase.',
              ),
            ),
            findsOneWidget,
          );
          expect(
            _inCheckout(find.text('Accepted online total')),
            findsOneWidget,
          );
        });
        expect(together, greaterThan(0));
        await tester.pumpAndSettle();
        expect(find.text('Trip receipt'), findsOneWidget);
      });

      testWidgets('${_platformName(platform)}: a declined payment is not '
          'frozen: it still clears the payment choice, name and email (PM '
          'decision 61 item 9)', (tester) async {
        final open = await _openCheckout(tester, platform: platform);
        await _fillAndPay(tester);
        open.bookings.single.completeError(
          TravelFailure.fromResponse(402, {
            'error': {'code': 'PAYMENT_DECLINED', 'message': 'x'},
          }),
        );
        await tester.pumpAndSettle();
        expect(find.byType(CheckoutPage), findsOneWidget);
        expect(find.byType(ReceiptPage), findsNothing);
        final fields = find.descendant(
          of: find.byType(CheckoutPage),
          matching: find.byType(TextField),
        );
        expect(tester.widget<TextField>(fields.at(0)).controller!.text, '');
        expect(tester.widget<TextField>(fields.at(1)).controller!.text, '');
        expect(
          tester
              .widget<ChoiceGroup<TestPayment>>(
                find.byType(ChoiceGroup<TestPayment>),
              )
              .value,
          isNull,
        );
        expect(
          tester.widget<PriceStub>(priceStub().first).action,
          isNot('Checking payment'),
        );
      });
    }
  });
}

// ---------------------------------------------------------------------------
// MF4: the receipt's status header (decision 106).
// ---------------------------------------------------------------------------

/// Opens the receipt for [initial] over a plain screen; the trip reads
/// through [onGet].
Future<void> _openReceipt(
  WidgetTester tester,
  Trip initial, {
  required TargetPlatform platform,
  required Future<Trip> Function(String id) onGet,
  _Motion motion = _Motion.normal,
  double scale = 1,
  Size size = const Size(402, 2200),
}) async {
  // Measured with Geist itself: where the status row stacks depends on it.
  await tester.runAsync(loadBrandFonts);
  _reader(tester, motion: motion, size: size, scale: scale);
  final session = await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    _App(
      services: testServices(session, trips: FakeTripsRepository(onGet: onGet)),
      platform: platform,
      motion: motion,
      home: const Scaffold(body: Center(child: Text('Under the receipt'))),
    ),
  );
  AppNavigator.push(
    tester.element(find.text('Under the receipt')),
    ReceiptRoute(initial),
  );
  await tester.pumpAndSettle();
}

/// A pending stay whose next read (the 4-second refresh) is [next].
Future<Trip> Function(String) _thenRead(Trip first, Trip next) {
  var reads = 0;
  return (_) async => ++reads == 1 ? first : next;
}

/// The opacities of the labels the status pill shows this frame.
List<double> _pillOpacities(WidgetTester tester) => [
  for (final fade in tester.widgetList<FadeTransition>(
    find.descendant(
      of: find.byKey(receiptStatusKey),
      matching: find.byType(FadeTransition),
    ),
  ))
    fade.opacity.value,
];

void _statusHeaderTests() {
  group('MF4: the receipt status header keeps its height', () {
    final pending = stayTrip(status: 'pending', paymentStatus: 'authorized');
    final confirmed = stayTrip();
    for (final platform in _platforms) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('${_platformName(platform)} at ${(scale * 100).round()}%: '
            'from pending to confirmed the title, the next section and '
            '"Refresh status" do not move', (tester) async {
          await _openReceipt(
            tester,
            pending,
            platform: platform,
            scale: scale,
            onGet: _thenRead(pending, confirmed),
          );
          expect(keptText('Payment · Authorized'), findsOneWidget);
          final title = tester.getTopLeft(find.text('The Harbourfront'));
          final next = tester.getTopLeft(find.text('Booking reference'));
          final details = tester.getTopLeft(find.text('Booking details'));
          final refresh = tester.getTopLeft(find.text('Refresh status'));
          final row = tester.renderObject<RenderFitRow>(
            find.byKey(const ValueKey('receipt-status-row')),
          );
          final stacked = row.isStacked;
          // From 130% text "Refresh status" sits under the pill.
          expect(stacked, scale >= 1.3);

          await tester.pump(const Duration(seconds: 4));
          await tester.pumpAndSettle();
          expect(
            tester.widget<StatusPill>(
              find.widgetWithText(StatusPill, 'Booking confirmed'),
            ),
            isNotNull,
          );
          expect(tester.getTopLeft(find.text('The Harbourfront')), title);
          expect(tester.getTopLeft(find.text('Booking reference')), next);
          expect(tester.getTopLeft(find.text('Booking details')), details);
          expect(tester.getTopLeft(find.text('Refresh status')), refresh);
          expect(row.isStacked, stacked);
          // The progress rows resolved in their slot: the payment as the
          // server reports it now, the booking with a check.
          expect(keptText('Payment · Paid'), findsOneWidget);
          final progress = find.byType(PendingProgress);
          expect(
            find.descendant(
              of: progress,
              matching: findTravelIcon(TravelIcons.included),
            ),
            findsNWidgets(2),
          );
          expect(
            find.descendant(
              of: progress,
              matching: findTravelIcon(TravelIcons.time),
            ),
            findsNothing,
          );
          // The live region says the new status, once.
          expect(statusPill('Booking confirmed'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }

      for (final motion in _Motion.values) {
        testWidgets('${_platformName(platform)}, ${motion.name} motion: the '
            'pill swaps its words without both labels showing at once', (
          tester,
        ) async {
          await _openReceipt(
            tester,
            pending,
            platform: platform,
            motion: motion,
            onGet: _thenRead(pending, confirmed),
          );
          final semantics = tester.ensureSemantics();
          await tester.pump(const Duration(seconds: 4));
          var swapped = false;
          for (var frame = 0; frame < 20; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
            final opacities = _pillOpacities(tester);
            if (opacities.length < 2) continue;
            swapped = true;
            // Never both on screen: one of the two is fully out.
            expect(
              opacities.where((opacity) => opacity > 0),
              hasLength(lessThanOrEqualTo(1)),
              reason: 'frame $frame: $opacities',
            );
          }
          // From the platform's setting Flutter runs every animation at 5%
          // of its length, so the swap may finish inside one frame; with
          // the MediaQuery setting and normal motion it is seen.
          if (motion != _Motion.platform) expect(swapped, isTrue);
          await tester.pumpAndSettle();
          expect(_pillOpacities(tester), [1]);
          // One polite live region with the status now.
          expect(
            tester.getSemantics(find.byKey(receiptStatusKey)),
            containsSemantics(label: 'Booking confirmed', isLiveRegion: true),
          );
          semantics.dispose();
        });
      }
    }

    testWidgets('a receipt opened confirmed shows its progress rows (PM '
        'decision 125), and "Refresh status" sits at the row\'s end beside '
        'the pill', (tester) async {
      await _openReceipt(
        tester,
        confirmed,
        platform: TargetPlatform.iOS,
        onGet: (_) async => confirmed,
      );
      expect(find.byType(PendingProgress), findsOneWidget);
      final row = find.byKey(const ValueKey('receipt-status-row'));
      expect(tester.renderObject<RenderFitRow>(row).isStacked, isFalse);
      final action = find.ancestor(
        of: find.text('Refresh status'),
        matching: find.byType(TextButton),
      );
      expect(
        tester.getTopRight(action).dx,
        moreOrLessEquals(tester.getTopRight(row).dx, epsilon: .5),
      );
    });

    testWidgets('a narrow row puts "Refresh status" under the pill at 100%', (
      tester,
    ) async {
      await _openReceipt(
        tester,
        pending,
        platform: TargetPlatform.android,
        size: const Size(320, 2000),
        onGet: (_) async => pending,
      );
      final row = find.byKey(const ValueKey('receipt-status-row'));
      expect(tester.renderObject<RenderFitRow>(row).isStacked, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pending to declined: the rows resolve with the refusal glyph '
        'and the header keeps its height', (tester) async {
      final declined = stayTrip(status: 'declined', paymentStatus: 'declined');
      await _openReceipt(
        tester,
        pending,
        platform: TargetPlatform.android,
        onGet: _thenRead(pending, declined),
      );
      final title = tester.getTopLeft(find.text('The Harbourfront')).dy;
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(statusPill('Booking declined'), findsOneWidget);
      expect(keptText('Payment · Declined'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(PendingProgress),
          matching: findTravelIcon(TravelIcons.excluded),
        ),
        findsNWidgets(2),
      );
      expect(tester.getTopLeft(find.text('The Harbourfront')).dy, title);
    });
  });

  testWidgets('pending to cancelled with the authorization released: both '
      'rows resolve with the quiet info glyph in Secondary', (tester) async {
    final pending = stayTrip(status: 'pending', paymentStatus: 'authorized');
    final released = stayTrip(status: 'cancelled', paymentStatus: 'voided');
    await _openReceipt(
      tester,
      pending,
      platform: TargetPlatform.iOS,
      onGet: _thenRead(pending, released),
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(keptText('Payment · Authorization released'), findsOneWidget);
    final glyphs = tester.widgetList<TravelIcon>(
      find.descendant(
        of: find.byType(PendingProgress),
        matching: findTravelIcon(TravelIcons.info),
      ),
    );
    expect(glyphs, hasLength(2));
    for (final glyph in glyphs) {
      expect(glyph.color, DjlColor.secondary);
    }
  });

  group('the progress step of each server state', () {
    test('payment', () {
      ProgressStep payment(String status, [String booking = 'pending']) =>
          ProgressStep.ofPayment(
            stayTrip(status: booking, paymentStatus: status),
          );
      expect(payment('captured'), ProgressStep.done);
      expect(payment('authorized'), ProgressStep.done);
      expect(payment('declined'), ProgressStep.refused);
      expect(payment('not_started'), ProgressStep.waiting);
      expect(payment('something_new'), ProgressStep.waiting);
      expect(payment('refunded'), ProgressStep.noted);
      expect(payment('voided'), ProgressStep.noted);
      expect(payment('not_started', 'declined'), ProgressStep.noted);
    });

    test('booking', () {
      ProgressStep booking(String status) =>
          ProgressStep.ofBooking(stayTrip(status: status));
      expect(booking('confirmed'), ProgressStep.done);
      expect(booking('ticketed'), ProgressStep.done);
      expect(booking('declined'), ProgressStep.refused);
      expect(booking('recovery_required'), ProgressStep.refused);
      expect(booking('cancellation_pending'), ProgressStep.waiting);
      expect(booking('cancelled'), ProgressStep.noted);
      expect(booking('something_new'), ProgressStep.noted);
    });
  });
}

// ---------------------------------------------------------------------------
// MF5 and decision 103: the refund tracker.
// ---------------------------------------------------------------------------

List<double> _fills(WidgetTester tester) => [
  for (final paint in tester.widgetList<CustomPaint>(
    find.descendant(
      of: find.byType(RefundTracker),
      matching: find.byType(CustomPaint),
    ),
  ))
    if (paint.painter.runtimeType.toString() == '_RailPainter')
      (paint.painter! as dynamic).fill as double,
];

Widget _tracker(
  RefundStage stage, {
  bool reduce = false,
  bool visible = true,
  double scale = 1,
}) => MaterialApp(
  theme: travelAppTheme(platform: TargetPlatform.iOS),
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reduce,
        textScaler: TextScaler.linear(scale),
      ),
      child: TickerMode(
        enabled: visible,
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                RefundTracker(
                  stage: stage,
                  refundedMinor: 46100,
                  refunded: 'USD 461.00',
                ),
                const Text('After the tracker'),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
);

void _refundTrackerTests() {
  group('MF5: the refund tracker keeps its pill row and fills on a visible '
      'page', () {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('at ${(scale * 100).round()}%: pending and settled keep one '
          'pill row height and nothing under it moves', (tester) async {
        _reader(tester, size: const Size(402, 1400));
        await tester.pumpWidget(_tracker(RefundStage.pending, scale: scale));
        final row = tester.getSize(find.byKey(RefundTracker.pillRowKey));
        final steps = tester.getTopLeft(find.text('Booking cancelled'));
        final after = tester.getTopLeft(find.text('After the tracker'));
        final height = tester.getSize(find.byType(RefundTracker)).height;
        expect(row.height, greaterThan(28));
        expect(find.byType(StatusPill), findsNothing);
        await tester.pumpWidget(_tracker(RefundStage.settled, scale: scale));
        await tester.pumpAndSettle();
        expect(find.byType(StatusPill), findsOneWidget);
        expect(tester.getSize(find.byKey(RefundTracker.pillRowKey)), row);
        expect(tester.getTopLeft(find.text('Booking cancelled')), steps);
        expect(tester.getTopLeft(find.text('After the tracker')), after);
        expect(tester.getSize(find.byType(RefundTracker)).height, height);
      });
    }

    testWidgets('a change on a visible page fills in 240 ms on the state '
        'curve', (tester) async {
      await tester.pumpWidget(_tracker(RefundStage.pending));
      expect(_fills(tester), [1, 0]);
      await tester.pumpWidget(_tracker(RefundStage.settled));
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        _fills(tester)[1],
        moreOrLessEquals(DjlMotion.ease.transform(.25), epsilon: .01),
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        _fills(tester)[1],
        moreOrLessEquals(DjlMotion.ease.transform(.5), epsilon: .01),
      );
      expect(find.byType(StatusPill), findsNothing);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();
      expect(_fills(tester), [1, 1]);
      expect(find.byType(StatusPill), findsOneWidget);
    });

    testWidgets('on a page out of sight (another route over it) the change '
        'lands at once', (tester) async {
      await tester.pumpWidget(_tracker(RefundStage.pending, visible: false));
      await tester.pumpWidget(_tracker(RefundStage.settled, visible: false));
      expect(_fills(tester), [1, 1]);
    });

    testWidgets('reduced motion (MediaQuery): the change lands at once', (
      tester,
    ) async {
      await tester.pumpWidget(_tracker(RefundStage.pending, reduce: true));
      await tester.pumpWidget(_tracker(RefundStage.settled, reduce: true));
      expect(_fills(tester), [1, 1]);
      await tester.pump();
      expect(find.byType(StatusPill), findsOneWidget);
    });

    for (final platform in _platforms) {
      testWidgets('${_platformName(platform)}, reduced motion from the '
          'platform: a receipt whose refund settles fills at once and keeps '
          'its height', (tester) async {
        final pendingRefund = stayTrip(
          status: 'cancelled',
          refundStatus: 'pending',
          refundedMinor: 46100,
          cancellation: null,
        );
        final settled = stayTrip(
          status: 'cancelled',
          refundStatus: 'settled',
          refundedMinor: 46100,
          cancellation: null,
          version: 2,
        );
        await _openReceipt(
          tester,
          pendingRefund,
          platform: platform,
          motion: _Motion.platform,
          onGet: _thenRead(pendingRefund, settled),
        );
        final cancellation = tester.getTopLeft(find.text('Cancellation'));
        await tester.pump(const Duration(seconds: 4));
        await tester.pump();
        await tester.pump();
        expect(_fills(tester), [1, 1]);
        await tester.pumpAndSettle();
        expect(
          tester.widget<RefundTracker>(find.byType(RefundTracker)).stage,
          RefundStage.settled,
        );
        expect(tester.getTopLeft(find.text('Cancellation')), cancellation);
      });
    }

    for (final platform in _platforms) {
      testWidgets('${_platformName(platform)}: the Payment row keeps the '
          'server\'s label and the refund has its own Refunded row (PM '
          'decision 103)', (tester) async {
        final settled = stayTrip(
          status: 'cancelled',
          refundStatus: 'settled',
          refundedMinor: 46100,
          cancellation: null,
        );
        await _openReceipt(
          tester,
          settled,
          platform: platform,
          onGet: (_) async => settled,
        );
        // Captured reads "Paid": no refund payment status is invented.
        final payment = find.ancestor(
          of: find.text('Payment'),
          matching: find.byType(ToneValueRow),
        );
        expect(
          find.descendant(of: payment, matching: find.text('Paid')),
          findsOneWidget,
        );
        expect(find.text('Refund pending'), findsOneWidget);
        expect(find.text('Refunded'), findsOneWidget);
        expect(find.text('USD 461.00'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(RefundTracker),
            matching: find.text('Refunded'),
          ),
          findsOneWidget,
        );
      });
    }
  });
}

// ---------------------------------------------------------------------------
// F15 and decision 101: the booking reference.

/// The code role's 21 pt through the compact scale.
final _codeSize = DjlType.compactSize(21);
// ---------------------------------------------------------------------------

const _uuid = 'b96891c3-0e2a-4f7d-9c1b-5a6d7e8f9012';

/// The reference's paragraphs, in order.
List<RenderParagraph> _referenceParagraphs(WidgetTester tester) => [
  for (final element
      in find
          .descendant(
            of: find.byKey(ReferenceBlock.textKey),
            matching: find.byType(RichText),
          )
          .evaluate())
    element.renderObject! as RenderParagraph,
];

/// The platform's clipboard writes.
List<String> _clipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}

void _referenceTests() {
  group('F15: the booking reference is the trip id, whole and selectable', () {
    for (final platform in _platforms) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('${_platformName(platform)} at ${(scale * 100).round()}%: '
            'a 36-character id wraps between its groups, in the code role '
            'at the reader\'s size up to 1.5x', (tester) async {
          await tester.runAsync(loadBrandFonts);
          final uuid = stayTrip(id: _uuid);
          await _openReceipt(
            tester,
            uuid,
            platform: platform,
            scale: scale,
            onGet: (_) async => uuid,
          );
          expect(tester.takeException(), isNull);
          final paragraphs = _referenceParagraphs(tester);
          // Every character, in order, in its hyphen-ended groups.
          expect(paragraphs.map((p) => p.text.toPlainText()).join(), _uuid);
          expect(paragraphs.map((p) => p.text.toPlainText()).toList(), [
            'b96891c3-',
            '0e2a-',
            '4f7d-',
            '9c1b-',
            '5a6d7e8f9012',
          ]);
          final size = _codeSize * (scale > 1.5 ? 1.5 : scale);
          final lines = <double>{};
          for (final paragraph in paragraphs) {
            // Each group on one line, never broken, at the code size.
            expect(paragraph.didExceedMaxLines, isFalse);
            expect(
              paragraph.textScaler.scale(_codeSize),
              moreOrLessEquals(size),
            );
            final style = paragraph.text.style!;
            expect(style.fontSize, _codeSize);
            expect(style.letterSpacing, moreOrLessEquals(_codeSize * .02));
            expect(
              style.fontFeatures,
              contains(const FontFeature.tabularFigures()),
            );
            lines.add(paragraph.localToGlobal(Offset.zero).dy.roundToDouble());
          }
          // Wrapped onto more than one line, never set below the body size.
          expect(lines.length, greaterThan(1));
          final drawn = tester.getSize(
            find
                .descendant(
                  of: find.byKey(ReferenceBlock.textKey),
                  matching: find.byType(RichText),
                )
                .first,
          );
          expect(drawn.height, greaterThanOrEqualTo(size * 1.15 - .5));
          // Read as the whole reference.
          final semantics = tester.ensureSemantics();
          expect(find.bySemanticsLabel(RegExp(_uuid)), findsWidgets);
          semantics.dispose();
        });
      }
    }

    testWidgets('selecting the reference copies it exactly, and Copy still '
        'copies it and says "Copied"', (tester) async {
      await tester.runAsync(loadBrandFonts);
      final copied = _clipboard(tester);
      final uuid = stayTrip(id: _uuid);
      await _openReceipt(
        tester,
        uuid,
        platform: TargetPlatform.android,
        onGet: (_) async => uuid,
      );
      final region = find.ancestor(
        of: find.byKey(ReferenceBlock.textKey),
        matching: find.byType(SelectableRegion),
      );
      expect(region, findsOneWidget);
      final state = tester.state<SelectableRegionState>(region);
      state.selectAll(SelectionChangedCause.keyboard);
      await tester.pump();
      Actions.invoke(
        tester.element(find.byKey(ReferenceBlock.textKey)),
        CopySelectionTextIntent.copy,
      );
      await tester.pump();
      expect(copied, [_uuid]);
      state.hideToolbar();
      await tester.pump();

      final semantics = tester.ensureSemantics();
      tester.takeAnnouncements();
      expect(find.bySemanticsLabel('Copy booking reference'), findsOneWidget);
      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(copied, [_uuid, _uuid]);
      expect(
        tester.takeAnnouncements().map((a) => a.message),
        contains('Copied'),
      );
      expect(find.text('Copied'), findsOneWidget);
      await tester.pump(ReferenceBlock.copiedFor);
      semantics.dispose();
    });

    for (final scale in const [1.0, 2.0]) {
      testWidgets('a short reference at ${(scale * 100).round()}% stays one '
          'selectable line at the reader\'s size up to 1.5x', (tester) async {
        await tester.runAsync(loadBrandFonts);
        final short = stayTrip();
        await _openReceipt(
          tester,
          short,
          platform: TargetPlatform.iOS,
          scale: scale,
          onGet: (_) async => short,
        );
        final paragraphs = _referenceParagraphs(tester);
        expect(paragraphs, hasLength(1));
        expect(paragraphs.single.text.toPlainText(), 'SYN-7Q4K-28MX');
        expect(
          paragraphs.single.textScaler.scale(_codeSize),
          moreOrLessEquals(_codeSize * (scale > 1.5 ? 1.5 : scale)),
        );
        expect(
          tester.getSize(find.byKey(ReferenceBlock.textKey)).height,
          moreOrLessEquals(
            _codeSize * (scale > 1.5 ? 1.5 : scale) * 1.15,
            epsilon: .5,
          ),
        );
        expect(
          find.ancestor(
            of: find.byKey(ReferenceBlock.textKey),
            matching: find.byType(SelectionArea),
          ),
          findsOneWidget,
        );
      });
    }

    test('groups keep their hyphens', () {
      expect(ReferenceBlock.groups('SYN-7Q4K-28MX'), ['SYN-', '7Q4K-', '28MX']);
      expect(ReferenceBlock.groups('plain'), ['plain']);
      expect(ReferenceBlock.groups('ends-'), ['ends-']);
    });
  });
}

// ---------------------------------------------------------------------------
// F7 and decision 111: overlay text in Geist.
// ---------------------------------------------------------------------------

TextStyle _drawnStyle(WidgetTester tester, Finder scope, String text) => tester
    .widget<RichText>(
      find.descendant(
        of: find.descendant(of: scope, matching: find.text(text)),
        matching: find.byType(RichText),
      ),
    )
    .text
    .style!;

void _toastTests() {
  group('F7: toasts set their words in Geist with no debug underline', () {
    Future<void> show(WidgetTester tester, TargetPlatform platform) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: travelAppTheme(platform: platform),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () =>
                      showDjlToast(context, 'Traveler details saved.'),
                  child: const Text('Save'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('iOS: the overlay toast inherits the Geist theme style', (
      tester,
    ) async {
      await show(tester, TargetPlatform.iOS);
      final style = _drawnStyle(
        tester,
        find.byType(DjlToast),
        'Traveler details saved.',
      );
      expect(style.decoration ?? TextDecoration.none, TextDecoration.none);
      expect(style.fontFamily, DjlType.family);
      expect(style.debugLabel ?? '', isNot(contains('fallback style')));
      await tester.pump(DjlToast.duration + DjlMotion.exit);
      await tester.pump();
      expect(find.byType(DjlToast), findsNothing);
    });

    testWidgets('a text in the root overlay without the toast\'s Material '
        'would carry the debug underline (what F7 saw)', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: travelAppTheme(platform: TargetPlatform.iOS),
          home: const Scaffold(body: SizedBox()),
        ),
      );
      final overlay = tester.state<OverlayState>(find.byType(Overlay).first);
      final entry = OverlayEntry(
        builder: (_) =>
            const Positioned(left: 0, top: 0, child: Text('Bare overlay text')),
      );
      overlay.insert(entry);
      await tester.pump();
      final style = tester
          .widget<RichText>(
            find.descendant(
              of: find.text('Bare overlay text'),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style!;
      expect(style.decoration, TextDecoration.underline);
      entry.remove();
      entry.dispose();
    });

    testWidgets('Android: the snackbar sets its words in Geist', (
      tester,
    ) async {
      await show(tester, TargetPlatform.android);
      final style = _drawnStyle(
        tester,
        find.byType(SnackBar),
        'Traveler details saved.',
      );
      expect(style.decoration ?? TextDecoration.none, TextDecoration.none);
      expect(style.fontFamily, DjlType.family);
      expect(find.byType(DjlToast), findsNothing);
    });
  });
}

// ---------------------------------------------------------------------------
// F11 and decision 111: one saved-details source.
// ---------------------------------------------------------------------------

const _savedAccount = Account(
  saved: true,
  name: 'Example Traveler',
  email: 'traveler@example.com',
);

/// Account on its own, as the shell shows it, over [repository].
Future<TravelerSession> _account(
  WidgetTester tester,
  AccountRepository repository, {
  TargetPlatform platform = TargetPlatform.android,
  bool displayed = true,
}) async {
  _reader(tester, size: const Size(402, 1200));
  final session = await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    _App(
      services: testServices(session, account: repository),
      platform: platform,
      home: Scaffold(
        body: AccountPage(
          session: session,
          repository: repository,
          displayed: displayed,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return session;
}

Future<void> _resume(WidgetTester tester) async {
  final binding = tester.binding;
  binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

/// The Traveler details row's value, wherever the row is (also under the
/// details page).
Finder _rowValue(String value) => find.descendant(
  of: find.ancestor(
    of: find.text('Traveler details', skipOffstage: false),
    matching: find.byType(ProfileRow, skipOffstage: false),
  ),
  matching: find.text(value, skipOffstage: false),
  skipOffstage: false,
);

void _savedDetailsTests() {
  group('F11: Account and the saved-details page read one source', () {
    for (final platform in _platforms) {
      testWidgets('${_platformName(platform)}: saved on open, cleared '
          'elsewhere, then the app resumes: both read "Not saved"', (
        tester,
      ) async {
        var stored = _savedAccount;
        var loads = 0;
        final repository = FakeAccountRepository(
          onLoad: () async {
            loads++;
            return stored;
          },
        );
        await _account(tester, repository, platform: platform);
        expect(_rowValue('Saved'), findsOneWidget);

        // Another client clears the shared traveler's details.
        stored = const Account(saved: false);
        await _resume(tester);
        expect(_rowValue('Not saved'), findsOneWidget);
        expect(_rowValue('Saved'), findsNothing);

        await tester.tap(find.text('Traveler details'));
        await tester.pumpAndSettle();
        expect(find.byType(SavedDetailsPage), findsOneWidget);
        expect(find.text('Add traveler details'), findsOneWidget);
        expect(_rowValue('Not saved'), findsOneWidget);

        // Saved again elsewhere: a resume reads it for both screens, with
        // one read.
        stored = _savedAccount;
        final before = loads;
        await _resume(tester);
        expect(loads, before + 1);
        expect(find.text('Remove saved details'), findsOneWidget);
        expect(_rowValue('Saved'), findsOneWidget);
      });
    }

    testWidgets('opening the details page reads again, behind its skeleton; '
        'the Account row under it follows the answer', (tester) async {
      var stored = _savedAccount;
      final answers = <Completer<Account>>[];
      final repository = FakeAccountRepository(
        onLoad: () async {
          if (answers.isEmpty) {
            answers.add(Completer()..complete(stored));
            return stored;
          }
          final answer = Completer<Account>();
          answers.add(answer);
          return answer.future;
        },
      );
      await _account(tester, repository);
      expect(_rowValue('Saved'), findsOneWidget);
      stored = const Account(saved: false);
      await tester.tap(find.text('Traveler details'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // The cached answer is not shown as current: the skeleton waits.
      expect(find.bySemanticsLabel('Loading account'), findsOneWidget);
      expect(find.text('Remove saved details'), findsNothing);
      answers.last.complete(stored);
      await tester.pumpAndSettle();
      expect(find.text('Add traveler details'), findsOneWidget);
      expect(_rowValue('Not saved'), findsOneWidget);
    });

    for (final (name, answer) in [
      ('a 404', null),
      ('an empty answer', const Account(saved: true, name: ' ', email: '')),
    ]) {
      testWidgets('$name reads "Not saved" on both screens', (tester) async {
        final repository = FakeAccountRepository(
          onLoad: () async {
            if (answer == null) {
              throw TravelFailure.fromResponse(404, {
                'error': {'code': 'NOT_FOUND', 'message': 'x'},
              });
            }
            return answer;
          },
        );
        await _account(tester, repository);
        expect(_rowValue('Not saved'), findsOneWidget);
        await tester.tap(find.text('Traveler details'));
        await tester.pumpAndSettle();
        expect(find.text('Add traveler details'), findsOneWidget);
        expect(find.text('Retry loading details'), findsNothing);
        expect(_rowValue('Not saved'), findsOneWidget);
      });
    }

    testWidgets('the Account tab reads again when it comes on screen', (
      tester,
    ) async {
      var loads = 0;
      final repository = FakeAccountRepository(
        onLoad: () async {
          loads++;
          return const Account(saved: false);
        },
      );
      final session = await _account(tester, repository, displayed: false);
      expect(loads, 1);
      Future<void> show(bool displayed) async {
        await tester.pumpWidget(
          _App(
            services: testServices(session, account: repository),
            platform: TargetPlatform.android,
            home: Scaffold(
              body: AccountPage(
                session: session,
                repository: repository,
                displayed: displayed,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(false);
      expect(loads, 1);
      await show(true);
      expect(loads, 2);
      // Staying on screen reads nothing more.
      await show(true);
      expect(loads, 2);
    });

    testWidgets('a save on the details page updates the Account row at once', (
      tester,
    ) async {
      final repository = FakeAccountRepository(
        onLoad: () async => const Account(saved: false),
      );
      await _account(tester, repository);
      await tester.tap(find.text('Traveler details'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add traveler details'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Traveler name'), 'Example Traveler');
      await tester.enterText(field('Contact email'), 'traveler@example.com');
      await tester.tap(find.text('Save these details for future checkouts'));
      await tester.pump();
      await tester.tap(find.text('Save traveler details'));
      await tester.pumpAndSettle();
      expect(_rowValue('Saved'), findsOneWidget);
      await tester.pump(DjlToast.duration);
      await tester.pumpAndSettle();
    });
  });

  group('the saved-details source', () {
    late FakeTransport transport;

    Future<TravelerSession> signIn(String alias) async {
      transport = FakeTransport();
      return testSession(transport: transport, signedInAs: alias);
    }

    test('one source per repository; signed out it reads nothing', () async {
      final repository = FakeAccountRepository();
      expect(
        SavedDetailsSource.of(repository),
        same(SavedDetailsSource.of(repository)),
      );
      final session = await testSession();
      final source = SavedDetailsSource.of(repository);
      expect(await source.load(session), isNull);
      expect(source.accountFor(session), isNull);
      expect(source.answers, 0);
      source.stored(session, _savedAccount);
      expect(source.answers, 0);
    });

    test('reads are single flight per traveler', () async {
      final answer = Completer<Account>();
      var loads = 0;
      final repository = FakeAccountRepository(
        onLoad: () {
          loads++;
          return answer.future;
        },
      );
      final session = await signIn('traveler_A');
      final source = SavedDetailsSource.of(repository);
      final first = source.load(session);
      final second = source.load(session);
      expect(identical(first, second), isTrue);
      expect(source.readingFor(session), isTrue);
      answer.complete(_savedAccount);
      expect(await first, isNull);
      expect(loads, 1);
      expect(source.readingFor(session), isFalse);
      expect(source.accountFor(session), _savedAccount);
    });

    test('an answer for a traveler asked about before is dropped', () async {
      final answers = <Completer<Account>>[];
      final repository = FakeAccountRepository(
        onLoad: () {
          final answer = Completer<Account>();
          answers.add(answer);
          return answer.future;
        },
      );
      final source = SavedDetailsSource.of(repository);
      final a = await signIn('traveler_A');
      final readA = source.load(a);
      final b = await signIn('traveler_B');
      final readB = source.load(b);
      answers[1].complete(const Account(saved: false));
      await readB;
      answers[0].complete(_savedAccount);
      await readA;
      expect(source.accountFor(b), SavedDetailsSource.notSaved);
      // Traveler A's late answer never shows as anyone's.
      expect(source.accountFor(a), isNull);
    });

    test('a failed read reports the failure and no answer, until a read '
        'succeeds again', () async {
      var fail = false;
      final repository = FakeAccountRepository(
        onLoad: () async {
          if (fail) throw const TravelFailure('offline');
          return _savedAccount;
        },
      );
      final session = await signIn('traveler_A');
      final source = SavedDetailsSource.of(repository);
      expect(await source.load(session), isNull);
      expect(source.accountFor(session), same(_savedAccount));
      fail = true;
      final problem = await source.load(session);
      expect(problem, isA<TravelFailure>());
      // Nothing it could not confirm is claimed.
      expect(source.accountFor(session), isNull);
      expect(source.problemFor(session), same(problem));
      fail = false;
      await source.load(session);
      expect(source.problemFor(session), isNull);
      expect(source.accountFor(session), same(_savedAccount));
    });

    test(
      'another session of the same traveler starts without an answer',
      () async {
        final repository = FakeAccountRepository(
          onLoad: () async => _savedAccount,
        );
        final source = SavedDetailsSource.of(repository);
        final first = await signIn('traveler_A');
        await source.load(first);
        final second = await signIn('traveler_A');
        expect(second.generation, first.generation);
        expect(source.accountFor(second), isNull);
        expect(source.accountFor(first), same(_savedAccount));
      },
    );

    test('a failure other than a 404 is not read as "Not saved"', () async {
      final repository = FakeAccountRepository(
        onLoad: () async => throw StateError('broken'),
      );
      final session = await signIn('traveler_A');
      final source = SavedDetailsSource.of(repository);
      expect(await source.load(session), isA<StateError>());
      expect(source.accountFor(session), isNull);
      expect(source.answers, 1);
    });

    test('normalize: saved needs a name or an email', () {
      expect(
        SavedDetailsSource.normalize(const Account(saved: true, name: 'A')),
        const Account(saved: true, name: 'A'),
      );
      expect(
        SavedDetailsSource.normalize(
          const Account(saved: true, email: 'a@b.co'),
        ),
        const Account(saved: true, email: 'a@b.co'),
      );
      expect(
        SavedDetailsSource.normalize(const Account(saved: true)),
        SavedDetailsSource.notSaved,
      );
      expect(
        SavedDetailsSource.normalize(
          const Account(saved: false, name: 'A', email: 'a@b.co'),
        ),
        SavedDetailsSource.notSaved,
      );
    });
  });
}

void main() {
  _checkoutFreezeTests();
  _statusHeaderTests();
  _refundTrackerTests();
  _referenceTests();
  _toastTests();
  _savedDetailsTests();
}
