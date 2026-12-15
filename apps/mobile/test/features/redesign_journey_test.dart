// The booking journey through the redesigned screens, one kind at a time
// (P7 cross-flow review): search, results, a filter re-search, the kind's
// detail with its price stub, price details, checkout, the receipt, Back to
// the detail and then to the results with the filter kept, My Trips, and
// cancelling with its refund where the trip allows it. The real repositories
// run against the synthetic API of support/booking_journey.dart, extended
// here with the hotel's cancellation.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_details.dart';
import 'package:djl_travel/features/flights/presentation/pages/fare_details_page.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/booking_journey.dart';
import '../support/drivers/hotel_search_driver.dart';
import '../support/drivers/sign_in_driver.dart';
import '../support/fake_transport.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

void _tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 2400);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The synthetic API, extended so every kind can be cancelled: a search
/// sent with refundable=true ("Refundable only", "Free cancellation only")
/// answers a copy of the offer that can be cancelled, so the re-search keeps
/// it listed, and the hotel and flight trips gain the cancellation quote and
/// cancel routes the car already has.
FakeTransport _backend() {
  final backend = syntheticBackend();
  Map<String, dynamic> page(Offer offer, Uri uri) => {
    'items': [
      if (uri.queryParameters['refundable'] == 'true')
        _cancellable(offer).toJson()
      else
        offer.toJson(),
    ],
    'nextCursor': null,
  };
  backend
    ..on('GET', '/v1/hotels', (request) => page(hotelOffer, request.uri))
    ..on('GET', '/v1/flights', (request) => page(flightOffer, request.uri))
    ..on('GET', '/v1/cars', (request) => page(carOffer, request.uri));
  for (final offer in [hotelOffer, flightOffer]) {
    final id = 'trip-${offer.id}';
    Map<String, dynamic>? cancelled;
    backend
      // The booked trip until it is cancelled.
      ..on(
        'GET',
        '/v1/trips/$id',
        (_) => cancelled ?? _booked(_cancellable(offer)),
      )
      ..on(
        'POST',
        '/v1/trips/$id/cancellation-quote',
        (_) => CancellationQuote(
          id: 'cancel-quote-${offer.id}',
          tripId: id,
          feeMinor: 0,
          refundMinor: offer.totalMinor,
          currency: offer.currency,
          // The journey opens at 09:00 local time, not 09:00 UTC.
          expiresAt: DateTime(2027, 1, 7, 9, 5).toUtc().toIso8601String(),
          tier: 'free',
          deadlineAt: '2027-02-05T15:00:00.000Z',
        ).toJson(),
      )
      ..on('POST', '/v1/trips/$id/cancel', (_) {
        final booked = _booked(_cancellable(offer));
        return cancelled = {
          ...booked,
          'status': 'cancelled',
          'refundedMinor': offer.totalMinor,
          'version': 2,
          'details': {
            ...booked['details'] as Map<String, dynamic>,
            'refundStatus': 'settled',
          },
        };
      });
  }
  return backend;
}

/// [offer] as a refundable search answers it: it can be cancelled.
Offer _cancellable(Offer offer) => Offer.fromJson({
  ...offer.toJson(),
  'refundable': true,
  'capabilities': {...offer.capabilities, 'cancel'}.toList(),
});

Map<String, dynamic> _booked(Offer offer) => {
  'id': 'trip-${offer.id}',
  'kind': offer.kind,
  'title': offer.title,
  'status': offer.kind == 'flight' ? 'ticketed' : 'confirmed',
  'supplierStatus': 'accepted',
  'paymentStatus': 'captured',
  'riskStatus': 'allow',
  'currency': offer.currency,
  'totalMinor': offer.totalMinor,
  'refundedMinor': 0,
  'version': 1,
  'terms': offer.terms,
  'details': {...offer.details, 'capabilities': offer.capabilities},
};

Future<FakeTransport> _signedIn(WidgetTester tester) async {
  _tall(tester);
  final backend = _backend();
  await launchJourneyApp(tester, backend: backend);
  await tester.tap(tab('Profile'));
  await tester.pumpAndSettle();
  await openSignIn(tester);
  await _tap(tester, find.text('Sign in as Traveler A'));
  await tester.tap(tab('Home'));
  await tester.pumpAndSettle();
  return backend;
}

/// "Refundable only" (or the car's "Free cancellation only") searches again
/// with refundable=true and keeps [title] listed.
Future<void> _filterResearch(
  WidgetTester tester,
  FakeTransport backend, {
  required String chipLabel,
  required String path,
  required String title,
}) async {
  final before = backend.requests.where((r) => r.uri.path == path).length;
  await _tap(tester, chip(chipLabel));
  final sent = backend.requests.where((r) => r.uri.path == path).toList();
  expect(sent.length, before + 1);
  expect(sent.last.uri.queryParameters['refundable'], 'true');
  expect(tester.widget<FilterChip>(chip(chipLabel)).selected, isTrue);
  expect(resultCard(title), findsOneWidget);
}

/// The kind's redesigned detail is on top, with its stub; tapping the stub's
/// facts opens "Price details", which shows [total] and closes again.
Future<void> _detailAndPriceDetails(
  WidgetTester tester,
  Offer offer, {
  required String landmark,
  required String total,
}) async {
  expect(find.text(landmark), findsOneWidget);
  final details = find.byType(OfferDetails);
  expect(ModalRoute.of(tester.element(details))!.settings.name, '/offer');
  expect(tester.widget<OfferDetails>(details).priceStub, isTrue);
  expect(priceStub(), findsOneWidget);
  final facts = find.descendant(of: priceStub(), matching: find.text(total));
  expect(facts, findsOneWidget);
  await _tap(tester, facts);
  final sheet = find.byType(PriceDetailsSheet);
  expect(sheet, findsOneWidget);
  expect(
    find.descendant(of: sheet, matching: find.text('Price details')),
    findsOneWidget,
  );
  expect(find.descendant(of: sheet, matching: find.text(total)), findsWidgets);
  await tester.tap(
    find.descendant(
      of: find.descendant(of: sheet, matching: priceStub()),
      matching: find.text(total),
    ),
  );
  await tester.pumpAndSettle();
  expect(sheet, findsNothing);
}

/// Pays in checkout and checks the receipt, then goes Back to the detail
/// (no checkout left under the receipt, PM decision 20) and Back again to
/// the results, with [chipLabel] still on.
Future<void> _payThenBackToResults(
  WidgetTester tester, {
  required String landmark,
  required String total,
  required String status,
  required String chipLabel,
  required String title,
  Future<void> Function()? fill,
}) async {
  await _tap(tester, find.text('Review final quote'));
  expect(find.text('Checkout'), findsOneWidget);
  await fill?.call();
  await _tap(tester, find.byKey(const ValueKey('checkout-consent')));
  await _tap(tester, find.text('Pay $total'));
  expect(find.text('Trip receipt'), findsOneWidget);
  expect(statusPill(status), findsOneWidget);

  await tester.pageBack();
  await tester.pumpAndSettle();
  expect(find.text(landmark), findsOneWidget);
  expect(priceStub(), findsOneWidget);
  expect(find.text('Checkout'), findsNothing);
  expect(find.textContaining('Pay USD'), findsNothing);

  await tester.pageBack();
  await tester.pumpAndSettle();
  expect(find.byType(OfferDetails), findsNothing);
  expect(resultCard(title), findsOneWidget);
  expect(tester.widget<FilterChip>(chip(chipLabel)).selected, isTrue);
}

/// Opens [title]'s receipt from My Trips.
Future<void> _openFromMyTrips(WidgetTester tester, String title) async {
  await tester.pageBack();
  await tester.pumpAndSettle();
  await tester.tap(tab('My Trips'));
  await tester.pumpAndSettle();
  expect(find.text(title), findsOneWidget);
  await _tap(tester, find.text(title));
  expect(find.text('Trip receipt'), findsOneWidget);
  expect(
    ModalRoute.of(tester.element(find.text('Trip receipt')))!.settings.name,
    ReceiptRoute.pathName,
  );
}

Future<void> _cancelWithRefund(WidgetTester tester) async {
  await _tap(tester, find.text('Review cancellation'));
  await _tap(tester, find.text('Confirm cancellation'));
  expect(statusPill('Refund settled'), findsOneWidget);
  await tester.ensureVisible(statusPill('Booking cancelled'));
  expect(statusPill('Booking cancelled'), findsOneWidget);
}

void main() {
  testWidgets('hotel: search, re-search, detail, price details, checkout, '
      'receipt, back to the results, My Trips, cancel and refund', (
    tester,
  ) async {
    final backend = await _signedIn(tester);
    await hotelSearch.enterDestination(tester, 'Belize');
    await _tap(tester, find.text('Search hotels'));
    expect(resultCard(hotelOffer.title), findsOneWidget);
    await _filterResearch(
      tester,
      backend,
      chipLabel: 'Refundable only',
      path: '/v1/hotels',
      title: hotelOffer.title,
    );
    await _tap(tester, resultCard(hotelOffer.title));
    await _detailAndPriceDetails(
      tester,
      hotelOffer,
      landmark: 'Hotel details',
      total: 'USD 316.00',
    );
    await _payThenBackToResults(
      tester,
      landmark: 'Hotel details',
      total: 'USD 316.00',
      status: 'Booking confirmed',
      chipLabel: 'Refundable only',
      title: hotelOffer.title,
    );
    await _openFromMyTrips(tester, hotelOffer.title);
    await _cancelWithRefund(tester);
  });

  testWidgets('flight: search, re-search, fare detail, price details, '
      'checkout, receipt, back to the results, My Trips, cancel and refund', (
    tester,
  ) async {
    final backend = await _signedIn(tester);
    await _tap(tester, vertical('Flights'));
    await _tap(tester, find.text('Search flights'));
    await _filterResearch(
      tester,
      backend,
      chipLabel: 'Refundable only',
      path: '/v1/flights',
      title: flightOffer.title,
    );
    await _tap(tester, resultCard(flightOffer.title));
    expect(find.byType(FareDetailsPage), findsOneWidget);
    await _detailAndPriceDetails(
      tester,
      flightOffer,
      landmark: 'Fare details',
      total: 'USD 445.00',
    );
    await _payThenBackToResults(
      tester,
      landmark: 'Fare details',
      total: 'USD 445.00',
      status: 'Ticket issued',
      chipLabel: 'Refundable only',
      title: flightOffer.title,
    );
    await _openFromMyTrips(tester, flightOffer.title);
    await _cancelWithRefund(tester);
  });

  testWidgets('car: search, re-search, vehicle detail, price details, '
      'checkout, receipt, back to the results, My Trips, cancel and refund', (
    tester,
  ) async {
    final backend = await _signedIn(tester);
    await tester.ensureVisible(vertical('Cars'));
    await _tap(tester, vertical('Cars'));
    await _tap(tester, find.text('Search cars'));
    await _filterResearch(
      tester,
      backend,
      chipLabel: 'Free cancellation only',
      path: '/v1/cars',
      title: carOffer.title,
    );
    await _tap(tester, resultCard(carOffer.title));
    expect(find.byType(CarOfferDetails), findsOneWidget);
    await _detailAndPriceDetails(
      tester,
      carOffer,
      landmark: 'Rental details',
      total: 'USD 132.21',
    );
    await _payThenBackToResults(
      tester,
      landmark: 'Rental details',
      total: 'USD 132.21',
      status: 'Booking confirmed',
      chipLabel: 'Free cancellation only',
      title: carOffer.title,
      fill: () async {
        final driver = field('Lead driver name');
        await tester.ensureVisible(driver);
        await tester.enterText(driver, 'Synthetic Driver');
        await tester.pumpAndSettle();
      },
    );
    await _openFromMyTrips(tester, carOffer.title);
    await _cancelWithRefund(tester);
  });
}
