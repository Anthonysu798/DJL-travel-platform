import 'dart:async';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_config.dart' show providerSandbox;
import 'package:djl_travel/features/cars/presentation/pages/supplier_rentals.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/fakes.dart';
import '../../support/fake_transport.dart';
import '../../support/fixtures.dart' show sessionJson;

RentalRate rate(String paymentType, String? key, {int total = 10134}) =>
    RentalRate(
      supplier: 'Synthetic rentals',
      vehicle: 'Compact',
      category: 'economy',
      transmission: 'automatic',
      seats: 5,
      currency: 'GBP',
      totalMinor: total,
      paymentType: paymentType,
      rateKey: key,
    );
const reserved = RentalReservation(
  id: 'fixture',
  status: 'confirmed',
  vehicle: 'Previous driver car',
  supplier: 'Example counter',
  location: 'Test terminal',
  pickupDate: '2027-02-06',
  dropoffDate: '2027-02-08',
  age: 30,
  residence: 'GB',
  totalMinor: 10134,
  currency: 'GBP',
  terms: ['Return · Test terminal'],
  freeCancellation: true,
  expiresAt: '2027-01-09T12:00:00Z',
);

void main() {
  for (final signed in [true, false]) {
    testWidgets(
      'the supplier UI keeps prepaid and guarantee rates read only signed=$signed',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(320, 3200);
        addTearDown(t.view.reset);
        final session = await testSession(
          signedInAs: signed ? 'traveler_A' : null,
        );
        final services = testServices(session);
        await t.pumpWidget(
          TestApp(
            services: services,
            home: RentalPage(
              services: services,
              rates: RentalRates(
                items: [
                  rate('prepaid', 'wrong'),
                  rate('guarantee', 'wrong'),
                  rate('postpaid', ' '),
                  rate('postpaid', 'zero', total: 0),
                  rate('postpaid', null),
                  rate('postpaid', 'test-handle'),
                ],
                testLocation: true,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.text('Check final price'),
          signed && providerSandbox ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Comparison only'),
          findsNWidgets(providerSandbox ? 5 : 6),
        );
        expect(find.text('Reserve car'), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets('a counter quote withdraws the reserve form at the deadline', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 740);
    addTearDown(t.view.reset);
    final session = await testSession(signedInAs: 'traveler_A');
    final now = DateTime.utc(2027, 1, 7, 11);
    final services = testServices(session, today: now);
    final quote = RentalReservation.fromJson({
      ...reserved.toJson(),
      'status': 'quoted',
      'expiresAt': now.add(const Duration(seconds: 12)).toIso8601String(),
    });
    await t.pumpWidget(
      TestApp(
        services: services,
        home: RentalPage(services: services, initial: quote),
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.text('Reserve car'),
      providerSandbox ? findsOneWidget : findsNothing,
    );
    await t.pump(const Duration(seconds: 13));
    await t.pumpAndSettle();
    expect(find.text('Reserve car'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('offer expired'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('late counter list cannot survive an account switch', (t) async {
    final transport = FakeTransport();
    final load = Completer<Map<String, dynamic>>();
    transport.on('GET', '/v1/rentals', (_) => load.future);
    transport.on('DELETE', '/v1/session', (_) => {});
    final session = await testSession(
      transport: transport,
      signedInAs: 'traveler_A',
    );
    final services = testServices(session);
    await t.pumpWidget(
      TestApp(
        services: services,
        home: RentalPage(services: services),
      ),
    );
    await t.pump();
    await session.signOut();
    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
    expect(await session.signIn('traveler_B'), isTrue);
    load.complete({
      'items': [reserved.toJson()],
    });
    await t.pumpAndSettle();
    expect(find.text('Previous driver car'), findsNothing);
    expect(find.text('Cancel reservation'), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'an open car reservation and actions disappear on logout at large text',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 600);
      addTearDown(t.view.reset);
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final transport = FakeTransport()..on('DELETE', '/v1/session', (_) => {});
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      final services = testServices(session);
      await t.pumpWidget(
        TestApp(
          services: services,
          home: RentalPage(services: services, initial: reserved),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Previous driver car'), findsOneWidget);
      expect(
        find.text('Cancel reservation'),
        providerSandbox ? findsOneWidget : findsNothing,
      );
      expect(t.takeException(), isNull);
      await session.signOut();
      await t.pumpAndSettle();
      expect(find.text('Previous driver car'), findsNothing);
      expect(find.text('Cancel reservation'), findsNothing);
    },
  );
}
