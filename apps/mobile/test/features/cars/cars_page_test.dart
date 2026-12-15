import 'dart:async';
import 'dart:ui' show SemanticsValidationResult;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/cars/domain/rental_rules.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/shared/widgets/field_error.dart';
import 'package:djl_travel/shared/widgets/retry_wait.dart';
import 'package:djl_travel/ui/ticket.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/car_search_driver.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart' as finders;
import '../../support/fixtures.dart';

/// 2027-01-07 09:00 in Toronto.
final now = DateTime.utc(2027, 1, 7, 14);

final economy = carOffer;
final manualCompact = carOfferWith(
  id: 'car-manual-compact',
  title: 'Volkswagen Golf or similar',
  totalMinor: 12882,
  refundable: false,
  details: carDetails(
    vehicleClass: 'compact',
    vehicleName: 'Volkswagen Golf or similar',
    transmission: 'manual',
    supplier: 'Harbour Car Hire',
    seats: 5,
    bags: 2,
    refundable: false,
  ),
);
final minivan = carOfferWith(
  id: 'car-minivan',
  title: 'Chrysler Pacifica or similar',
  totalMinor: 27798,
  details: carDetails(
    vehicleClass: 'minivan',
    vehicleName: 'Chrysler Pacifica or similar',
    seats: 7,
    bags: 4,
    counter: 'shuttle',
  ),
);
final premium = carOfferWith(
  id: 'car-premium',
  title: 'BMW 3 Series or similar',
  totalMinor: 33561,
  details: carDetails(
    vehicleClass: 'premium',
    vehicleName: 'BMW 3 Series or similar',
    supplier: 'Harbour Car Hire',
    seats: 5,
    bags: 3,
    mileage: 'limited',
  ),
);
final catalog = [economy, manualCompact, minivan, premium];

void main() {
  late FakeCarsRepository cars;

  Future<AppServices> pumpCars(
    WidgetTester tester, {
    FakeCarsRepository? repository,
    double textScale = 1,
    bool disableAnimations = false,
    Size size = const Size(420, 3200),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    cars = repository ?? FakeCarsRepository((_) async => catalog);
    final services = testServices(await testSession(), cars: cars, today: now);
    await tester.pumpWidget(
      TestApp(
        services: services,
        disableAnimations: disableAnimations,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: Scaffold(
              body: CarsPage(repository: cars, clock: services.clock),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return services;
  }

  Future<void> search(WidgetTester tester) => carSearch.search(tester);

  Switch oneWaySwitch(WidgetTester tester) =>
      tester.widget<Switch>(finders.toggle('Return to a different location'));

  TicketCell dateControl(WidgetTester tester, String label) =>
      tester.widget<TicketCell>(finders.cell(label));

  bool searchEnabled(WidgetTester tester) =>
      tester
          .widget<ButtonStyleButton>(
            find.ancestor(
              of: find.text('Search cars'),
              matching: find.bySubtype<ButtonStyleButton>(),
            ),
          )
          .onPressed !=
      null;

  Future<void> chooseDate(WidgetTester tester, String label, String typed) =>
      carSearch.chooseDate(tester, label, typed);

  Future<void> chooseTime(WidgetTester tester, String label, String time) =>
      carSearch.chooseTime(tester, label, time);

  // The Sort and Filters sheets on the results ([label] names the value the
  // control showed before; the sheets list every option).
  Future<void> chooseFilter<T>(
    WidgetTester tester,
    String label,
    String option,
  ) => T == CarSort
      ? carSearch.chooseSort(tester, option)
      : carSearch.chooseFilter(tester, option);

  List<String> resultTitles(WidgetTester tester) {
    final titles = [for (final offer in catalog) offer.title];
    final shown = [
      for (final title in titles)
        if (find.text(title).evaluate().isNotEmpty) title,
    ];
    shown.sort(
      (a, b) => tester
          .getTopLeft(find.text(a))
          .dy
          .compareTo(tester.getTopLeft(find.text(b)).dy),
    );
    return shown;
  }

  group('search', () {
    testWidgets('the default search is a counter-local round trip', (
      tester,
    ) async {
      await pumpCars(tester);
      expect(find.text('Rent a car'), findsOneWidget);
      expect(finders.cell('Pick-up · YYZ'), findsOneWidget);
      // The counter hours are said once, under the route line (PM decision
      // 108); the drop-off at the same counter no longer repeats its place.
      expect(
        find.textContaining('Local time at Toronto Pearson Airport'),
        findsOneWidget,
      );
      await search(tester);

      expect(cars.searches.single.toQuery(), {
        'pickup': 'YYZ',
        'pickupDate': '2027-02-06',
        'pickupTime': '10:00',
        'dropoffDate': '2027-02-09',
        'dropoffTime': '10:00',
        'driverAge': '25_69',
      });
      expect(find.text('4 cars'), findsOneWidget);
      expect(find.text('YYZ · 3 days'), findsOneWidget);
      expect(resultTitles(tester), [
        economy.title,
        manualCompact.title,
        minivan.title,
        premium.title,
      ]);
      expect(find.text('Prepaid, nonrefundable'), findsOneWidget);
      expect(find.text('600 km included'), findsOneWidget);
    });

    testWidgets('time and age choices reach the query', (tester) async {
      await pumpCars(tester);
      await chooseTime(tester, 'Pick-up time', '07:30');
      await chooseTime(tester, 'Drop-off time', '22:00');
      await carSearch.chooseDriverAge(tester, '21–24');
      await search(tester);
      final query = cars.searches.single.toQuery();
      expect(query['pickupTime'], '07:30');
      expect(query['dropoffTime'], '22:00');
      expect(query['driverAge'], '21_24');
      // Only counter hours are offered.
      await carSearch.openDates(tester, 'Pick-up time');
      expect(find.text('06:30'), findsNothing);
      expect(find.text('23:30'), findsNothing);
    });

    testWidgets('a past pickup and a long rental are refused inline', (
      tester,
    ) async {
      await pumpCars(tester);
      await chooseDate(tester, 'Pick-up date', '01/07/2027');
      await chooseTime(tester, 'Pick-up time', '07:00');
      await search(tester);

      expect(find.text(RentalRules.futurePickup), findsOneWidget);
      expect(find.text(RentalRules.rentalLength), findsOneWidget);
      expect(cars.searches, isEmpty);
      final pickup = tester.getSemantics(finders.cell('Pick-up date'));
      expect(
        pickup.getSemanticsData().validationResult,
        SemanticsValidationResult.invalid,
      );
      expect(
        pickup.getSemanticsData().hint,
        'Error: ${RentalRules.futurePickup}',
      );

      // Fixing each value clears its message as the traveler edits.
      await chooseTime(tester, 'Pick-up time', '22:00');
      expect(find.text(RentalRules.futurePickup), findsNothing);
      await chooseDate(tester, 'Drop-off date', '01/09/2027');
      expect(find.text(RentalRules.rentalLength), findsNothing);
      await search(tester);
      expect(cars.searches.single.toQuery()['pickupDate'], '2027-01-07');
    });

    testWidgets('a drop-off before pickup is refused', (tester) async {
      await pumpCars(tester);
      await chooseDate(tester, 'Drop-off date', '02/06/2027');
      await chooseTime(tester, 'Drop-off time', '09:00');
      await search(tester);
      expect(find.text(RentalRules.dropoffOrder), findsOneWidget);
      expect(cars.searches, isEmpty);
    });

    testWidgets('a one-way rental stays in the pickup country', (tester) async {
      await pumpCars(tester);
      expect(finders.cell('Drop-off · '), findsNothing);
      await tester.tap(find.text('Return to a different location'));
      await tester.pumpAndSettle();
      expect(finders.cell('Drop-off · YVR'), findsOneWidget);

      // Move pickup to another country: the old drop-off is no longer valid,
      // so it resets and the one-way switch turns off.
      await tester.tap(finders.cell('Pick-up · YYZ'));
      await tester.pumpAndSettle();
      expect(find.text('Pick-up location'), findsOneWidget);
      await tester.tap(find.text('New York JFK Airport'));
      await tester.pumpAndSettle();
      expect(finders.cell('Drop-off · '), findsNothing);
      expect(oneWaySwitch(tester).value, isFalse);
      expect(find.text(RentalRules.sameCountry), findsNothing);

      // Turning it back on starts from a counter in the new country, and
      // the picker offers only the other counters in that country.
      await tester.tap(find.text('Return to a different location'));
      await tester.pumpAndSettle();
      expect(finders.cell('Drop-off · YVR'), findsNothing);
      await tester.tap(finders.cell('Drop-off · '));
      await tester.pumpAndSettle();
      expect(find.text('Drop-off location'), findsOneWidget);
      expect(find.text('Vancouver International Airport'), findsNothing);
      expect(find.text('New York JFK Airport'), findsNothing);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump();
      expect(
        find.text('No matching rental counters. Try a city or airport code.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'mia');
      await tester.pump();
      await tester.tap(find.text('Miami International Airport'));
      await tester.pumpAndSettle();
      expect(find.text(RentalRules.sameCountry), findsNothing);

      await search(tester);
      final query = cars.searches.single.toQuery();
      expect(query['pickup'], 'JFK');
      expect(query['dropoff'], 'MIA');
      expect(find.text('JFK to MIA · 3 days'), findsOneWidget);
    });

    testWidgets('one-way is not offered from a single-counter country', (
      tester,
    ) async {
      await pumpCars(tester);
      await tester.tap(find.text('Return to a different location'));
      await tester.pumpAndSettle();
      await tester.tap(finders.cell('Pick-up · YYZ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Belize City Airport'));
      await tester.pumpAndSettle();
      expect(finders.cell('Drop-off · '), findsNothing);
      expect(
        find.text('One-way rentals are not offered from this location.'),
        findsOneWidget,
      );
      final toggle = tester.widget<Switch>(
        finders.toggle('Return to a different location'),
      );
      expect(toggle.onChanged, isNull);
      expect(toggle.value, isFalse);
    });

    testWidgets('a refused search shows the mapped message, not raw text', (
      tester,
    ) async {
      await pumpCars(
        tester,
        repository: FakeCarsRepository(
          (_) async => throw TravelFailure.fromResponse(400, {
            'error': {
              'code': 'OUTSIDE_COUNTER_HOURS',
              'message': 'internal detail',
            },
          }),
        ),
      );
      await search(tester);
      expect(
        find.text('Pick-up counters are open 07:00–23:00 local time.'),
        findsOneWidget,
      );
      expect(find.textContaining('internal detail'), findsNothing);
      expect(find.textContaining(RegExp(r'^\d+ cars?$')), findsNothing);
    });

    testWidgets('a trusted server rule message is shown as written', (
      tester,
    ) async {
      await pumpCars(
        tester,
        repository: FakeCarsRepository(
          (_) async => throw TravelFailure.fromResponse(400, {
            'error': {
              'code': 'INVALID_ROUTE',
              'message': 'Return the car in the same country as pickup.',
            },
          }),
        ),
      );
      await search(tester);
      expect(find.text(RentalRules.sameCountry), findsOneWidget);
    });
  });

  group('results', () {
    testWidgets('filters narrow the results and can be combined', (
      tester,
    ) async {
      await pumpCars(tester);
      await search(tester);

      await chooseFilter<String?>(tester, 'Any class', 'Minivan');
      expect(resultTitles(tester), [minivan.title]);
      expect(find.text('1 car'), findsOneWidget);
      await chooseFilter<String?>(tester, 'Minivan', 'Any class');

      // The chip may lie past the edge of its sideways row (decision 108).
      await tester.ensureVisible(finders.chip('Manual'));
      await tester.pumpAndSettle();
      await tester.tap(finders.chip('Manual'));
      await tester.pumpAndSettle();
      expect(resultTitles(tester), [manualCompact.title]);
      // Choosing Manual again means any transmission.
      await tester.tap(finders.chip('Manual'));
      await tester.pumpAndSettle();

      // The chip may lie past the edge of its sideways row (decision 108).
      await tester.ensureVisible(finders.chip('Free cancellation only'));
      await tester.pumpAndSettle();
      await tester.tap(finders.chip('Free cancellation only'));
      await tester.pumpAndSettle();
      expect(resultTitles(tester), isNot(contains(manualCompact.title)));
      expect(resultTitles(tester), hasLength(3));

      await chooseFilter<String?>(tester, 'Any company', 'Harbour Car Hire');
      expect(resultTitles(tester), [premium.title]);

      await chooseFilter<int?>(tester, 'Any seats', '7 or more');
      expect(resultTitles(tester), isEmpty);
      expect(
        find.text(
          'No cars match. Remove a filter or change the pick-up details.',
        ),
        findsOneWidget,
      );
      expect(find.text('0 cars'), findsOneWidget);
    });

    testWidgets('a filter kept across a new search that lacks its value', (
      tester,
    ) async {
      // Regression: the class dropdown was rebuilt from the new results only,
      // so a selected class missing from them broke the dropdown.
      var round = 0;
      await pumpCars(
        tester,
        repository: FakeCarsRepository(
          (_) async => round++ == 0 ? catalog : [economy, manualCompact],
        ),
      );
      await search(tester);
      await chooseFilter<String?>(tester, 'Any class', 'Minivan');
      expect(resultTitles(tester), [minivan.title]);

      await search(tester);
      expect(tester.takeException(), isNull);
      expect(resultTitles(tester), isEmpty);
      expect(
        find.text(
          'No cars match. Remove a filter or change the pick-up details.',
        ),
        findsOneWidget,
      );
      // The kept filter stays visible and can be cleared.
      await chooseFilter<String?>(tester, 'Minivan', 'Any class');
      expect(resultTitles(tester), [economy.title, manualCompact.title]);
    });

    testWidgets('sort orders by price either way', (tester) async {
      await pumpCars(tester);
      await search(tester);
      await chooseFilter<CarSort>(tester, 'Recommended', 'Lowest price');
      expect(resultTitles(tester), [
        manualCompact.title,
        economy.title,
        minivan.title,
        premium.title,
      ]);
      await chooseFilter<CarSort>(tester, 'Lowest price', 'Highest price');
      expect(resultTitles(tester), [
        premium.title,
        minivan.title,
        economy.title,
        manualCompact.title,
      ]);
    });

    testWidgets('a result reads as one button and opens the details', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpCars(tester);
      await search(tester);
      final card = find.bySemanticsLabel(RegExp('^Kia Rio or similar'));
      expect(card, findsOneWidget);
      final data = tester.getSemantics(card).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.label, contains('Free cancellation'));
      expect(data.label, contains('USD 132.21 total · 3 days'));

      await tester.tap(find.text(economy.title));
      await tester.pumpAndSettle();
      expect(find.text('Rental details'), findsOneWidget);
      semantics.dispose();
    });

    test('filters skip offers whose car details are malformed', () {
      final broken = carOfferWith(id: 'broken', details: const {'seats': 4});
      expect(const CarFilters().apply([broken, economy]), [economy]);
    });
  });

  group('accessibility', () {
    testWidgets('the form and results lay out at 200% text without overflow', (
      tester,
    ) async {
      await pumpCars(tester, textScale: 2, size: const Size(375, 6000));
      await search(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('4 cars'), findsOneWidget);
      // Back to the ticket on the page shown at 200% (the results and their
      // sheet open on the app's navigator, outside this page's text size).
      await carSearch.backToTicket(tester);
      // Paired controls stack instead of squeezing side by side.
      final date = tester.getTopLeft(finders.cell('Pick-up date'));
      final time = tester.getTopLeft(finders.cell('Pick-up time'));
      expect(time.dy, greaterThan(date.dy));
    });

    testWidgets('controls meet the 48dp target and labelling guidelines', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpCars(tester);
      await search(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('inline errors appear without motion when reduced', (
      tester,
    ) async {
      await pumpCars(tester, disableAnimations: true);
      await chooseDate(tester, 'Drop-off date', '02/06/2027');
      await chooseTime(tester, 'Drop-off time', '09:00');
      await tester.tap(find.text('Search cars'));
      await tester.pump();
      expect(find.text(RentalRules.dropoffOrder), findsOneWidget);
      final switchers = tester.widgetList<AnimatedSwitcher>(
        find.descendant(
          of: find.byType(FieldError),
          matching: find.byType(AnimatedSwitcher),
        ),
      );
      expect(switchers, isNotEmpty);
      expect(
        switchers.every((switcher) => switcher.duration == Duration.zero),
        isTrue,
      );
    });

    testWidgets('age bands carry spoken descriptions', (tester) async {
      await pumpCars(tester);
      await carSearch.openDriverAge(tester);
      expect(
        carSearch.ageDescription('Driver aged 70 or older'),
        findsOneWidget,
      );
      final chip = carSearch.ageChoice(tester, '25–69');
      expect(chip.selected, isTrue);
      expect(
        carSearch.ageDescription(RegExp('^Driver aged')),
        findsNWidgets(3),
      );
    });
  });
  group('counter changes', () {
    testWidgets('a pickup that becomes the drop-off resets the one-way', (
      tester,
    ) async {
      await pumpCars(tester);
      await tester.tap(find.text('Return to a different location'));
      await tester.pumpAndSettle();
      expect(finders.cell('Drop-off · YVR'), findsOneWidget);

      // Pick up where the car was going to be returned.
      await tester.tap(finders.cell('Pick-up · YYZ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vancouver International Airport'));
      await tester.pumpAndSettle();
      expect(finders.cell('Pick-up · YVR'), findsOneWidget);
      expect(finders.cell('Drop-off · '), findsNothing);
      expect(oneWaySwitch(tester).value, isFalse);

      await search(tester);
      final query = cars.searches.single.toQuery();
      expect(query['pickup'], 'YVR');
      expect(query.containsKey('dropoff'), isFalse);
    });

    testWidgets('a pickup in the same country keeps a valid drop-off', (
      tester,
    ) async {
      await pumpCars(tester);
      await tester.tap(find.text('Return to a different location'));
      await tester.pumpAndSettle();
      await tester.tap(finders.cell('Pick-up · YYZ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Calgary International Airport'));
      await tester.pumpAndSettle();
      expect(oneWaySwitch(tester).value, isTrue);
      expect(finders.cell('Drop-off · YVR'), findsOneWidget);

      await search(tester);
      final query = cars.searches.single.toQuery();
      expect(query['pickup'], 'YYC');
      expect(query['dropoff'], 'YVR');
    });
  });

  group('server errors', () {
    TravelFailure invalid(String field, String message) =>
        TravelFailure.fromResponse(400, {
          'error': {
            'code': 'INVALID_DATES',
            'message': message,
            'field': field,
          },
        });

    for (final (field, label) in const [
      ('dropoffDate', 'Drop-off date'),
      ('endDate', 'Drop-off date'),
      ('pickupDate', 'Pick-up date'),
      ('startDate', 'Pick-up date'),
    ]) {
      testWidgets('$field is shown under the ${label.toLowerCase()}', (
        tester,
      ) async {
        await pumpCars(
          tester,
          repository: FakeCarsRepository(
            (_) async =>
                throw invalid(field, 'Choose a rental of 1 to 30 days.'),
          ),
        );
        await search(tester);
        expect(
          dateControl(tester, label).error,
          'Choose a rental of 1 to 30 days.',
        );
        // Under the input only: no page notice, and never the field name.
        expect(find.text('Choose a rental of 1 to 30 days.'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(FieldError),
            matching: find.text('Choose a rental of 1 to 30 days.'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining(field), findsNothing);
        final other = label == 'Pick-up date'
            ? 'Drop-off date'
            : 'Pick-up date';
        expect(dateControl(tester, other).error, isNull);
        // Editing the date re-checks it on the device and clears the
        // server message once the local rules pass.
        await chooseTime(
          tester,
          label == 'Pick-up date' ? 'Pick-up time' : 'Drop-off time',
          '11:00',
        );
        expect(dateControl(tester, label).error, isNull);
      });
    }

    testWidgets('a field this form does not show stays a page notice', (
      tester,
    ) async {
      await pumpCars(
        tester,
        repository: FakeCarsRepository(
          (_) async => throw TravelFailure.fromResponse(400, {
            'error': {
              'code': 'INVALID_ROUTE',
              'message': 'Choose a supported pickup location.',
              'field': 'pickup',
            },
          }),
        ),
      );
      await search(tester);
      expect(find.text('Choose a supported pick-up location.'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(FieldError),
          matching: find.text('Choose a supported pick-up location.'),
        ),
        findsNothing,
      );
      expect(dateControl(tester, 'Pick-up date').error, isNull);
    });

    testWidgets('Retry-After holds the search with a visible countdown', (
      tester,
    ) async {
      var calls = 0;
      await pumpCars(
        tester,
        repository: FakeCarsRepository((_) async {
          if (calls++ == 0) {
            throw TravelFailure.fromResponse(429, {
              'error': {'code': 'RATE_LIMITED', 'message': 'Slow down.'},
            }, retryAfter: '3');
          }
          return catalog;
        }),
      );
      await search(tester);
      expect(finders.keptText('Try again in 3 seconds.'), findsOneWidget);
      expect(searchEnabled(tester), isFalse);
      // A tap during the wait sends nothing.
      await tester.tap(find.text('Search cars'));
      await tester.pump();
      expect(cars.searches, hasLength(1));

      await tester.pump(const Duration(seconds: 1));
      expect(finders.keptText('Try again in 2 seconds.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('Try again in'), findsNothing);
      expect(searchEnabled(tester), isTrue);

      await search(tester);
      expect(cars.searches, hasLength(2));
      expect(find.text('4 cars'), findsOneWidget);
    });

    testWidgets('a 429 without Retry-After can be retried at once', (
      tester,
    ) async {
      await pumpCars(
        tester,
        repository: FakeCarsRepository(
          (_) async => throw TravelFailure.fromResponse(429, null),
        ),
      );
      await search(tester);
      expect(
        find.text('Too many attempts. Wait a few minutes, then try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('Try again in'), findsNothing);
      expect(searchEnabled(tester), isTrue);
    });
  });

  group('pagination', () {
    FakeCarsRepository twoPages({Object? secondPageError}) =>
        FakeCarsRepository(null, (request, cursor) async {
          if (cursor == null) {
            return OfferPage(
              items: [economy, manualCompact],
              nextCursor: 'synthetic-page-2',
            );
          }
          if (secondPageError != null) throw secondPageError;
          // The repeated economy offer must not be listed twice.
          return OfferPage(
            items: [economy, minivan, premium],
            nextCursor: null,
          );
        });

    testWidgets('Show more follows nextCursor for the same search', (
      tester,
    ) async {
      await pumpCars(tester, repository: twoPages());
      await search(tester);
      expect(find.text('2 cars'), findsOneWidget);
      expect(resultTitles(tester), [economy.title, manualCompact.title]);

      await tester.tap(find.text('Show more cars'));
      await tester.pumpAndSettle();
      expect(cars.cursors, [null, 'synthetic-page-2']);
      expect(
        cars.searches[1].toQuery(),
        cars.searches[0].toQuery(),
        reason: 'the next page continues the same search',
      );
      expect(find.text('4 cars'), findsOneWidget);
      expect(resultTitles(tester), [
        economy.title,
        manualCompact.title,
        minivan.title,
        premium.title,
      ]);
      expect(find.text('Show more cars'), findsNothing);
    });

    testWidgets('filters apply to every loaded page', (tester) async {
      await pumpCars(tester, repository: twoPages());
      await search(tester);
      await chooseFilter<String?>(tester, 'Any company', 'Harbour Car Hire');
      expect(resultTitles(tester), [manualCompact.title]);
      await tester.tap(find.text('Show more cars'));
      await tester.pumpAndSettle();
      expect(resultTitles(tester), [manualCompact.title, premium.title]);
    });

    testWidgets('a single page shows no Show more control', (tester) async {
      await pumpCars(tester);
      await search(tester);
      expect(find.text('4 cars'), findsOneWidget);
      expect(find.text('Show more cars'), findsNothing);
      expect(cars.cursors, [null]);
    });

    testWidgets('a failed next page keeps the results and waits Retry-After', (
      tester,
    ) async {
      await pumpCars(
        tester,
        repository: twoPages(
          secondPageError: TravelFailure.fromResponse(503, {
            'error': {'code': 'SERVICE_BUSY', 'message': 'busy'},
          }, retryAfter: '2'),
        ),
      );
      await search(tester);
      await tester.tap(find.text('Show more cars'));
      await tester.pump();
      await tester.pump();
      expect(find.text('2 cars'), findsOneWidget);
      expect(
        find.text('The service is busy. Wait a moment, then try again.'),
        findsOneWidget,
      );
      final more = tester.widget<OutlinedButton>(
        finders.action('Show more cars', kind: finders.ActionKind.secondary),
      );
      expect(more.onPressed, isNull);
      // The Search button is paused too, and shows why right beside it.
      final searchButton = find.ancestor(
        of: find.text('Search cars'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      );
      await carSearch.openTicket(tester, settle: false);
      expect(tester.widget<ButtonStyleButton>(searchButton).onPressed, isNull);
      await carSearch.closeTicket(tester, settle: false);
      final quiet = find.byKey(const ValueKey('retry-wait-quiet'));
      final announced = find.byKey(const ValueKey('retry-wait'));
      expect(quiet, findsOneWidget);
      expect(announced, findsOneWidget);
      expect(
        find.descendant(
          of: quiet,
          matching: find.text('Try again in 2 seconds.'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(quiet).dy,
        lessThan(tester.getTopLeft(find.text('2 cars')).dy),
        reason: 'the reason sits next to the Search button, above results',
      );
      expect(
        tester.getTopLeft(announced).dy,
        greaterThan(tester.getTopLeft(find.text('Show more cars')).dy),
      );
      // Only one copy is a live region, so the wait is announced once.
      final semantics = tester.ensureSemantics();
      final liveRegions = find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            (w.properties.liveRegion ?? false) &&
            w.properties.label == retryWaitLabel,
      );
      expect(liveRegions, findsOneWidget);
      expect(
        find.descendant(of: announced, matching: liveRegions),
        findsOneWidget,
      );
      semantics.dispose();
      await tester.pump(const Duration(seconds: 2));
      expect(quiet, findsNothing);
      expect(announced, findsNothing);
      expect(
        tester
            .widget<OutlinedButton>(
              finders.action(
                'Show more cars',
                kind: finders.ActionKind.secondary,
              ),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('a new search drops a late page of the previous one', (
      tester,
    ) async {
      final late = Completer<OfferPage>();
      var round = 0;
      await pumpCars(
        tester,
        repository: FakeCarsRepository(null, (request, cursor) {
          if (cursor != null) return late.future;
          return Future.value(
            round++ == 0
                ? OfferPage(items: [economy], nextCursor: 'synthetic-page-2')
                : OfferPage(items: [minivan], nextCursor: null),
          );
        }),
      );
      await search(tester);
      await tester.tap(find.text('Show more cars'));
      await tester.pump();
      expect(find.bySemanticsLabel('Loading more cars'), findsOneWidget);
      await search(tester);
      late.complete(OfferPage(items: [premium], nextCursor: null));
      await tester.pumpAndSettle();
      expect(resultTitles(tester), [minivan.title]);
    });
  });
}
