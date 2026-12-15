import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'drivers/hotel_search_driver.dart';
import 'drivers/sign_in_driver.dart';
import 'fake_transport.dart';
import 'finders.dart';
import 'fixtures.dart';

/// A synthetic API for end-to-end journeys: the real repositories, session
/// and transport wrapper run against in-memory routes, so the journey needs no
/// network and works the same in `flutter test` and on a device.
FakeTransport syntheticBackend() {
  final quotes = <String, Offer>{};
  final trips = <String, Trip>{};
  final offers = {
    hotelOffer.id: hotelOffer,
    flightOffer.id: flightOffer,
    carOffer.id: carOffer,
  };
  return FakeTransport()
    ..on(
      'POST',
      '/v1/session',
      (request) => sessionJson(request.body!['alias'] as String),
    )
    ..on('DELETE', '/v1/session', (_) => <String, dynamic>{})
    ..on(
      'GET',
      '/v1/hotels',
      (_) => {
        'items': [hotelOffer.toJson()],
        'nextCursor': null,
      },
    )
    ..on(
      'GET',
      '/v1/flights',
      (_) => {
        'items': [flightOffer.toJson()],
        'nextCursor': null,
      },
    )
    ..on(
      'GET',
      '/v1/cars',
      (_) => {
        'items': [carOffer.toJson()],
        'nextCursor': null,
      },
    )
    ..on('GET', '/v1/account', (_) => {'saved': false})
    ..on('POST', '/v1/quotes', (request) {
      final offer = offers[request.body!['offerId']]!;
      final id = 'quote-${offer.id}';
      quotes[id] = offer;
      return Quote(
        id: id,
        offerId: offer.id,
        currency: offer.currency,
        totalMinor: offer.totalMinor,
        expiresAt: '2027-01-07T10:00:00Z',
        terms: offer.terms,
      ).toJson();
    })
    ..on('POST', '/v1/bookings', (request) {
      final offer = quotes[request.body!['quoteId']]!;
      final booked = Trip(
        id: 'trip-${offer.id}',
        kind: offer.kind,
        title: offer.title,
        status: offer.kind == 'flight' ? 'ticketed' : 'confirmed',
        supplierStatus: 'accepted',
        paymentStatus: 'captured',
        riskStatus: 'allow',
        currency: offer.currency,
        totalMinor: request.body!['acceptedTotalMinor'] as int,
        refundedMinor: 0,
        version: 1,
        terms: offer.terms,
        details: {...offer.details, 'capabilities': offer.capabilities},
        supplierReferences: syntheticSupplierReferences(offer),
      );
      trips[booked.id] = booked;
      return booked.toJson();
    })
    ..on(
      'GET',
      '/v1/trips',
      (_) => {
        'items': [for (final trip in trips.values) trip.toJson()],
        'nextCursor': null,
      },
    )
    ..on(
      'GET',
      '/v1/trips/trip-mock-hotel',
      (_) => trips['trip-mock-hotel']!.toJson(),
    )
    ..on(
      'GET',
      '/v1/trips/trip-mock-flight',
      (_) => trips['trip-mock-flight']!.toJson(),
    )
    ..on('GET', '/v1/trips/trip-car-refundable', (_) {
      final booked = trips['trip-car-refundable']!;
      return {
        ...booked.toJson(),
        'details': {...booked.details, 'passengerName': 'Synthetic Driver'},
      };
    })
    ..on(
      'POST',
      '/v1/trips/trip-car-refundable/cancellation-quote',
      (_) => const CancellationQuote(
        id: 'cancel-quote-car',
        tripId: 'trip-car-refundable',
        feeMinor: 0,
        refundMinor: 13221,
        currency: 'USD',
        expiresAt: '2027-01-07T14:15:00Z',
        // 24 hours before pickup at 2027-02-06 10:00 America/Toronto (15:00Z).
        tier: 'free',
        deadlineAt: '2027-02-05T15:00:00.000Z',
        lateFeeMinor: 1500,
      ).toJson(),
    )
    ..on('POST', '/v1/trips/trip-car-refundable/cancel', (_) {
      final booked = trips['trip-car-refundable']!;
      final cancelled = Trip.fromJson({
        ...booked.toJson(),
        'status': 'cancelled',
        'version': booked.version + 1,
        'refundedMinor': booked.totalMinor,
        'details': {...booked.details, 'refundStatus': 'settled'},
      });
      trips[cancelled.id] = cancelled;
      return cancelled.toJson();
    });
}

/// Launches the app over [backend] (by default a fresh [syntheticBackend]).
Future<AppServices> launchJourneyApp(
  WidgetTester tester, {
  FakeTransport? backend,
}) async {
  FlutterSecureStorage.setMockInitialValues({});
  final session = TravelerSession(
    TravelApi(
      origin: Uri.parse('http://127.0.0.1:4300'),
      transport: (backend ?? syntheticBackend()).call,
    ),
  );
  await session.restore();
  final services = AppServices.live(
    session,
    clock: () => DateTime(2027, 1, 7, 9),
    showDemoProfiles: true,
  );
  await tester.pumpWidget(TravelApp(services: services));
  await tester.pumpAndSettle();
  return services;
}

/// Brings [finder] into the area a finger can reach, then taps it there.
Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await _scrollTo(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The vertical page scroll on top, not Explore's horizontal product chips.
Finder _pageScroll() => find
    .byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    )
    .hitTestable()
    .first;

/// Scrolls [finder] into the unobscured area of the screen (PM decision
/// 125 (10)): below the status bar, whose strip the iOS Scaffold takes for
/// its scroll-to-top tap, and above whatever floats over the bottom of the
/// page (the price stub, the tab bar). A target counts as reachable only
/// when a tap at its centre hit-tests to it, so a row left under the status
/// bar or under the stub is moved, never tapped through.
Future<void> _scrollTo(
  WidgetTester tester,
  Finder finder, {
  double delta = 200,
}) async {
  // A lazily built list creates a row only near its viewport: drag the page
  // until the target exists.
  for (var drags = 0; drags < 50 && finder.evaluate().isEmpty; drags++) {
    await tester.drag(_pageScroll(), Offset(0, -delta));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
  // Centre it in every scroll view around it: the middle of a page is clear
  // of the status bar above and of the floating stub below.
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  // Near the end of a list a row cannot reach the middle; try other heights
  // on screen until a tap at its centre reaches it.
  for (final share in const [0.4, 0.6, 0.3, 0.7, 0.2, 0.8]) {
    if (_reachable(tester, finder)) break;
    final position = Scrollable.maybeOf(
      tester.element(finder),
      axis: Axis.vertical,
    )?.position;
    if (position == null) break;
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final shift = tester.getCenter(finder).dy - screen.height * share;
    position.jumpTo(
      (position.pixels + shift).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
    await tester.pumpAndSettle();
  }
  expect(
    _reachable(tester, finder),
    isTrue,
    reason:
        '$finder stays under the status bar or a floating layer at '
        '${tester.getCenter(finder)}',
  );
}

/// Whether a tap at the centre of [finder] reaches it rather than something
/// drawn over it.
bool _reachable(WidgetTester tester, Finder finder) {
  final box = tester.renderObject<RenderBox>(finder);
  final result = tester.hitTestOnBinding(
    box.localToGlobal(box.size.center(Offset.zero)),
  );
  return result.path.any((entry) => entry.target == box);
}

/// The receipt removes every checkout beneath it (PM decision 20), so back
/// goes receipt -> details -> home.
Future<void> _backToHome(WidgetTester tester) async {
  while (backControl().evaluate().isNotEmpty) {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }
}

/// Signs in, books a hotel and a flight, and finds both in My Trips.
Future<void> runBookingJourney(WidgetTester tester) async {
  await launchJourneyApp(tester);

  // Sign in with a synthetic development profile.
  await tester.tap(find.text('Profile'));
  await tester.pumpAndSettle();
  await openSignIn(tester);
  await _tapVisible(tester, find.text('Sign in as Traveler A'));
  expect(find.text('Traveler A'), findsOneWidget);

  // Hotel: search, details, final quote, consent, pay, receipt.
  await tester.tap(tab('Home'));
  await tester.pumpAndSettle();
  await hotelSearch.enterDestination(tester, 'Belize');
  await _tapVisible(tester, find.text('Search hotels'));
  await _tapVisible(tester, find.text(hotelOffer.title));
  expect(find.text('Hotel details'), findsOneWidget);
  await _tapVisible(tester, find.text('Review final quote'));
  await _tapVisible(tester, find.byKey(const ValueKey('checkout-consent')));
  await _tapVisible(tester, find.text('Pay USD 316.00'));
  expect(find.text('Trip receipt'), findsOneWidget);
  expect(statusPill('Booking confirmed'), findsOneWidget);
  // Back from the receipt lands on the details: no checkout is left under
  // it that could pay a second time (PM decision 20).
  await tester.pageBack();
  await tester.pumpAndSettle();
  expect(find.text('Hotel details'), findsOneWidget);
  expect(find.text('Checkout'), findsNothing);
  expect(find.textContaining('Pay USD'), findsNothing);
  await _backToHome(tester);

  // Flight: same journey through the flight product.
  await _tapVisible(tester, vertical('Flights'));
  await _tapVisible(tester, find.text('Search flights'));
  // The fare card's carrier line keeps its words together (PM decision 93).
  await _tapVisible(tester, keptText(flightOffer.title));
  expect(find.text('Fare details'), findsOneWidget);
  await _tapVisible(tester, find.text('Review final quote'));
  await _tapVisible(tester, find.byKey(const ValueKey('checkout-consent')));
  await _tapVisible(tester, find.text('Pay USD 445.00'));
  expect(statusPill('Ticket issued'), findsOneWidget);
  await _backToHome(tester);

  // Both bookings are in My Trips.
  await tester.tap(find.text('My Trips'));
  await tester.pumpAndSettle();
  expect(find.text(hotelOffer.title), findsOneWidget);
  expect(find.text(flightOffer.title), findsOneWidget);
}

/// Signs in, searches cars, books one with a lead driver, then cancels it
/// after seeing the fee tier.
Future<void> runCarJourney(WidgetTester tester) async {
  await launchJourneyApp(tester);

  await tester.tap(find.text('Profile'));
  await tester.pumpAndSettle();
  await openSignIn(tester);
  await _tapVisible(tester, find.text('Sign in as Traveler A'));

  await tester.tap(tab('Home'));
  await tester.pumpAndSettle();
  // The switch scrolls sideways when its labels do not fit in thirds.
  await _tapVisible(tester, vertical('Cars'));
  expect(find.text('Search cars'), findsOneWidget);
  await _tapVisible(tester, find.text('Search cars'));
  await _tapVisible(tester, find.text(carOffer.title));
  expect(find.text('Rental details'), findsOneWidget);
  await _tapVisible(tester, find.text('Review final quote'));
  // The driver field can sit below the first screen of a lazily built list.
  final driver = field('Lead driver name');
  await _scrollTo(tester, driver);
  await tester.enterText(driver, 'Synthetic Driver');
  await _tapVisible(tester, find.byKey(const ValueKey('checkout-consent')));
  await _tapVisible(tester, find.text('Pay USD 132.21'));
  expect(find.text('Trip receipt'), findsOneWidget);
  expect(statusPill('Booking confirmed'), findsOneWidget);

  await _tapVisible(tester, find.text('Review cancellation'));
  expect(find.text('Fee tier'), findsOneWidget);
  await _tapVisible(tester, find.text('Confirm cancellation'));
  expect(statusPill('Refund settled'), findsOneWidget);
  await _scrollTo(tester, statusPill('Booking cancelled'), delta: -200);
  expect(statusPill('Booking cancelled'), findsOneWidget);
  await _backToHome(tester);

  await tester.tap(find.text('My Trips'));
  await tester.pumpAndSettle();
  expect(find.text(carOffer.title), findsOneWidget);
}

/// The supplier references the synthetic supplier returns for a confirmed
/// booking (contract v1.2.6), as the API's mock adapter shapes them: a
/// flight's 6-character airline booking reference and one 999 e-ticket per
/// passenger, a stay's H code and HV voucher, a rental's R code and RV
/// voucher. Synthetic values only.
SupplierReferences syntheticSupplierReferences(Offer offer) {
  switch (offer.kind) {
    case 'flight':
      final passengers = offer.details['passengers'];
      final count = passengers is int && passengers > 0 ? passengers : 1;
      return SupplierReferences(
        confirmationCode: 'SYN4QX',
        documents: [
          for (var i = 1; i <= count; i++)
            SupplierDocument(
              type: 'e_ticket',
              reference: '999${(1000000000 + i).toString().substring(0, 10)}',
            ),
        ],
      );
    case 'car':
      return const SupplierReferences(
        confirmationCode: 'R100200300',
        documents: [SupplierDocument(type: 'voucher', reference: 'RV10020030')],
      );
    default:
      return const SupplierReferences(
        confirmationCode: 'H100200300',
        documents: [SupplierDocument(type: 'voucher', reference: 'HV10020030')],
      );
  }
}
