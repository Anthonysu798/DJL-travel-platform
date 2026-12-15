import 'support/guide_fixture.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:djl_travel/features/home/data/guide_saves.dart';
import 'support/finders.dart' show tab;
import 'dart:async';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/home/data/explore_guide.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/fakes.dart';
import 'support/fixtures.dart';
import 'features/home/fake_home_browse.dart';

Offer sample({
  String? expiry,
  String origin = 'YYZ',
  String currency = 'USD',
}) => Offer.fromJson({
  ...flightOffer.toJson(),
  'currency': currency,
  'details': {
    ...flightOffer.details,
    'origin': origin,
    'destination': 'YVR',
    'expiresAt': ?expiry,
  },
});

void main() {
  test('device favorites do not cross the session boundary', () async {
    final session = await testSession();
    final services = testServices(session);
    final saves = GuideSaves.of(services);
    await saves.toggle('tokyo');
    expect(saves.ids, contains('tokyo'));
    session.alias = 'traveler_A';
    session.generation++;
    session.notifyListeners();
    await saves.toggle('banff');
    expect(saves.ids, {'banff'});
    session.alias = 'traveler_B';
    session.generation++;
    session.notifyListeners();
    expect(saves.ids, isEmpty);
  });

  testWidgets(
    'A saved guide-only city has a working Home thumbnail and keeps the booking handoff',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final services = testServices(await testSession());
      await t.pumpWidget(TravelApp(services: services));
      await t.pumpAndSettle();
      await GuideSaves.of(services).toggle('tokyo');
      await t.pumpAndSettle();
      await t.tap(tab('Home'));
      await t.pumpAndSettle();
      final scroll = t.widget<TravelHome>(find.byType(TravelHome)).scroll;
      scroll.jumpTo(400);
      await t.pumpAndSettle();
      final button = find.byTooltip('Saved destinations');
      await t.ensureVisible(button);
      await t.pumpAndSettle();
      await t.tap(button);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Tokyo'), findsWidgets);
      await t.tap(find.text('Tokyo').first);
      await t.pumpAndSettle();
      expect(scroll.offset, 0);
      expect(find.text('Tokyo'), findsWidgets);
    },
  );

  test('dated samples exclude expired, other origin and wrong currency', () {
    final now = DateTime(2027, 1, 7);
    final f = GuideFilter()..budget = 500;
    List<GuidePlace> match(Offer offer) =>
        f.results(guideFares([offer], f.origin, now), {}, places);
    expect(match(sample()).single.name, 'Vancouver');
    expect(match(sample(currency: 'CAD')), isEmpty);
    expect(match(sample(origin: 'YUL')), isEmpty);
    expect(match(sample(expiry: '2027-01-01')), isEmpty);
    f.budget = 300;
    expect(match(sample()), isEmpty);
  });
  for (final target in [
    'Flights  YYZ → YYC',
    'Search stays',
    'Car rentals · YYC',
  ]) {
    testWidgets('Guide opens $target and keeps the selected mood', (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final flights = FakeFlightsRepository(),
          hotels = FakeHotelsRepository(),
          cars = FakeCarsRepository();
      final services = testServices(
        await testSession(),
        flights: flights,
        hotels: hotels,
        cars: cars,
      );
      await t.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(body: ExplorePage(services: services)),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder item) async {
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('mood-1')));
      await tap(find.text('Banff').first);
      final action = target.startsWith('Flights')
          ? 'flight'
          : target.startsWith('Car')
          ? 'car'
          : 'stay';
      await tap(find.byKey(ValueKey('place-$action')));
      if (target.startsWith('Flights')) {
        expect(flights.searches.single.origin, 'YYZ');
        expect(flights.searches.single.destination, 'YYC');
      } else if (target.startsWith('Car')) {
        expect(cars.searches, hasLength(1));
      } else {
        expect(hotels.searches, hasLength(1));
      }
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Plan this trip'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Whistler'), findsOneWidget);
      expect(find.text('Tokyo'), findsNothing);
    });
  }
  testWidgets('budget sheet handles loading, retry, no matches and reset', (
    t,
  ) async {
    final waiting = Completer<List<Offer>>();
    final repo = FakeHomeBrowse(fares: () => waiting.future);
    final services = testServices(await testSession());
    final source = HomeBoardsSource(browse: repo, clock: services.clock);
    addTearDown(source.dispose);
    unawaited(source.fares.load());
    await t.pumpWidget(
      TestApp(
        services: services,
        home: Scaffold(
          body: ExplorePage(services: services, boards: source),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('guide-filters')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    waiting.completeError(Exception('offline'));
    await t.pumpAndSettle();
    repo.fares = () async => [sample()];
    await t.tap(find.text('Retry fares').last);
    await t.pumpAndSettle();
    expect(repo.fareCalls, 2);
    await t.tap(find.text('USD 300'));
    await t.pumpAndSettle();
    await t.tap(find.text('Show 0 places'));
    await t.pumpAndSettle();
    expect(find.text('No matching places'), findsOneWidget);
    await t.tap(find.text('Reset'));
    await t.pumpAndSettle();
    expect(find.text('Banff'), findsOneWidget);
  });
}
