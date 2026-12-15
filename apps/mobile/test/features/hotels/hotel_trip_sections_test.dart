// The receipt's hotel booking details (docs/design/mobile.md 6.11, 6.13):
// the dated route "Check-in 15:00 — 2 nights — Check-out 11:00" with the
// dates under the times, one line "Times shown in Toronto time · 1 guest",
// and, through the receipt's trip state (OfferKindView.tripSectionsFor), a
// cancelled stay's dates struck and its route muted.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart' show BookingLine;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/finders.dart' show keptText;

Trip _stay({
  String status = 'confirmed',
  Map<String, dynamic> details = const {},
  Set<String> without = const {},
}) {
  final all = <String, dynamic>{
    'checkIn': '2027-01-08',
    'checkOut': '2027-01-10',
    'nights': 2,
    'guests': 1,
    'room': 'Lake View King',
    'destination': 'Toronto',
    'timeZone': 'America/Toronto',
    'localCheckInTime': '15:00',
    'localCheckOutTime': '11:00',
    ...details,
  }..removeWhere((key, _) => without.contains(key));
  return Trip(
    id: 'SYN-7Q4K-28MX',
    kind: 'hotel',
    title: 'The Harbourfront',
    status: status,
    supplierStatus: 'accepted',
    paymentStatus: 'captured',
    riskStatus: 'allow',
    currency: 'USD',
    totalMinor: 48600,
    refundedMinor: 0,
    version: 1,
    terms: 'Synthetic terms.',
    details: all,
  );
}

/// Pumps [trip]'s hotel sections, through [state] when given and through
/// the kind's plain tripSections otherwise.
Future<void> _pump(
  WidgetTester tester,
  Trip trip, {
  TripSectionsState? state,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(402, 900);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  const view = HotelKindView();
  await tester.pumpWidget(
    TestApp(
      services: testServices(await testSession()),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: Builder(
              builder: (context) => ListView(
                padding: const EdgeInsets.all(16),
                children: state == null
                    ? view.tripSections(context, trip)
                    : view.tripSectionsFor(context, trip, state),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

DatedRoute _route(WidgetTester tester) =>
    tester.widget<DatedRoute>(find.byType(DatedRoute));

void main() {
  testWidgets('a live stay: the times large with the dates under them, the '
      'nights between, then the zone and the party on one line', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _stay(), state: TripSectionsState.live);
    final route = _route(tester);
    expect(route.from.label, 'Check-in');
    expect(route.from.value, '15:00');
    expect(route.from.detail, 'Fri, Jan 8, 2027');
    expect(route.to.label, 'Check-out');
    expect(route.to.value, '11:00');
    expect(route.to.detail, 'Sun, Jan 10, 2027');
    expect(route.span, '2 nights');
    expect(route.struck, isFalse);
    expect(find.text('Times shown in Toronto time · 1 guest'), findsOneWidget);
    // The route reads as one sentence, and the line after it as its own.
    expect(
      find.bySemanticsLabel(
        'Check-in Fri, Jan 8, 2027 15:00, Check-out Sun, Jan 10, 2027 11:00, '
        '2 nights',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Times shown in Toronto time · 1 guest'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('a cancelled stay: the dates struck and the route muted', (
    tester,
  ) async {
    await _pump(
      tester,
      _stay(status: 'cancelled'),
      state: const TripSectionsState(cancelled: true),
    );
    expect(_route(tester).struck, isTrue);
    expect(
      tester.widget<Text>(find.text('15:00')).style?.decoration,
      TextDecoration.lineThrough,
    );
    expect(
      tester.widget<Text>(find.text('Fri, Jan 8, 2027')).style?.decoration,
      TextDecoration.lineThrough,
    );
    // The line under it is kept as it was.
    expect(find.text('Times shown in Toronto time · 1 guest'), findsOneWidget);
  });

  testWidgets('without the receipt\'s state, a trip the server reports '
      'cancelled is struck', (tester) async {
    await _pump(tester, _stay(status: 'cancelled'));
    expect(_route(tester).struck, isTrue);
  });

  for (final (name, trip, state) in [
    ('a confirmed trip', _stay(), null),
    ('a pending trip', _stay(status: 'pending'), null),
    (
      'a pending state',
      _stay(status: 'pending'),
      const TripSectionsState(pending: true),
    ),
    ('a declined trip', _stay(status: 'declined'), null),
  ]) {
    testWidgets('denied: $name keeps its dates unstruck', (tester) async {
      await _pump(tester, trip, state: state);
      expect(_route(tester).struck, isFalse);
      expect(
        tester.widget<Text>(find.text('15:00')).style?.decoration,
        isNot(TextDecoration.lineThrough),
      );
    });
  }

  testWidgets('without local times the dates alone, set smaller; a party '
      'of two', (tester) async {
    await _pump(
      tester,
      _stay(
        details: {'guests': 2},
        without: {'localCheckInTime', 'localCheckOutTime'},
      ),
    );
    final route = _route(tester);
    expect(route.from.value, 'Fri, Jan 8, 2027');
    expect(route.from.detail, isNull);
    expect(route.to.value, 'Sun, Jan 10, 2027');
    expect(route.valueStyle, isNotNull);
    expect(find.text('15:00'), findsNothing);
    expect(find.text('Times shown in Toronto time · 2 guests'), findsOneWidget);
  });

  testWidgets('denied: one time alone is not shown as a time', (tester) async {
    await _pump(tester, _stay(without: {'localCheckOutTime'}));
    expect(_route(tester).from.value, 'Fri, Jan 8, 2027');
    expect(find.text('15:00'), findsNothing);
  });

  testWidgets('the nights come from the dates when the details carry none', (
    tester,
  ) async {
    await _pump(
      tester,
      _stay(details: {'checkOut': '2027-01-11'}, without: {'nights'}),
    );
    expect(_route(tester).span, '3 nights');
  });

  testWidgets('without a zone the line is the party alone; without either '
      'there is no line', (tester) async {
    await _pump(tester, _stay(without: {'timeZone'}));
    expect(find.text('1 guest'), findsOneWidget);
    expect(find.textContaining('Times shown in'), findsNothing);
    await _pump(tester, _stay(without: {'timeZone', 'guests'}));
    expect(find.textContaining('guest'), findsNothing);
    expect(find.byType(DatedRoute), findsOneWidget);
  });

  testWidgets('without both dates, each date the details carry is its own '
      'line', (tester) async {
    await _pump(tester, _stay(without: {'checkOut'}));
    expect(find.byType(DatedRoute), findsNothing);
    final lines = tester.widgetList<BookingLine>(find.byType(BookingLine));
    expect([for (final line in lines) line.label], ['Check-in']);
    expect(keptText('Fri, Jan 8, 2027 · 15:00'), findsOneWidget);

    await _pump(tester, _stay(without: {'checkIn'}));
    final only = tester.widgetList<BookingLine>(find.byType(BookingLine));
    expect([for (final line in only) line.label], ['Check-out']);
    expect(keptText('Sun, Jan 10, 2027 · 11:00'), findsOneWidget);
  });

  testWidgets('at 200% text the ends stack and nothing overflows', (
    tester,
  ) async {
    await _pump(tester, _stay(), textScale: 2);
    expect(
      tester.getTopLeft(find.text('11:00')).dy,
      greaterThan(tester.getBottomLeft(find.text('15:00')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  test('the check-in step of the detail\'s timeline', () {
    expect(
      stayCheckInLine(_stay().details),
      'Fri, Jan 8, 2027 · 15:00 (Toronto time)',
    );
    expect(
      stayCheckInLine(_stay(without: {'timeZone', 'localCheckInTime'}).details),
      'Fri, Jan 8, 2027',
    );
    expect(stayCheckInLine(_stay(without: {'checkIn'}).details), isNull);
    expect(
      stayCheckInLine(_stay(details: {'checkIn': 'soon'}).details),
      isNull,
    );
  });
}
