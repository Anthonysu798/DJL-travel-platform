import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/finders.dart' show stampValue;
import '../support/fixtures.dart';

/// PM decision 13: "Quote expires" reads like a deadline, human date · HH:MM
/// with the offer's place ("(Toronto time)"), falling back to "(local
/// time)"; never an IANA id or "(UTC)".

void main() {
  group('zonedInstantTime', () {
    test('shows the wall time in the named place', () {
      expect(
        zonedInstantTime('2027-01-07T15:15:00Z', 'America/Toronto'),
        'Thu, Jan 7, 2027 · 10:15 (Toronto time)',
      );
      expect(
        zonedInstantTime('2027-02-05T21:00:00.000Z', 'America/Belize'),
        'Fri, Feb 5, 2027 · 15:00 (Belize time)',
      );
      expect(
        zonedInstantTime('2027-01-07T15:15:00Z', 'Asia/Tokyo'),
        'Fri, Jan 8, 2027 · 00:15 (Tokyo time)',
      );
    });

    test('follows the zone across a daylight-saving change', () {
      // Toronto springs forward at 02:00 EST on Sun, Mar 14, 2027.
      expect(
        zonedInstantTime('2027-03-14T06:59:00Z', 'America/Toronto'),
        'Sun, Mar 14, 2027 · 01:59 (Toronto time)',
      );
      expect(
        zonedInstantTime('2027-03-14T07:00:00Z', 'America/Toronto'),
        'Sun, Mar 14, 2027 · 03:00 (Toronto time)',
      );
      // And falls back at 02:00 EDT on Sun, Nov 7, 2027: 01:30 happens twice.
      expect(
        zonedInstantTime('2027-11-07T05:30:00Z', 'America/Toronto'),
        'Sun, Nov 7, 2027 · 01:30 (Toronto time)',
      );
      expect(
        zonedInstantTime('2027-11-07T06:30:00Z', 'America/Toronto'),
        'Sun, Nov 7, 2027 · 01:30 (Toronto time)',
      );
      // Belize keeps standard time all year.
      expect(
        zonedInstantTime('2027-07-01T21:00:00Z', 'America/Belize'),
        'Thu, Jul 1, 2027 · 15:00 (Belize time)',
      );
    });

    test('an Etc/ zone shows its own wall time as local time', () {
      // Etc/GMT+5 is UTC-05:00 (the sign is reversed).
      expect(
        zonedInstantTime('2027-01-07T15:15:00Z', 'Etc/GMT+5'),
        'Thu, Jan 7, 2027 · 10:15 (local time)',
      );
      expect(
        zonedInstantTime('2027-01-07T15:15:00Z', 'Etc/UTC'),
        'Thu, Jan 7, 2027 · 15:15 (local time)',
      );
    });

    test(
      'without a usable zone it falls back to the device, as local time',
      () {
        const at = '2027-01-07T15:15:00Z';
        for (final zone in [null, '', 'Mars/Olympus_Mons']) {
          expect(zonedInstantTime(at, zone), '${instantTime(at)} (local time)');
        }
      },
    );

    test('never shows UTC or an IANA id, and leaves text as sent', () {
      for (final zone in ['America/Toronto', 'Etc/UTC', null]) {
        final text = zonedInstantTime('2027-01-07T15:15:00Z', zone);
        expect(text, isNot(contains('UTC')));
        expect(text, isNot(contains('/')));
      }
      expect(zonedInstantTime('soon', 'America/Toronto'), 'soon');
    });
  });

  testWidgets('checkout words the quote expiry in the stay\'s place', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final session = await testSession(signedInAs: 'traveler_A');
    final offer = Offer.fromJson({
      ...hotelOffer.toJson(),
      'details': {...hotelOffer.details, 'timeZone': 'America/Belize'},
    });
    final checkout = FakeCheckoutRepository(
      onQuote: (_) async => const Quote(
        id: 'synthetic-quote',
        offerId: 'mock-hotel',
        currency: 'USD',
        totalMinor: 31600,
        expiresAt: '2027-01-07T15:15:00Z',
        terms: 'Synthetic refundable terms.',
      ),
    );
    await tester.pumpWidget(
      TestApp(
        services: testServices(session, checkout: checkout),
        home: CheckoutPage(
          session: session,
          repository: checkout,
          offer: offer,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      stampValue('Thu, Jan 7, 2027 · 09:15 (Belize time)'),
      findsOneWidget,
    );
  });

  testWidgets('a quote for an offer without a zone reads "(local time)"', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final session = await testSession(signedInAs: 'traveler_A');
    final checkout = FakeCheckoutRepository();
    await tester.pumpWidget(
      TestApp(
        services: testServices(session, checkout: checkout),
        home: CheckoutPage(
          session: session,
          repository: checkout,
          offer: hotelOffer,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      stampValue('${instantTime(hotelQuote.expiresAt)} (local time)'),
      findsOneWidget,
    );
  });

  testWidgets('a cancellation quote on a car receipt expires in Toronto time', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 4000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final session = await testSession(signedInAs: 'traveler_A');
    final trips = FakeTripsRepository(
      onGet: (_) async => carTrip(),
      onCancellationQuote: (id) async => CancellationQuote(
        id: 'synthetic-cancel-quote',
        tripId: id,
        feeMinor: 0,
        refundMinor: 13221,
        currency: 'USD',
        expiresAt: '2027-01-07T14:15:00Z',
        tier: 'free',
        deadlineAt: '2027-02-05T15:00:00.000Z',
        lateFeeMinor: 1500,
      ),
    );
    await tester.pumpWidget(
      TestApp(
        services: testServices(session, trips: trips),
        home: ReceiptPage(
          session: session,
          repository: trips,
          initial: carTrip(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review cancellation'));
    await tester.pumpAndSettle();
    expect(
      stampValue('Thu, Jan 7, 2027 · 09:15 (Toronto time)'),
      findsOneWidget,
    );
  });
}
