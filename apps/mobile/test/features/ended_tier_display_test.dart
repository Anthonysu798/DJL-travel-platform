import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/cancellation.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/fixtures.dart';
import '../support/finders.dart' show keptText;

/// PM decisions 8 and 9 (mobile, Wave 2f).
///
/// 8: an ended tier counts as late for display. Once a free (or fee)
/// deadline has passed, on an open screen or because a status read before it
/// is rendered after it, the generic offer terms are hidden on details and
/// checkout, exactly as for tier late. Result cards say "Free cancellation
/// has ended" instead of falling back to the generic free promise. Without a
/// status the generic terms stay.
///
/// 9: the checkout summary follows the current quote, never the offer read
/// when the page opened.

const _deadline = '2027-02-05T15:00:00.000Z';
final _deadlineAt = DateTime.parse(_deadline);
final _tenBefore = _deadlineAt.subtract(const Duration(minutes: 10)).toLocal();
final _justAfter = _deadlineAt.add(const Duration(seconds: 1)).toLocal();
const _oneMs = Duration(milliseconds: 1);
const _tenMinutes = Duration(minutes: 10);

const _free = {
  'tier': 'free',
  'feeMinor': 0,
  'deadlineAt': _deadline,
  'lateFeeMinor': 1500,
};
const _late = {
  'tier': 'late',
  'feeMinor': 1500,
  'deadlineAt': '2027-02-06T15:00:00.000Z',
  'lateFeeMinor': 1500,
};
const _genericCarTerms =
    'Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs USD 15.00.';
const _freshHint = 'Get a fresh quote to see the current terms.';

Offer _car(Map<String, dynamic>? status) =>
    carOfferWith(details: {...carDetails(), 'cancellation': ?status});

Offer _hotel(Map<String, dynamic>? status) => Offer.fromJson({
  ...hotelOffer.toJson(),
  'details': {
    ...hotelOffer.details,
    'cancellationDeadline': '2027-02-05T09:00:00',
    'cancellationTimeZone': 'America/Belize',
    'cancellationDeadlineAt': _deadline,
    'cancellation': ?status,
  },
});

void _tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 5200);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _details(
  WidgetTester tester,
  Offer offer, {
  DateTime? now,
  DateTime Function()? clock,
}) async {
  _tall(tester);
  final base = testServices(await testSession(), today: now ?? _tenBefore);
  await tester.pumpWidget(
    TestApp(
      services: clock == null
          ? base
          : AppServices(
              session: base.session,
              hotels: base.hotels,
              flights: base.flights,
              cars: base.cars,
              checkout: base.checkout,
              trips: base.trips,
              account: base.account,
              clock: clock,
            ),
      home: OfferDetails(offer: offer),
    ),
  );
  await tester.pump();
}

void main() {
  group('hidesGenericTerms', () {
    final before = _deadlineAt.subtract(_oneMs);
    test('late and none hide the terms whatever the clock', () {
      expect(hidesGenericTerms(CancellationStatus.fromJson(_late)), isTrue);
      expect(hidesGenericTerms(const CancellationStatus(tier: 'none')), isTrue);
    });
    test('a free or fee tier hides them from its deadline exactly', () {
      final free = CancellationStatus.fromJson(_free);
      const fee = CancellationStatus(
        tier: 'fee',
        feeMinor: 2500,
        deadlineAt: _deadline,
      );
      for (final status in [free, fee]) {
        expect(hidesGenericTerms(status), isFalse, reason: 'no clock');
        expect(hidesGenericTerms(status, now: before), isFalse);
        expect(hidesGenericTerms(status, now: _deadlineAt), isTrue);
        expect(hidesGenericTerms(status, now: _justAfter), isTrue);
      }
    });
    test('without a status the generic terms stay', () {
      expect(hidesGenericTerms(null), isFalse);
      expect(hidesGenericTerms(null, now: _justAfter), isFalse);
    });
  });

  group('details left open across the free deadline', () {
    testWidgets('the generic terms go at the exact instant, not before', (
      tester,
    ) async {
      await _details(tester, _car(_free));
      expect(keptText(_genericCarTerms), findsOneWidget);
      await tester.pump(_tenMinutes - _oneMs);
      expect(
        keptText(_genericCarTerms),
        findsOneWidget,
        reason: 'one millisecond before the deadline the promise holds',
      );
      await tester.pump(_oneMs);
      expect(keptText(_genericCarTerms), findsNothing);
      expect(find.text(_freshHint), findsOneWidget);
    });

    testWidgets('a hotel fee tier ending hides its terms too', (tester) async {
      final offer = _hotel(const {
        'tier': 'fee',
        'feeMinor': 2500,
        'deadlineAt': _deadline,
      });
      await _details(tester, offer);
      expect(find.text(offer.terms), findsOneWidget);
      expect(
        keptText('USD 25.00 fee until Fri, Feb 5, 2027 · 09:00 (Belize time)'),
        findsOneWidget,
      );
      await tester.pump(_tenMinutes);
      expect(find.text(offer.terms), findsNothing);
      expect(
        keptText(
          'The cancellation deadline passed at Fri, Feb 5, 2027 · 09:00 (Belize time). $_freshHint',
        ),
        findsOneWidget,
      );
    });

    testWidgets('leaving the screen cancels the wait', (tester) async {
      await _details(tester, _car(_free));
      await tester.pump(_tenMinutes - _oneMs);
      await tester.pumpWidget(const SizedBox());
      // A timer still pending here would fail the test at teardown, and one
      // that fired would rebuild a disposed screen.
      await tester.pump(_tenMinutes);
      expect(find.text(_freshHint), findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('resumed after the deadline: the terms are gone at once', (
      tester,
    ) async {
      var now = _tenBefore;
      await _details(tester, _car(_free), clock: () => now);
      expect(keptText(_genericCarTerms), findsOneWidget);
      // The device sleeps: no timer runs while the wall clock moves on.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = _deadlineAt.add(const Duration(hours: 1)).toLocal();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(keptText(_genericCarTerms), findsNothing);
      expect(find.text(_freshHint), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('details opened after the deadline of a tier read earlier', () {
    testWidgets('the generic terms are hidden', (tester) async {
      await _details(tester, _car(_free), now: _justAfter);
      expect(keptText(_genericCarTerms), findsNothing);
      expect(find.textContaining('Free cancellation ended at'), findsWidgets);
    });

    testWidgets('without a status the generic terms stay, at any time', (
      tester,
    ) async {
      await _details(tester, _car(null), now: _justAfter);
      expect(keptText(_genericCarTerms), findsOneWidget);
      expect(find.textContaining('ended at'), findsNothing);
    });
  });

  group('car result card (decisions 8 and 19)', () {
    Future<void> card(WidgetTester tester, Offer offer, DateTime now) async {
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession(), today: now),
          home: Scaffold(
            body: CarResult(offer: offer, onTap: () {}),
          ),
        ),
      );
    }

    testWidgets('a free tier read before its deadline reads as ended after', (
      tester,
    ) async {
      await card(tester, _car(_free), _tenBefore);
      expect(find.text('Free cancellation'), findsOneWidget);
      // Exactly at the deadline it has ended (the boundary is inclusive).
      await card(tester, _car(_free), _deadlineAt.toLocal());
      expect(find.text('Free cancellation has ended.'), findsOneWidget);
      expect(find.textContaining('24 hours'), findsNothing);
      expect(find.textContaining('USD 15.00'), findsNothing);
      expect(find.textContaining('Fri, Feb 5'), findsNothing);
    });

    testWidgets('a fee tier read before its deadline reads "The cancellation '
        'deadline has passed." after, with no date or fee', (tester) async {
      const fee = {'tier': 'fee', 'feeMinor': 2500, 'deadlineAt': _deadline};
      final before = _deadlineAt.subtract(_oneMs).toLocal();
      await card(tester, _car(fee), before);
      expect(find.text('The cancellation deadline has passed.'), findsNothing);
      await card(tester, _car(fee), _deadlineAt.toLocal());
      expect(
        find.text('The cancellation deadline has passed.'),
        findsOneWidget,
      );
      expect(find.textContaining('Free cancellation'), findsNothing);
      expect(find.textContaining('USD 25.00'), findsNothing);
      expect(find.textContaining('Fri, Feb 5'), findsNothing);
    });

    testWidgets('a late tier past pick-up names no fee', (tester) async {
      await card(
        tester,
        _car(_late),
        DateTime.parse('2027-02-06T15:00:01Z').toLocal(),
      );
      expect(
        find.text('The cancellation deadline has passed.'),
        findsOneWidget,
      );
      expect(find.textContaining('USD 15.00'), findsNothing);
    });

    testWidgets('without a status the generic terms stay until the older '
        'cancellationDeadlineAt passes (decision 19)', (tester) async {
      final before = _deadlineAt.subtract(_oneMs).toLocal();
      await card(tester, _car(null), before);
      expect(
        find.text('Free cancellation until 24 hours before pick-up'),
        findsOneWidget,
      );
      await card(tester, _car(null), _justAfter);
      expect(find.text('Free cancellation has ended.'), findsOneWidget);
      expect(find.textContaining('24 hours'), findsNothing);
    });

    testWidgets('without a status or an older deadline the generic terms '
        'stay at any time', (tester) async {
      final undated = carOfferWith(
        details: {...carDetails()}
          ..remove('cancellationDeadlineAt')
          ..remove('cancellationDeadline'),
      );
      await card(tester, undated, _justAfter);
      expect(
        find.text('Free cancellation until 24 hours before pick-up'),
        findsOneWidget,
      );
    });
  });

  group('checkout summary follows the quote (decision 9)', () {
    const carQuoteLate = Quote(
      id: 'synthetic-car-quote-late',
      offerId: 'car-refundable',
      currency: 'USD',
      totalMinor: 13221,
      expiresAt: '2027-02-05T15:15:00.000Z',
      terms: _genericCarTerms,
    );

    Future<FakeCheckoutRepository> checkout(
      WidgetTester tester, {
      required Offer offer,
      Map<String, dynamic>? quoteStatus,
      DateTime? now,
    }) async {
      _tall(tester);
      final session = await testSession(signedInAs: 'traveler_A');
      final repository = FakeCheckoutRepository(
        onQuote: (_) async => carQuoteLate,
        cancellation: quoteStatus == null
            ? null
            : CancellationStatus.fromJson(quoteStatus),
      );
      await tester.pumpWidget(
        TestApp(
          services: testServices(
            session,
            today: now ?? _justAfter,
            checkout: repository,
          ),
          home: CheckoutPage(
            session: session,
            repository: repository,
            offer: offer,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return repository;
    }

    testWidgets('a late quote for an offer read as free shows the late tier', (
      tester,
    ) async {
      await checkout(tester, offer: _car(_free), quoteStatus: _late);
      expect(find.text('Pay USD 132.21'), findsOneWidget);
      expect(
        keptText(
          'USD 15.00 fee until pick-up at Sat, Feb 6, 2027 · 10:00 (Toronto time)',
        ),
        findsOneWidget,
      );
      expect(find.text('Free cancellation has ended.'), findsOneWidget);
      // No generic promise, no "Refundable" label, no stale ended sentence.
      expect(keptText(_genericCarTerms), findsNothing);
      expect(find.textContaining('Refundable'), findsNothing);
      expect(find.text(_freshHint), findsNothing);
      expect(find.textContaining('Free until'), findsNothing);
    });

    testWidgets('a quote without a tier shows its terms even when the offer '
        'was read as late', (tester) async {
      await checkout(tester, offer: _car(_late), now: _tenBefore);
      expect(keptText(_genericCarTerms), findsOneWidget);
      expect(find.textContaining('Free cancellation has ended'), findsNothing);
    });

    testWidgets('a free quote shows its dated tier and the terms', (
      tester,
    ) async {
      await checkout(
        tester,
        offer: _car(_late),
        quoteStatus: _free,
        now: _tenBefore,
      );
      expect(
        keptText('Free until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );
      expect(keptText(_genericCarTerms), findsOneWidget);
    });
  });
}
