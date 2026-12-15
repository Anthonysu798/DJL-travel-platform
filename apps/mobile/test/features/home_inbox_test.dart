import 'dart:async';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/home/presentation/pages/home_inbox.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/fixtures.dart';
import 'trips/trip_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Guests never load bookings. Same fares do not duplicate and saved places can be removed',
    () async {
      final repo = FakeTripsRepository();
      final services = testServices(await testSession(), trips: repo);
      final inbox = HomeInboxController(services);
      addTearDown(inbox.dispose);
      await inbox.refresh();
      expect(repo.cursors, isEmpty);
      inbox.updateFares([flightOffer]);
      inbox.updateFares([flightOffer]);
      expect(inbox.unread, 1);
      await inbox.markAllRead();
      final reopened = HomeInboxController(services);
      addTearDown(reopened.dispose);
      reopened.updateFares([flightOffer]);
      await reopened.refresh();
      expect(reopened.unread, 0);
      reopened.updateFares([
        Offer.fromJson({...flightOffer.toJson(), 'totalMinor': 30000}),
      ]);
      expect(reopened.unread, 1);
      reopened.updateSaved('Toronto', true);
      expect(reopened.unread, 2);
      reopened.updateSaved('Toronto', false);
      expect(reopened.unread, 1);
    },
  );

  test(
    'Trip version updates reopen read items and sign-out discards in-flight data',
    () async {
      final repo = FakeTripsRepository(
        onList: (_) async => TripPage(items: [stayTrip()], nextCursor: null),
      );
      final session = await testSession(signedInAs: 'traveler_A');
      final inbox = HomeInboxController(testServices(session, trips: repo));
      addTearDown(inbox.dispose);
      await inbox.refresh();
      expect(inbox.unread, 1);
      await inbox.markAllRead();
      await inbox.refresh();
      expect(inbox.unread, 0);
      repo.onList = (_) async => TripPage(
        items: [stayTrip(version: 2, status: 'cancelled')],
        nextCursor: null,
      );
      await inbox.refresh();
      expect(inbox.unread, 1);
      final pending = Completer<TripPage>();
      repo.onList = (_) => pending.future;
      final refresh = inbox.refresh();
      await Future<void>.delayed(Duration.zero);
      await session.signOut();
      pending.complete(
        TripPage(items: [stayTrip(version: 3)], nextCursor: null),
      );
      await refresh;
      expect(inbox.unread, 0);
    },
  );

  testWidgets('Read filters, mark all and saved destination navigation', (
    tester,
  ) async {
    final services = testServices(await testSession());
    final inbox = HomeInboxController(services);
    addTearDown(inbox.dispose);
    String? action;
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                action = await Navigator.of(context).push<String>(
                  MaterialPageRoute(
                    builder: (_) => HomeInboxPage(controller: inbox),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('You’re all caught up'), findsOneWidget);
    inbox.updateSaved('Toronto', true);
    await tester.pumpAndSettle();
    expect(find.text('Toronto'), findsOneWidget);
    await tester.tap(find.text('Unread'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark all as read'));
    await tester.pumpAndSettle();
    expect(find.text('Toronto'), findsNothing);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Toronto'));
    await tester.pumpAndSettle();
    expect(action, 'saved');
  });
}
