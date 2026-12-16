// The My Trips itinerary: which bookings and moments it lists, the order
// (upcoming first, then the most recent past day), and the sheet's
// headings, Past divider, Close and tapping a moment.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/trips/presentation/widgets/trip_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

Trip _trip(
  String id,
  String kind,
  Map<String, dynamic> details, {
  String status = 'confirmed',
  String? title,
}) => Trip(
  id: id,
  kind: kind,
  title: title ?? '$kind $id',
  status: status,
  supplierStatus: 'accepted',
  paymentStatus: 'captured',
  riskStatus: 'clear',
  currency: 'USD',
  totalMinor: 10000,
  refundedMinor: 0,
  version: 1,
  terms: '',
  details: details,
);

final _flight = _trip('f1', 'flight', {
  'segments': [
    {
      'departureLocal': '2027-01-19T22:30:00',
      'arrivalLocal': '2027-01-20T01:10:00',
    },
    {'departureLocal': 'not a time', 'arrivalLocal': null},
  ],
}, status: 'ticketed');

final _hotel = _trip('h1', 'hotel', {
  'checkIn': '2027-01-16',
  'localCheckInTime': '15:00',
  'checkOut': '2027-01-18',
  'localCheckOutTime': 'noon',
});

final _car = _trip('c1', 'car', {
  'pickupLocal': '2027-01-10T09:00:00',
  'endDate': '2027-01-12',
});

void main() {
  group('itinerary', () {
    test('lists flight legs, hotel stays and car rentals in time order, '
        'skipping unconfirmed bookings and unreadable times', () {
      final pending = _trip('p1', 'hotel', {
        'checkIn': '2027-01-01',
        'checkOut': '2027-01-02',
      }, status: 'pending');
      final transfer = _trip('t1', 'transfer', {'startDate': '2027-01-05'});
      final events = itinerary([_flight, _hotel, _car, pending, transfer]);
      expect(
        [for (final e in events) '${e.local} ${e.action}'],
        [
          '2027-01-10T09:00:00 Pick-up',
          '2027-01-12 Return',
          '2027-01-16T15:00 Check-in',
          '2027-01-18 Check-out',
          '2027-01-19T22:30:00 Departure',
          '2027-01-20T01:10:00 Arrival',
        ],
      );
    });

    test('hotel dates fall back to the stay dates', () {
      final stay = _trip('h2', 'hotel', {
        'startDate': '2027-02-01',
        'endDate': '2027-02-03',
      });
      expect(
        [
          for (final e in itinerary([stay])) e.action,
        ],
        ['Check-in', 'Check-out'],
      );
    });

    test('with today, upcoming days come first and past days run newest '
        'first, each day keeping its own order', () {
      final events = itinerary([_flight, _hotel, _car], today: '2027-01-17');
      expect(
        [for (final e in events) e.local],
        [
          '2027-01-18',
          '2027-01-19T22:30:00',
          '2027-01-20T01:10:00',
          '2027-01-16T15:00',
          '2027-01-12',
          '2027-01-10T09:00:00',
        ],
      );
    });
  });

  group('TripTimeline', () {
    Future<Object?> show(
      WidgetTester tester,
      List<Event> events,
      String today, {
      String? tap,
      bool close = false,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 2400);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      Object? result = 'open';
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession()),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<Object?>(
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      body: SingleChildScrollView(
                        child: TripTimeline(events, today: today),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      if (tap != null) {
        await tester.tap(find.text(tap).first);
        await tester.pumpAndSettle();
      } else if (close) {
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }
      return result;
    }

    testWidgets('a short itinerary has a title, day headings, times, the '
        'Past divider, and Close', (tester) async {
      final events = itinerary([_hotel, _car], today: '2027-01-15');
      await show(tester, events, '2027-01-15');
      expect(find.text('Itinerary'), findsOneWidget);
      expect(find.text('Past'), findsOneWidget);
      expect(find.text('3:00 PM · Check-in'), findsOneWidget);
      expect(find.text('Check-out'), findsOneWidget);
      expect(find.text('9:00 AM · Pick-up'), findsOneWidget);
      expect(find.text('Saturday, January 16, 2027'), findsOneWidget);
      expect(find.text('hotel h1'), findsNWidgets(2));
      expect(find.text('Booking confirmed'), findsWidgets);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Itinerary'), findsNothing);
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets('tapping a moment returns its booking', (tester) async {
      final events = itinerary([_hotel], today: '2027-01-01');
      final picked = await show(
        tester,
        events,
        '2027-01-01',
        tap: '3:00 PM · Check-in',
      );
      expect((picked as Trip?)?.id, 'h1');
    });

    testWidgets('a long itinerary is a list without the title', (tester) async {
      final trips = [
        for (var i = 1; i <= 4; i++)
          _trip('h$i', 'hotel', {
            'checkIn': '2027-0$i-10',
            'checkOut': '2027-0$i-12',
          }),
      ];
      final events = itinerary(trips, today: '2027-01-01');
      expect(events, hasLength(8));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 4000);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession()),
          home: Scaffold(body: TripTimeline(events, today: '2027-01-01')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Itinerary'), findsNothing);
      expect(find.byType(ListView), findsOneWidget);
      expect(find.text('Check-in'), findsNWidgets(4));
      expect(find.text('Past'), findsNothing);
    });
  });
}
