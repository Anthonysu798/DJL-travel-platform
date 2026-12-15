// Results as routes (docs/design/mobile.md 3.2 and 3.3, F2): each vertical's
// search ticket pushes the results it answers as their own route, both share
// the search Explore keeps, and the results header's search stub opens the
// same ticket as a sheet, prefilled. Each vertical's cases pass to its flow
// package (P1 hotels, P2 flights, P3 cars) with its driver.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/ui/ticket.dart';
import 'package:djl_travel/ui/compact_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/car_search_driver.dart';
import '../support/drivers/flight_search_driver.dart';
import '../support/drivers/hotel_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

const _offline = TravelFailure('offline', uncertain: true);
const _offlineMessage =
    'Connection interrupted. Check your connection and try again.';

void _tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 2400);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _pump(WidgetTester tester, AppServices services, Widget page) =>
    tester.pumpWidget(
      TestApp(
        services: services,
        home: Scaffold(body: page),
      ),
    );

String _stubLabel(WidgetTester tester) =>
    tester.getSemantics(find.byType(SearchStub)).label;

void main() {
  group('hotels', () {
    testWidgets('the search stub reads the search sent, and editing the '
        'ticket does not change it until the next search', (tester) async {
      _tall(tester);
      final semantics = tester.ensureSemantics();
      final hotels = FakeHotelsRepository();
      final services = testServices(await testSession(), hotels: hotels);
      await _pump(
        tester,
        services,
        HotelsPage(repository: hotels, clock: services.clock),
      );
      await hotelSearch.enterDestination(tester, ' Belize ');
      await hotelSearch.setGuests(tester, 3);
      await hotelSearch.search(tester);

      expect(find.byType(HotelResultsPage), findsOneWidget);
      expect(find.text('Belize'), findsOneWidget);
      expect(keptText('Sat, Feb 6 – Mon, Feb 8 · 3 guests'), findsOneWidget);
      expect(
        _stubLabel(tester),
        'Edit search: Belize, Sat, Feb 6 to Mon, Feb 8, 3 guests',
      );

      // The sheet shows the same ticket; a change there waits for Search.
      await hotelSearch.openTicket(tester);
      expect(find.text('Find a stay'), findsOneWidget);
      await hotelSearch.chooseDates(tester, checkOut: DateTime(2027, 2, 9));
      await hotelSearch.closeTicket(tester);
      expect(keptText('Sat, Feb 6 – Mon, Feb 8 · 3 guests'), findsOneWidget);
      await hotelSearch.search(tester);
      expect(hotels.searches.last.toQuery()['endDate'], '2027-02-09');
      expect(keptText('Sat, Feb 6 – Tue, Feb 9 · 3 guests'), findsOneWidget);

      // "Lowest total" sorts the loaded stays by what they cost in all.
      await tester.tap(chip('Lowest total'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(chip('Lowest total')).selected, isTrue);
      semantics.dispose();
    });

    testWidgets('a new search from the sheet that fails keeps its message in '
        'the sheet, then shows it on the results once the sheet closes', (
      tester,
    ) async {
      _tall(tester);
      var fail = false;
      final hotels = FakeHotelsRepository(
        (_) async => fail ? throw _offline : const [hotelOffer],
      );
      final services = testServices(await testSession(), hotels: hotels);
      await _pump(
        tester,
        services,
        HotelsPage(repository: hotels, clock: services.clock),
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      await hotelSearch.search(tester);
      expect(find.text('1 stay'), findsOneWidget);

      fail = true;
      await hotelSearch.search(tester);
      expect(find.text(_offlineMessage), findsOneWidget);
      expect(find.text('1 stay'), findsNothing);
      await hotelSearch.closeTicket(tester);
      expect(find.text(_offlineMessage), findsOneWidget);
      expect(find.byType(HotelResultsPage), findsOneWidget);

      // The next search from the sheet lists stays again and closes it.
      fail = false;
      await hotelSearch.search(tester);
      expect(find.text('1 stay'), findsOneWidget);
      expect(find.text(_offlineMessage), findsNothing);
      expect(find.text('Find a stay'), findsNothing);
    });

    testWidgets('an empty answer says so and keeps the chips', (tester) async {
      _tall(tester);
      final hotels = FakeHotelsRepository((_) async => const []);
      final services = testServices(await testSession(), hotels: hotels);
      await _pump(
        tester,
        services,
        HotelsPage(repository: hotels, clock: services.clock),
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      await hotelSearch.search(tester);
      expect(find.text('0 stays'), findsOneWidget);
      expect(
        find.text(
          'No stays match. Change the destination or remove the filter.',
        ),
        findsOneWidget,
      );
      expect(chip('Refundable only'), findsOneWidget);
    });

    testWidgets('a guests choice keeps keyboard focus, and a choice made in '
        'the sheet reaches the ticket on Explore', (tester) async {
      _tall(tester);
      final services = testServices(await testSession());
      await tester.pumpWidget(TravelApp(services: services));
      await tester.pumpAndSettle();
      final guests = cell('Guests');
      // Chosen from the keyboard, the control keeps focus (mobile.md 8.9):
      // Enter opens the guests sheet, an arrow adds a guest, Enter closes
      // it and hands focus back to the Guests cell.
      final node = Focus.of(
        tester.element(
          find.descendant(of: guests, matching: find.byType(Text)).first,
        ),
      )..requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(tester.widget<CompactField>(guests).value, startsWith('3 adults'));
      expect(node.hasPrimaryFocus, isTrue);

      await hotelSearch.enterDestination(tester, 'Belize');
      await hotelSearch.search(tester);
      await hotelSearch.openTicket(tester);
      await hotelSearch.setGuests(tester, 4);
      await hotelSearch.closeTicket(tester);
      await hotelSearch.backToTicket(tester);
      expect(find.text('Search hotels'), findsOneWidget);
      expect(tester.widget<CompactField>(guests).value, startsWith('4 adults'));
    });

    testWidgets('leaving while a search runs drops its answer', (tester) async {
      _tall(tester);
      final answer = Completer<List<Offer>>();
      final hotels = FakeHotelsRepository((_) => answer.future);
      final services = testServices(await testSession(), hotels: hotels);
      await _pump(
        tester,
        services,
        HotelsPage(repository: hotels, clock: services.clock),
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      await tester.tap(find.text('Search hotels'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      answer.complete(const [hotelOffer]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('flights', () {
    testWidgets('the ticket edits round trips, party and cabin; the results '
        'apply Nonstop and the cabin on the device', (tester) async {
      _tall(tester);
      final semantics = tester.ensureSemantics();
      final economy = flightOffer;
      final business = Offer.fromJson({
        ...flightOffer.toJson(),
        'id': 'mock-flight-business',
        'title': 'Synthetic Air 202',
        'totalMinor': 39900,
        'details': {
          ...flightOffer.details,
          'cabin': 'Business',
          'segments': [
            <String, dynamic>{
              ...(flightOffer.details['segments'] as List).single
                  as Map<String, dynamic>,
              'stops': 1,
            },
          ],
        },
      });
      final flights = FakeFlightsRepository((_) async => [economy, business]);
      final services = testServices(await testSession(), flights: flights);
      await _pump(
        tester,
        services,
        FlightsPage(repository: flights, clock: services.clock),
      );
      await tester.tap(find.text('Round trip'));
      await tester.pumpAndSettle();
      await flightSearch.chooseDates(
        tester,
        depart: DateTime(2027, 2, 10),
        returnDate: DateTime(2027, 2, 20),
      );
      await flightSearch.setPassengers(tester, 2);
      await flightSearch.search(tester);

      final query = flights.searches.single.toQuery();
      expect(query['startDate'], '2027-02-10');
      expect(query['endDate'], '2027-02-20');
      expect(query['guests'], '2');
      expect(find.byType(FlightResultsPage), findsOneWidget);
      expect(routeText('YYZ → BZE'), findsOneWidget);
      expect(
        keptText('Wed, Feb 10 – Sat, Feb 20 · 2 passengers'),
        findsOneWidget,
      );
      expect(
        _stubLabel(tester),
        'Edit search: YYZ to BZE, Wed, Feb 10 to Sat, Feb 20, 2 passengers',
      );
      expect(find.text('2 fares'), findsOneWidget);

      await tester.tap(chip('Nonstop'));
      await tester.pumpAndSettle();
      expect(find.text('1 fare'), findsOneWidget);
      expect(keptText('Synthetic Air 202'), findsNothing);
      await tester.tap(chip('Nonstop'));
      await tester.pumpAndSettle();
      // The chip may lie past the edge of its sideways row (decision 108).
      await tester.ensureVisible(chip('Lowest total'));
      await tester.pumpAndSettle();
      await tester.tap(chip('Lowest total'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(keptText('Synthetic Air 202')).dy,
        lessThan(tester.getTopLeft(keptText(flightOffer.title)).dy),
      );

      // The cabin, chosen in the sheet, narrows the listed fares too.
      await flightSearch.openTicket(tester);
      await flightSearch.chooseCabin(tester, 'Business');
      await flightSearch.closeTicket(tester);
      expect(find.text('1 fare'), findsOneWidget);
      expect(keptText(flightOffer.title), findsNothing);

      // A one-way search reads one date.
      await flightSearch.openTicket(tester);
      await tester.tap(find.text('One way'));
      await tester.pumpAndSettle();
      await flightSearch.search(tester);
      expect(keptText('Wed, Feb 10 · 2 passengers'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a new search from the sheet that fails keeps its message in '
        'the sheet, then shows it on the results once the sheet closes', (
      tester,
    ) async {
      _tall(tester);
      var fail = false;
      final flights = FakeFlightsRepository(
        (_) async => fail ? throw _offline : const [flightOffer],
      );
      final services = testServices(await testSession(), flights: flights);
      await _pump(
        tester,
        services,
        FlightsPage(repository: flights, clock: services.clock),
      );
      await flightSearch.search(tester);
      expect(find.text('1 fare'), findsOneWidget);
      fail = true;
      await flightSearch.search(tester);
      expect(find.text(_offlineMessage), findsOneWidget);
      await flightSearch.closeTicket(tester);
      expect(find.text(_offlineMessage), findsOneWidget);
      expect(
        find.text(
          'No flights match. Remove a filter or choose different '
          'dates and airports.',
        ),
        findsNothing,
      );
    });

    testWidgets('an empty answer says so', (tester) async {
      _tall(tester);
      final flights = FakeFlightsRepository((_) async => const []);
      final services = testServices(await testSession(), flights: flights);
      await _pump(
        tester,
        services,
        FlightsPage(repository: flights, clock: services.clock),
      );
      await flightSearch.search(tester);
      expect(
        find.text(
          'No flights match. Remove a filter or choose different dates and airports.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('leaving while a search runs drops its answer', (tester) async {
      _tall(tester);
      final answer = Completer<List<Offer>>();
      final flights = FakeFlightsRepository((_) => answer.future);
      final services = testServices(await testSession(), flights: flights);
      await _pump(
        tester,
        services,
        FlightsPage(repository: flights, clock: services.clock),
      );
      await tester.tap(find.text('Search flights'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      answer.complete(const [flightOffer]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('cars', () {
    /// 2027-01-07 09:00 in Toronto.
    final now = DateTime.utc(2027, 1, 7, 14);

    testWidgets('the times keep their keys, and a time chosen in the sheet '
        'reaches the ticket', (tester) async {
      _tall(tester);
      final cars = FakeCarsRepository((_) async => [carOffer]);
      final services = testServices(
        await testSession(),
        cars: cars,
        today: now,
      );
      await _pump(
        tester,
        services,
        CarsPage(repository: cars, clock: services.clock),
      );
      await tester.pumpAndSettle();
      // Every existing ValueKey survives (mobile.md 8.10).
      const pickUp = ValueKey('Pick-up-time');
      expect(find.byKey(pickUp), findsOneWidget);
      expect(find.byKey(const ValueKey('Drop-off-time')), findsOneWidget);
      String? shown() => tester.widget<TicketCell>(find.byKey(pickUp)).value;
      final first = shown();

      await carSearch.search(tester);
      await carSearch.openTicket(tester);
      final other = counterTimeSlots.firstWhere((slot) => slot != first);
      await carSearch.chooseTime(tester, 'Pick-up time', other);
      expect(shown(), other);
      await carSearch.closeTicket(tester);
      await carSearch.backToTicket(tester);
      expect(find.text('Rent a car'), findsOneWidget);
      expect(shown(), other);
    });

    testWidgets('a one-way search reads both counters on the stub', (
      tester,
    ) async {
      _tall(tester);
      final semantics = tester.ensureSemantics();
      final cars = FakeCarsRepository((_) async => [carOffer]);
      final services = testServices(
        await testSession(),
        cars: cars,
        today: now,
      );
      await _pump(
        tester,
        services,
        CarsPage(repository: cars, clock: services.clock),
      );
      await tester.pumpAndSettle();
      await tester.tap(carSearch.oneWay);
      await tester.pumpAndSettle();
      await carSearch.search(tester);
      final query = cars.searches.single.toQuery();
      expect(find.byType(CarResultsPage), findsOneWidget);
      expect(routeText('YYZ → ${query['dropoff']}'), findsOneWidget);
      expect(
        routeText('Sat, Feb 6, 10:00 → Tue, Feb 9, 10:00'),
        findsOneWidget,
      );
      expect(
        _stubLabel(tester),
        'Edit search: YYZ → ${query['dropoff']}, Sat, Feb 6, 10:00 to Tue, '
        'Feb 9, 10:00',
      );
      semantics.dispose();
    });

    testWidgets('a new search from the sheet that fails keeps its message in '
        'the sheet, then shows it on the results once the sheet closes', (
      tester,
    ) async {
      _tall(tester);
      var fail = false;
      final cars = FakeCarsRepository(
        (_) async => fail ? throw _offline : [carOffer],
      );
      final services = testServices(
        await testSession(),
        cars: cars,
        today: now,
      );
      await _pump(
        tester,
        services,
        CarsPage(repository: cars, clock: services.clock),
      );
      await tester.pumpAndSettle();
      await carSearch.search(tester);
      expect(find.text('1 car'), findsOneWidget);
      fail = true;
      await carSearch.search(tester);
      expect(find.text(_offlineMessage), findsOneWidget);
      await carSearch.closeTicket(tester);
      expect(find.text(_offlineMessage), findsOneWidget);
      expect(find.text('1 car'), findsNothing);
    });

    testWidgets('leaving while a search runs drops its answer', (tester) async {
      _tall(tester);
      final answer = Completer<List<Offer>>();
      final cars = FakeCarsRepository((_) => answer.future);
      final services = testServices(
        await testSession(),
        cars: cars,
        today: now,
      );
      await _pump(
        tester,
        services,
        CarsPage(repository: cars, clock: services.clock),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search cars'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      answer.complete([carOffer]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  test('results routes carry their search and keep the section bar', () {
    expect(resultsPaths, {
      '/hotels/results',
      '/flights/results',
      '/cars/results',
    });
    const signIn = SignInRoute();
    expect(signIn.staysInSection, isFalse);
    expect(const SavedDetailsRoute().path, '/account/details');
    expect(const TravelSupportRoute().path, '/support');
  });
}
