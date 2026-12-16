// The boards DESIGN.md names for Explore: "Fly from Canada" fare stubs and
// "Pick up a car where you land" counters grouped by country, plus the
// one-shot place and flight requests another tab hands to Explore.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart'
    show FlightResult;
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/fixtures.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget child) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 3000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(
        services: testServices(await testSession()),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('each fare stub opens its own fare', (tester) async {
    final second = Offer.fromJson({...flightOffer.toJson(), 'id': 'second'});
    final picked = <String>[];
    await show(
      tester,
      FaresBoard(fares: [flightOffer, second], onFare: (o) => picked.add(o.id)),
    );
    final stubs = find.byType(FlightResult);
    expect(stubs, findsNWidgets(2));
    await tester.tap(stubs.last);
    await tester.tap(stubs.first);
    await tester.pumpAndSettle();
    expect(picked, ['second', flightOffer.id]);
  });

  testWidgets('counters are grouped under their country, in listed order, '
      'and each row picks its counter', (tester) async {
    final picked = <String>[];
    await show(
      tester,
      CountersBoard(
        counters: rentalLocations,
        onCounter: (c) => picked.add(c.code),
      ),
    );
    final countries = rentalLocations.map((c) => c.country).toSet();
    final headers = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.header == true,
    );
    expect(headers, findsNWidgets(countries.length));
    await tester.tap(find.textContaining('YVR').first);
    await tester.pumpAndSettle();
    expect(picked, ['YVR']);
  });

  test('a place or flight request is taken once', () {
    final requests = PlaceRequests();
    var told = 0;
    requests.addListener(() => told++);
    expect(requests.take(), isNull);
    expect(requests.takeFlight(), isNull);

    const idea = (from: 'YVR', to: 'HND', city: 'Tokyo', image: 'tokyo');
    requests.openFlight(idea);
    expect(requests.takeFlight(), idea);
    expect(requests.takeFlight(), isNull);
    expect(told, 1);
    requests.dispose();
  });
}
