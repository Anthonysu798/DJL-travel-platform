// My Trips' organizer over the ledger: searching bookings down to none and
// Reset filters, the booking type picker, the period chips, opening a
// booking from the itinerary, and reloading when the tab shows again.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/features/trips/presentation/widgets/trip_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import 'trip_fixtures.dart';

void main() {
  late FakeTripsRepository repository;
  late TravelerSession session;
  late int lists;

  Widget page({required bool displayed}) => TestApp(
    services: testServices(session, trips: repository),
    home: Scaffold(
      body: TripsPage(
        session: session,
        repository: repository,
        displayed: displayed,
        showDemoProfiles: true,
      ),
    ),
  );

  Future<void> pump(WidgetTester tester, {bool displayed = true}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2600);
    addTearDown(tester.view.reset);
    lists = 0;
    repository = FakeTripsRepository(
      onList: (_) async {
        lists++;
        return TripPage(items: ledgerTrips(), nextCursor: null);
      },
    );
    session = await testSession(signedInAs: 'traveler_A');
    await tester.pumpWidget(page(displayed: displayed));
    await tester.pumpAndSettle();
  }

  testWidgets('a search that matches nothing offers Reset filters', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Search bookings'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'no such booking');
    await tester.pumpAndSettle();
    expect(find.text('No matching bookings'), findsOneWidget);

    await tester.tap(find.text('Reset filters'));
    await tester.pumpAndSettle();
    expect(find.text('No matching bookings'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Yorkville Court'), findsWidgets);
  });

  testWidgets('the booking type picker narrows the list to one kind', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Booking type'));
    await tester.pumpAndSettle();
    expect(find.text('Booking type'), findsWidgets);
    await tester.tap(find.text('Cars'));
    await tester.pumpAndSettle();
    expect(find.text('Yorkville Court'), findsNothing);

    await tester.tap(find.byTooltip('Booking type'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All').last);
    await tester.pumpAndSettle();
    expect(find.text('Yorkville Court'), findsWidgets);
  });

  Finder chip(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
    ),
    matching: find.text(label),
  );

  testWidgets('a period chip shows only that period', (tester) async {
    await pump(tester);
    // The past stay is not cancelled.
    expect(find.text('Coal Harbour Suites'), findsWidgets);
    await tester.ensureVisible(chip('Cancelled'));
    await tester.pumpAndSettle();
    await tester.tap(chip('Cancelled'));
    await tester.pumpAndSettle();
    expect(find.text('Coal Harbour Suites'), findsNothing);
    await tester.ensureVisible(chip('Past'));
    await tester.pumpAndSettle();
    await tester.tap(chip('Past'));
    await tester.pumpAndSettle();
    expect(find.text('Coal Harbour Suites'), findsWidgets);
  });

  testWidgets('a moment in the itinerary opens its booking', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Itinerary'));
    await tester.pumpAndSettle();
    final timeline = find.byType(TripTimeline);
    expect(timeline, findsOneWidget);
    final first = tester.widget<TripTimeline>(timeline).events.first;
    await tester.tap(
      find
          .descendant(of: timeline, matching: find.text(first.trip.title))
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(ReceiptPage), findsOneWidget);
  });

  testWidgets('showing the tab again reloads the ledger', (tester) async {
    await pump(tester, displayed: false);
    final before = lists;
    await tester.pumpWidget(page(displayed: true));
    await tester.pumpAndSettle();
    expect(lists, before + 1);
  });
}
