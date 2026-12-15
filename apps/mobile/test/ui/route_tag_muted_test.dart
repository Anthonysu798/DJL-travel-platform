// A cancelled booking's route is muted as a whole (mobile.md 6.11 to 6.13,
// DatedRoute.struck): the span on its capsule ("2 nights", "8 h 45 min",
// "3 days") is set in Secondary ink with the struck anchors, on the receipt
// (DatedRoute, the rental timeline) and in My Trips (TripRoute). A live
// route keeps the span in Ink. Added by the b2e final review: before it the
// span stayed Ink beside struck, muted anchors.
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/features/cars/data/cars_repository.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';

Widget _host(Widget child, {double width = 402, bool contrast = false}) =>
    MaterialApp(
      theme: TravelTheme.light(platform: TargetPlatform.iOS),
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(context).copyWith(highContrast: contrast),
        child: page!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Center(
            child: SizedBox(width: width, child: child),
          ),
        ),
      ),
    );

/// The colour the span's words are drawn in. The tag keeps its units
/// together (PM decision 129 (8)), so where it wraps "2 nights" is drawn
/// with a no-break space: the words are matched without their bindings.
Color? _spanInk(WidgetTester tester, String span) => tester
    .widget<Text>(
      find.descendant(
        of: find.byType(RouteTag),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data?.replaceAll('\u00A0', ' ').replaceAll('\u2060', '') ==
                  span,
        ),
      ),
    )
    .style
    ?.color;

void main() {
  group('RouteTag', () {
    testWidgets('muted: the words are Secondary', (tester) async {
      await tester.pumpWidget(_host(const RouteTag('2 nights', muted: true)));
      expect(_spanInk(tester, '2 nights'), DjlColor.secondary);
    });

    testWidgets('denied: a live tag keeps Ink', (tester) async {
      await tester.pumpWidget(_host(const RouteTag('2 nights')));
      expect(_spanInk(tester, '2 nights'), DjlColor.ink);
    });

    testWidgets('denied: on Ink nothing is muted', (tester) async {
      await tester.pumpWidget(
        _host(const RouteTag('2 nights', onInk: true, muted: true)),
      );
      expect(_spanInk(tester, '2 nights'), DjlColor.onInk);
    });

    testWidgets('Increase Contrast: a muted tag steps up to Ink, as '
        'Secondary text does', (tester) async {
      await tester.pumpWidget(
        _host(const RouteTag('2 nights', muted: true), contrast: true),
      );
      expect(_spanInk(tester, '2 nights'), DjlColor.ink);
    });
  });

  group('DatedRoute', () {
    DatedRoute route({required bool struck}) => DatedRoute(
      from: const RouteAnchor(label: 'Check-in', value: '15:00'),
      to: const RouteAnchor(label: 'Check-out', value: '11:00'),
      span: '2 nights',
      struck: struck,
    );

    testWidgets('a struck route mutes its span on one line', (tester) async {
      await tester.pumpWidget(_host(route(struck: true), width: 500));
      expect(find.byType(RouteLine), findsOneWidget);
      expect(_spanInk(tester, '2 nights'), DjlColor.secondary);
    });

    testWidgets('a struck route mutes its span when stacked', (tester) async {
      await tester.pumpWidget(_host(route(struck: true), width: 120));
      expect(find.byType(RouteLine), findsNothing);
      expect(_spanInk(tester, '2 nights'), DjlColor.secondary);
    });

    testWidgets('denied: a live route keeps its span in Ink', (tester) async {
      await tester.pumpWidget(_host(route(struck: false), width: 500));
      expect(_spanInk(tester, '2 nights'), DjlColor.ink);
      await tester.pumpWidget(_host(route(struck: false), width: 120));
      expect(_spanInk(tester, '2 nights'), DjlColor.ink);
    });

    testWidgets('denied: a struck route on Ink is not muted', (tester) async {
      await tester.pumpWidget(
        _host(
          const DatedRoute(
            from: RouteAnchor(label: 'Check-in', value: '15:00'),
            to: RouteAnchor(label: 'Check-out', value: '11:00'),
            span: '2 nights',
            struck: true,
            onInk: true,
          ),
          width: 500,
        ),
      );
      expect(_spanInk(tester, '2 nights'), DjlColor.onInk);
    });
  });

  group('TripRoute (My Trips)', () {
    testWidgets('a cancelled trip mutes its span, side by side and '
        'stacked', (tester) async {
      const route = TripRoute(
        from: 'Jan 8',
        to: 'Jan 10',
        span: '2 nights',
        struck: true,
      );
      await tester.pumpWidget(_host(route, width: 360));
      expect(find.byType(RouteLine), findsOneWidget);
      expect(_spanInk(tester, '2 nights'), DjlColor.secondary);
      await tester.pumpWidget(_host(route, width: 200));
      expect(find.byType(RouteLine), findsNothing);
      expect(_spanInk(tester, '2 nights'), DjlColor.secondary);
    });

    testWidgets('denied: a live trip keeps its span in Ink', (tester) async {
      const route = TripRoute(from: 'Jan 8', to: 'Jan 10', span: '2 nights');
      await tester.pumpWidget(_host(route, width: 360));
      expect(_spanInk(tester, '2 nights'), DjlColor.ink);
      await tester.pumpWidget(_host(route, width: 200));
      expect(_spanInk(tester, '2 nights'), DjlColor.ink);
    });
  });

  group('RentalTimeline (car receipt)', () {
    final car = carDetailsOf(carDetails())!;

    testWidgets('a cancelled rental mutes its days', (tester) async {
      await tester.pumpWidget(_host(RentalTimeline(car: car, struck: true)));
      expect(_spanInk(tester, '3 days'), DjlColor.secondary);
    });

    testWidgets('denied: a live rental keeps its days in Ink', (tester) async {
      await tester.pumpWidget(_host(RentalTimeline(car: car)));
      expect(_spanInk(tester, '3 days'), DjlColor.ink);
    });
  });
}
