// A flight trip's booking details on the receipt (docs/design/mobile.md
// 6.11 and 6.13): each leg under its exact label as the receipt's dated
// route, its stops or layover and the places its times are shown in, then
// Passengers and Baggage; a cancelled trip strikes its routes through the
// kind's trip state (OfferKindView.tripSectionsFor, F1d item 22).
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_kind_view.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart' show BookingLine;
import 'package:djl_travel/ui/route.dart';
import 'package:djl_travel/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/finders.dart' show keptText;
import '../trips/trip_fixtures.dart' show fareTrip;
import 'flight_fixtures.dart';

/// The round trip with a layover as the receipt holds it.
Trip _roundTrip({String status = 'ticketed'}) {
  final base = fareTrip(status: status);
  return Trip.fromJson({
    ...base.toJson(),
    'details': {
      ...base.details,
      'baggage': 'Cabin bag and one checked bag',
      'segments': roundTripFare.details['segments'],
    },
  });
}

void main() {
  const view = FlightKindView();

  Future<void> pumpSections(
    WidgetTester tester,
    Trip trip, {
    TripSectionsState? state,
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(402, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(36),
                child: Builder(
                  builder: (context) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: state == null
                        ? view.tripSections(context, trip)
                        : view.tripSectionsFor(context, trip, state),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<DatedRoute> routes(WidgetTester tester) =>
      tester.widgetList<DatedRoute>(find.byType(DatedRoute)).toList();

  testWidgets('each leg is its label over the dated route, then its stops '
      'or layover and the places its times are shown in', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpSections(tester, _roundTrip());
    expect(find.text('Outbound · YYZ to BZE'), findsOneWidget);
    expect(find.text('Return · BZE to YYZ'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Outbound · YYZ to BZE')),
      containsSemantics(isHeader: true),
    );
    final [outbound, back] = routes(tester);
    expect(
      outbound.semanticLabel,
      'YYZ Sun, Feb 7 22:30, BZE Mon, Feb 8 06:15, 8 h 45 min',
    );
    expect(
      back.semanticLabel,
      'BZE Sun, Feb 14 10:40, YYZ Sun, Feb 14 16:45, 5 h 5 min',
    );
    // Drawn with its units kept together (PM decision 132 (7)).
    expect(keptText('Layover in MIA · 1 h 35 min'), findsOneWidget);
    expect(find.text('Nonstop'), findsOneWidget);
    // Each zone is kept whole where the line wraps (PM decision 132 (7)).
    expect(
      keptText('Times shown in Toronto time and Belize time'),
      findsOneWidget,
    );
    expect(
      keptText('Times shown in Belize time and Toronto time'),
      findsOneWidget,
    );
    // The label reads above its route.
    expect(
      tester.getTopLeft(find.text('Outbound · YYZ to BZE')).dy,
      lessThan(tester.getTopLeft(find.byType(DatedRoute).first).dy),
    );
    for (final row in [
      ('Passengers', '1'),
      ('Baggage', 'Cabin bag and one checked bag'),
    ]) {
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is BookingLine &&
              widget.label == row.$1 &&
              widget.value == row.$2,
        ),
        findsOneWidget,
      );
    }
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('a live trip\'s routes are not struck, and tripSections is '
      'the live state', (tester) async {
    await pumpSections(tester, _roundTrip());
    expect(routes(tester).map((route) => route.struck), [false, false]);
    final label = tester.widget<Text>(find.text('Outbound · YYZ to BZE'));
    expect(label.style?.color, DjlColor.ink);
  });

  testWidgets('a cancelled trip strikes its routes and mutes its legs', (
    tester,
  ) async {
    await pumpSections(
      tester,
      _roundTrip(status: 'cancelled'),
      state: const TripSectionsState(cancelled: true),
    );
    expect(routes(tester).map((route) => route.struck), [true, true]);
    final label = tester.widget<Text>(find.text('Outbound · YYZ to BZE'));
    expect(label.style?.color, isNot(DjlColor.ink));
    // The struck values are drawn with a line through them.
    final time = tester.widget<Text>(find.text('22:30'));
    expect(time.style?.decoration, TextDecoration.lineThrough);
  });

  testWidgets('denied: a pending trip is not struck', (tester) async {
    await pumpSections(
      tester,
      _roundTrip(status: 'pending'),
      state: const TripSectionsState(pending: true),
    );
    expect(routes(tester).map((route) => route.struck), [false, false]);
    expect(
      tester.widget<Text>(find.text('22:30')).style?.decoration,
      isNot(TextDecoration.lineThrough),
    );
  });

  testWidgets('denied: a segment without local times or zones gets no '
      'invented route or zone line', (tester) async {
    final base = fareTrip();
    final bare = Trip.fromJson({
      ...base.toJson(),
      'details': {
        ...base.details,
        'segments': [
          {'origin': 'YYZ', 'destination': 'BZE', 'stops': 0},
        ],
      },
    });
    await pumpSections(tester, bare);
    expect(find.byType(DatedRoute), findsNothing);
    expect(find.text('Outbound · YYZ to BZE'), findsOneWidget);
    expect(find.text('Nonstop'), findsOneWidget);
    expect(find.textContaining('Times shown in'), findsNothing);
  });

  testWidgets('one zone at both ends is named once', (tester) async {
    final base = fareTrip();
    final local = Trip.fromJson({
      ...base.toJson(),
      'details': {
        ...base.details,
        'segments': [
          {
            ...(base.details['segments'] as List).single
                as Map<String, dynamic>,
            'departureTimeZone': 'America/Toronto',
            'arrivalTimeZone': 'America/Toronto',
          },
        ],
      },
    });
    await pumpSections(tester, local);
    // Drawn with its zone kept whole (PM decision 132 (7)).
    expect(keptText('Times shown in Toronto time'), findsOneWidget);
    expect(routes(tester).single.span, '4 h 55 min');
  });

  testWidgets('at 200% text the route stacks and nothing overflows', (
    tester,
  ) async {
    await pumpSections(tester, _roundTrip(), textScale: 2);
    expect(tester.takeException(), isNull);
    final from = tester.getTopLeft(find.text('22:30'));
    final to = tester.getTopLeft(find.text('06:15'));
    expect(to.dy, greaterThan(from.dy));
  });
}
