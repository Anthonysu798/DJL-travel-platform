// The supplier rental search (RentalSearch), its dates sheet, and the
// reachable parts of RentalPage in a build without the provider sandbox:
// rates (read only), saved reservations, a reservation's detail, and the
// signed-out and session-change states.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/cars/presentation/pages/supplier_rentals.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import '../../support/icons.dart';

DateTime _plain(DateTime d) => DateTime(d.year, d.month, d.day);

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

const _rate = RentalRate(
  supplier: 'Synthetic rentals',
  vehicle: 'Compact hatchback',
  category: 'economy',
  transmission: 'automatic',
  seats: 5,
  currency: 'CAD',
  totalMinor: 18450,
  paymentType: 'postpaid',
  rateKey: 'synthetic-key',
);

RentalReservation _reservation({
  String id = 'rental-1',
  String status = 'confirmed',
  String vehicle = 'Midsize sedan',
  String pickup = '2027-03-10',
  String dropoff = '2027-03-11',
  String expiresAt = '2099-01-01T00:00:00Z',
  String? confirmation,
  String? driverName,
  String? confirmedAt,
}) => RentalReservation(
  id: id,
  status: status,
  vehicle: vehicle,
  supplier: 'Synthetic rentals',
  location: 'Calgary International Airport',
  pickupDate: pickup,
  dropoffDate: dropoff,
  age: 30,
  residence: 'CA',
  totalMinor: 24000,
  currency: 'CAD',
  terms: const ['Return with a full tank'],
  freeCancellation: true,
  expiresAt: expiresAt,
  confirmation: confirmation,
  driverName: driverName,
  confirmedAt: confirmedAt,
);

/// A calendar day of the open dates sheet.
Finder _day(DateTime date) {
  final spoken = spokenDay(date);
  return find.byWidgetPredicate((widget) {
    if (widget is! Semantics || widget.properties.button != true) return false;
    final label = widget.properties.label ?? '';
    return label == spoken || label.startsWith('$spoken,');
  }, description: 'calendar day $spoken');
}

/// Drawn text, read with the non-breaking spaces that keep units whole.
Finder _shown(String text) => find.byWidgetPredicate(
  (w) =>
      w is RichText && w.text.toPlainText().replaceAll('\u00A0', ' ') == text,
  description: 'text "$text"',
);

/// The driver-age stepper's round button with [icon].
Finder _step(TravelIconData icon) => find
    .ancestor(
      of: find.descendant(
        of: find.byType(DjlStepper),
        matching: findTravelIcon(icon),
      ),
      matching: find.byType(GestureDetector),
    )
    .first;

void main() {
  late FakeTransport transport;
  late TravelerSession session;

  Future<void> pumpSearch(
    WidgetTester tester, {
    bool compact = false,
    ({String code, DateTime start, DateTime end})? plan,
    String? signedInAs = 'traveler_K3J9QX',
    Size size = const Size(420, 1400),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    transport = FakeTransport();
    session = await testSession(transport: transport, signedInAs: signedInAs);
    final search = RentalSearch(plan: plan);
    await tester.pumpWidget(
      TestApp(
        services: testServices(session),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: compact ? HomeSearchTheme(child: search) : search,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    RentalRates? rates,
    RentalReservation? initial,
    String? signedInAs = 'traveler_K3J9QX',
    Object? Function()? rentals,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    transport = FakeTransport();
    session = await testSession(transport: transport, signedInAs: signedInAs);
    if (rentals != null) transport.on('GET', '/v1/rentals', (_) => rentals());
    final services = testServices(session);
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: RentalPage(services: services, rates: rates, initial: initial),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('RentalSearch ticket', () {
    testWidgets('starts at Calgary for a 30-year-old Canadian resident, '
        'and the plan fills the place and days', (tester) async {
      final start = _plain(DateTime.now().add(const Duration(days: 40)));
      final end = start.add(const Duration(days: 3));
      await pumpSearch(tester, plan: (code: 'YVR', start: start, end: end));
      expect(find.text('Rent a car'), findsWidgets);
      expect(find.text('YVR'), findsOneWidget);
      expect(find.text('Vancouver International Airport'), findsOneWidget);
      expect(find.text('3 days'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      expect(find.text('Canada'), findsOneWidget);
      expect(
        find.text(
          'Test inventory only. Reserve eligible cars and pay at the counter.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the place, the age and the residence each open a sheet and '
        'change the ticket', (tester) async {
      await pumpSearch(tester);
      expect(find.text('YYC'), findsOneWidget);

      await tester.tap(find.text('Calgary International Airport'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Toronto Pearson Airport').last);
      await tester.pumpAndSettle();
      expect(find.text('YYZ'), findsOneWidget);

      await tester.tap(find.text('Driver age'));
      await tester.pumpAndSettle();
      await tester.tap(_step(TravelIcons.plus));
      await tester.pump();
      await tester.tap(_step(TravelIcons.plus));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('32'), findsOneWidget);

      await tester.tap(find.text('Residence'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('United Kingdom').last);
      await tester.pumpAndSettle();
      expect(find.text('GB'), findsOneWidget);
      expect(find.text('United Kingdom'), findsOneWidget);
    });

    testWidgets('the dates sheet: pick-up, then return, then Done', (
      tester,
    ) async {
      final start = _plain(DateTime.now().add(const Duration(days: 40)));
      await pumpSearch(
        tester,
        plan: (
          code: 'YYC',
          start: start,
          end: start.add(const Duration(days: 2)),
        ),
      );
      await tester.tap(find.text('Pick-up').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('2 days'), findsWidgets);

      // The sheet opens setting the return: an earlier day restarts the
      // pick-up and asks for the return again.
      final earlier = start.subtract(const Duration(days: 1));
      await tester.ensureVisible(_day(earlier));
      await tester.tap(_day(earlier));
      await tester.pumpAndSettle();
      expect(
        find.text('Pick-up ${shortDay(earlier)} · choose the return day'),
        findsOneWidget,
      );
      final done = find.widgetWithText(FilledButton, 'Done');
      expect(tester.widget<FilledButton>(done).onPressed, isNull);

      final back = earlier.add(const Duration(days: 1));
      await tester.ensureVisible(_day(back));
      await tester.tap(_day(back));
      await tester.pumpAndSettle();
      expect(find.text('Done · 1 day'), findsOneWidget);

      // With both days set, the next tap starts a new pick-up and drops a
      // return that is no longer after it.
      final later = earlier.add(const Duration(days: 5));
      await tester.ensureVisible(_day(later));
      await tester.tap(_day(later));
      await tester.pumpAndSettle();
      expect(find.text('Done'), findsOneWidget);
      final last = later.add(const Duration(days: 4));
      await tester.ensureVisible(_day(last));
      await tester.tap(_day(last));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done · 4 days'));
      await tester.pumpAndSettle();
      expect(find.text('4 days'), findsOneWidget);
      expect(_shown(shortDay(later)), findsOneWidget);
    });

    testWidgets('Search car rates sends the ticket and opens the rates', (
      tester,
    ) async {
      final start = _plain(DateTime.now().add(const Duration(days: 40)));
      final end = start.add(const Duration(days: 2));
      await pumpSearch(tester, plan: (code: 'YYZ', start: start, end: end));
      final pending = Completer<Map<String, dynamic>>();
      transport.on('GET', '/v1/car-rates', (_) => pending.future);
      await tester.tap(find.text('Search car rates'));
      await tester.pump();
      expect(find.text('Searching…'), findsWidgets);

      expect(transport.requests.last.uri.queryParameters, {
        'pickup': 'YYZ',
        'pickupDate': _iso(start),
        'dropoffDate': _iso(end),
        'age': '30',
        'residence': 'CA',
      });
      pending.complete(
        const RentalRates(items: [_rate], testLocation: false).toJson(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Car rates'), findsOneWidget);
      expect(find.text('Compact hatchback'), findsOneWidget);
      expect(find.text('Comparison only'), findsOneWidget);
    });

    testWidgets('a failed search says so on the ticket and allows another', (
      tester,
    ) async {
      await pumpSearch(tester);
      transport.on('GET', '/v1/car-rates', (_) => throw StateError('down'));
      await tester.tap(find.text('Search car rates'));
      await tester.pumpAndSettle();
      expect(find.text(genericFailureMessage), findsOneWidget);
      expect(find.text('Search car rates'), findsOneWidget);
    });

    testWidgets('a new plan replaces the place and days and clears the '
        'error', (tester) async {
      final start = _plain(DateTime.now().add(const Duration(days: 40)));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 1400);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      transport = FakeTransport();
      session = await testSession(transport: transport);
      transport.on('GET', '/v1/car-rates', (_) => throw StateError('down'));
      final plan = ValueNotifier((
        code: 'YYC',
        start: start,
        end: start.add(const Duration(days: 1)),
      ));
      await tester.pumpWidget(
        TestApp(
          services: testServices(session),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ValueListenableBuilder(
                valueListenable: plan,
                builder: (_, value, _) => RentalSearch(plan: value),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search car rates'));
      await tester.pumpAndSettle();
      expect(find.text(genericFailureMessage), findsOneWidget);

      plan.value = (
        code: 'JFK',
        start: start,
        end: start.add(const Duration(days: 6)),
      );
      await tester.pumpAndSettle();
      expect(find.text('JFK'), findsOneWidget);
      expect(find.text('6 days'), findsOneWidget);
      expect(find.text(genericFailureMessage), findsNothing);
    });

    testWidgets('at 200 percent text the days and the stub stack', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final start = _plain(DateTime.now().add(const Duration(days: 40)));
      await pumpSearch(
        tester,
        size: const Size(390, 2400),
        plan: (
          code: 'YYC',
          start: start,
          end: start.add(const Duration(days: 1)),
        ),
      );
      expect(find.text('1 day'), findsOneWidget);
      final pickUp = tester.getTopLeft(find.text('Pick-up').first);
      final back = tester.getTopLeft(find.text('Return').first);
      expect(back.dy, greaterThan(pickUp.dy));
      final age = tester.getTopLeft(find.text('Driver age'));
      final residence = tester.getTopLeft(find.text('Residence'));
      expect(residence.dy, greaterThan(age.dy));
      expect(tester.takeException(), isNull);
    });
  });

  group('RentalSearch on Home', () {
    testWidgets('the compact form shows the same choices and searches', (
      tester,
    ) async {
      await pumpSearch(tester, compact: true);
      expect(find.text('YYC · Calgary International Airport'), findsOneWidget);
      expect(find.text('Pick-up and return'), findsOneWidget);
      expect(find.text('Canada'), findsOneWidget);

      await tester.tap(find.text('Canada'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('France').last);
      await tester.pumpAndSettle();
      expect(find.text('France'), findsOneWidget);

      await tester.tap(find.text('YYC · Calgary International Airport'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New York JFK Airport').last);
      await tester.pumpAndSettle();
      expect(find.text('JFK · New York JFK Airport'), findsOneWidget);

      await tester.tap(find.text('30'));
      await tester.pumpAndSettle();
      await tester.tap(_step(TravelIcons.minus));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('29'), findsOneWidget);

      transport.on(
        'GET',
        '/v1/car-rates',
        (_) => const RentalRates(items: [], testLocation: true).toJson(),
      );
      await tester.tap(find.text('Search car rates'));
      await tester.pumpAndSettle();
      expect(transport.requests.last.uri.queryParameters['pickup'], 'JFK');
      expect(transport.requests.last.uri.queryParameters['age'], '29');
      expect(transport.requests.last.uri.queryParameters['residence'], 'FR');
      expect(find.text('No cars available'), findsOneWidget);
      expect(find.text('Try a different location or dates.'), findsOneWidget);
      expect(
        find.text('Duffel Test Drive · fictional location'),
        findsOneWidget,
      );

      await tester.tap(find.text('Change search'));
      await tester.pumpAndSettle();
      expect(find.text('Search car rates'), findsOneWidget);
    });

    testWidgets('the compact dates open the same sheet', (tester) async {
      final start = _plain(DateTime.now().add(const Duration(days: 40)));
      await pumpSearch(
        tester,
        compact: true,
        plan: (
          code: 'YYC',
          start: start,
          end: start.add(const Duration(days: 2)),
        ),
      );
      await tester.tap(_shown(shortDay(start)));
      await tester.pumpAndSettle();
      expect(find.text('Done · 2 days'), findsOneWidget);
      await tester.tap(find.text('Done · 2 days'));
      await tester.pumpAndSettle();
      expect(find.text('Done · 2 days'), findsNothing);
    });
  });

  group('RentalPage', () {
    testWidgets('rates without a signed-in traveler stay read only', (
      tester,
    ) async {
      await pumpPage(
        tester,
        signedInAs: null,
        rates: const RentalRates(items: [_rate], testLocation: false),
      );
      expect(find.text('Car rates'), findsOneWidget);
      expect(find.text('Synthetic rentals · economy'), findsOneWidget);
      expect(find.text('5 seats'), findsOneWidget);
      expect(find.text('automatic'), findsOneWidget);
      expect(find.text('Check final price'), findsNothing);
    });

    testWidgets('signed out with nothing to show points to sign-in', (
      tester,
    ) async {
      await pumpPage(tester, signedInAs: null);
      expect(find.text('Sign in to see your trips'), findsOneWidget);
    });

    testWidgets('My car reservations: empty, then refreshed with a row that '
        'opens the reservation', (tester) async {
      var rows = <RentalReservation>[];
      await pumpPage(tester, rentals: () => RentalList(items: rows).toJson());
      expect(find.text('My car reservations'), findsOneWidget);
      expect(find.text('No car reservations yet.'), findsOneWidget);

      rows = [
        _reservation(
          confirmation: 'SYN-4471',
          driverName: 'Synthetic Driver',
          confirmedAt: '2027-01-02T10:00:00Z',
        ),
      ];
      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();
      expect(find.text('Midsize sedan'), findsOneWidget);
      expect(find.text('2027-03-10 · confirmed'), findsOneWidget);

      await tester.tap(find.text('Midsize sedan'));
      await tester.pumpAndSettle();
      expect(find.text('Car reservation'), findsOneWidget);
      expect(find.text('Synthetic rentals · confirmed'), findsOneWidget);
      expect(find.text('Confirmation · SYN-4471'), findsOneWidget);
      expect(find.text('Driver · Synthetic Driver'), findsOneWidget);
      expect(find.text('Confirmed · 2027-01-02T10:00:00Z'), findsOneWidget);
      expect(find.text('2027-03-10 to 2027-03-11 · 10 am'), findsOneWidget);
      expect(find.text('1 day'), findsOneWidget);
      expect(
        find.text('Age at pick-up · 30  /  Residence · CA'),
        findsOneWidget,
      );
      expect(find.text('Return with a full tank'), findsOneWidget);
      expect(find.text('Pay at the counter'), findsOneWidget);
      // No sandbox: the reservation cannot be cancelled from here.
      expect(find.text('Cancel reservation'), findsNothing);

      // Back reloads the list.
      final before = transport.requests.length;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(transport.requests.length, greaterThan(before));
      expect(find.text('My car reservations'), findsOneWidget);
    });

    testWidgets('a list that does not load says so', (tester) async {
      await pumpPage(tester, rentals: () => throw StateError('down'));
      expect(find.text(genericFailureMessage), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('an expired quote says so and offers Change search', (
      tester,
    ) async {
      await pumpPage(
        tester,
        initial: _reservation(
          status: 'quoted',
          expiresAt: '2000-01-01T00:00:00Z',
          pickup: '2027-03-10',
          dropoff: '2027-03-14',
        ),
      );
      expect(find.text('4 days'), findsOneWidget);
      expect(
        find.text(TravelFailure.messageForCode('quote_expired')),
        findsOneWidget,
      );
      expect(find.text('Change search'), findsOneWidget);
      expect(find.text('Reserve car'), findsNothing);
    });

    testWidgets('a pending reservation waits for the supplier', (tester) async {
      await pumpPage(tester, initial: _reservation(status: 'pending'));
      expect(
        find.text('Waiting for Duffel. Check car reservations in My trips.'),
        findsOneWidget,
      );
    });

    testWidgets('another sign-in clears the page', (tester) async {
      await pumpPage(
        tester,
        rentals: () => RentalList(items: [_reservation()]).toJson(),
      );
      expect(find.text('Midsize sedan'), findsOneWidget);
      transport.on('DELETE', '/v1/session', (_) => <String, dynamic>{});
      await session.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Midsize sedan'), findsNothing);
      expect(find.text('Sign in to see your trips'), findsOneWidget);
    });
  });
}
