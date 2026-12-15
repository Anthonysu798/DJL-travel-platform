// The flight form's last rows on real phone widths, drawn in Geist (the
// goldens' fonts): the passengers row always keeps its longest word whole;
// the full-width Ink action under it carries the search glyph the hotel and
// car forms show, its label on one line (mobile.md 6.4, 6.8, 7.2; Explore
// C).
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/ui/actions.dart';
import 'package:djl_travel/ui/type.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../goldens/harness.dart' show loadBrandFonts;
import '../../support/fakes.dart';

void main() {
  late FakeFlightsRepository flights;

  Future<void> pumpTicket(
    WidgetTester tester, {
    required double width,
    int passengers = 1,
    double textScale = 1,
  }) async {
    await tester.runAsync(loadBrandFonts);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    flights = FakeFlightsRepository();
    final services = testServices(await testSession(), flights: flights);
    final search = FlightSearchController(
      repository: flights,
      clock: services.clock,
    )..setPassengers(passengers);
    addTearDown(search.dispose);
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: Scaffold(
              body: FlightsPage(
                repository: flights,
                clock: services.clock,
                controller: search,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder pill() => find.byWidgetPredicate(
    (widget) => widget is DjlPill && widget.label == 'Search flights',
  );

  /// The width "passengers" takes in the row's value style.
  double longestWord(WidgetTester tester) {
    final context = tester.element(pill());
    final painter = TextPainter(
      text: TextSpan(
        text: 'passengers',
        style: DjlType.of(context).geist(20, 720, height: 1.2),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// The height of one line of the action's label.
  double labelLine(WidgetTester tester) {
    final context = tester.element(pill());
    final style = DjlType.of(context).button;
    return MediaQuery.textScalerOf(context).scale(style.fontSize!) *
        style.height!;
  }

  // PM decision 121: while a search runs the action reads "Searching
  // flights", as the hotel and car actions do, so the busy pill is found by
  // that label.
  testWidgets('on a 402 pt phone the action carries the search glyph, and '
      'the busy ring takes its place without changing its width', (
    tester,
  ) async {
    await pumpTicket(tester, width: 402);
    expect(tester.widget<DjlPill>(pill()).icon, TravelIcons.search);
    final idle = tester.getSize(pill());
    expect(
      tester.getSize(find.text('Search flights')).height,
      lessThan(labelLine(tester) * 1.5),
    );
    final pending = Completer<List<Offer>>();
    flights.handler = (_) => pending.future;
    await tester.tap(find.text('Search flights'));
    await tester.pump();
    final busy = find.byWidgetPredicate(
      (widget) => widget is DjlPill && widget.label == 'Searching flights',
    );
    expect(tester.widget<DjlPill>(busy).busy, isTrue);
    expect(
      find.descendant(
        of: busy,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(tester.getSize(busy), idle);
    pending.complete(const []);
    await tester.pumpAndSettle();
  });

  for (final width in const [360.0, 375.0, 393.0, 402.0, 411.0]) {
    for (final passengers in const [1, 2, 9]) {
      testWidgets('at $width pt with $passengers passenger(s) the cell keeps '
          '"passengers" whole and the label stays on one line', (tester) async {
        await pumpTicket(tester, width: width, passengers: passengers);
        final value = find.text(
          passengers == 1 ? '1 passenger' : '$passengers passengers',
        );
        // The value's box is as wide as the space it wraps in, so it holds
        // the longest word whole: never "passenger" over "s".
        expect(
          tester.getSize(value).width,
          greaterThanOrEqualTo(longestWord(tester)),
        );
        expect(
          tester.getSize(find.text('Search flights')).height,
          lessThan(labelLine(tester) * 1.5),
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  // Explore C: the action ends the form under the passengers row at its
  // full width, so even a 360 pt phone keeps its glyph.
  testWidgets('on a 360 pt phone the action keeps its glyph at the full '
      'width under the passengers', (tester) async {
    await pumpTicket(tester, width: 360, passengers: 2);
    expect(tester.widget<DjlPill>(pill()).icon, TravelIcons.search);
    final value = tester.getRect(find.text('2 passengers'));
    final action = tester.getRect(pill());
    expect(action.top, greaterThan(value.bottom));
    expect(action.width, 360 - 2 * 20);
  });

  testWidgets('from 130% text the stub stacks and the action keeps its glyph '
      'at the full width', (tester) async {
    await pumpTicket(tester, width: 360, textScale: 1.3);
    expect(tester.widget<DjlPill>(pill()).icon, TravelIcons.search);
    final value = tester.getRect(find.text('1 passenger'));
    final action = tester.getRect(pill());
    expect(action.top, greaterThan(value.bottom));
    expect(action.width, greaterThan(360 * .7));
    expect(tester.takeException(), isNull);
  });
}
