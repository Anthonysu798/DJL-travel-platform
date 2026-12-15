import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/cancellation.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/flights/data/flights_repository.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart' as finders;
import '../support/fixtures.dart';

/// PM decision 17: flights get "Refundable only" (refundable=true, the same
/// server filter as the web) and the mobile copy matches the web: an ended
/// fee tier reads "The cancellation deadline passed at (time)." and the receipt
/// action reads "Refresh status".

const _deadline = '2027-02-05T15:00:00.000Z';

Offer _flight(String id, Map<String, dynamic>? status) => Offer.fromJson({
  ...flightOffer.toJson(),
  'id': id,
  'title': 'Synthetic Air $id',
  'details': {...flightOffer.details, 'cancellation': ?status},
});

void main() {
  group('FlightSearch.toQuery', () {
    final search = FlightSearch(
      origin: 'YYZ',
      destination: 'BZE',
      depart: DateTime(2027, 2, 7),
      passengers: 1,
    );

    test('sends refundable=true only when asked', () {
      expect(search.toQuery().containsKey('refundable'), isFalse);
      final refundable = FlightSearch(
        origin: 'YYZ',
        destination: 'BZE',
        depart: DateTime(2027, 2, 7),
        passengers: 1,
        refundable: true,
      );
      expect(refundable.toQuery()['refundable'], 'true');
    });

    test('the API repository puts it on the flights request', () async {
      final transport = FakeTransport()
        ..on(
          'GET',
          '/v1/flights',
          (_) => {'items': <Object>[], 'nextCursor': null},
        );
      final repository = ApiFlightsRepository(
        TravelApi(
          origin: Uri.parse('http://127.0.0.1:4300'),
          transport: transport.call,
        ),
      );
      await repository.search(
        FlightSearch(
          origin: 'YYZ',
          destination: 'BZE',
          depart: DateTime(2027, 2, 7),
          passengers: 1,
          refundable: true,
        ),
      );
      expect(
        transport.requests.single.uri.queryParameters['refundable'],
        'true',
      );
    });
  });

  group('flights page', () {
    late FakeFlightsRepository flights;

    Future<void> pump(WidgetTester tester, {DateTime? now}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 2400);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      flights = FakeFlightsRepository(
        (search) async => [
          _flight('free', {
            'tier': 'free',
            'feeMinor': 0,
            'deadlineAt': _deadline,
          }),
          _flight('late', {
            'tier': 'late',
            'feeMinor': 5000,
            'deadlineAt': '2027-02-07T13:10:00.000Z',
          }),
        ],
      );
      final today = now ?? DateTime(2027, 1, 7, 9);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession(), flights: flights),
          home: Scaffold(
            body: FlightsPage(repository: flights, clock: () => today),
          ),
        ),
      );
      await tester.tap(find.text('Search flights'));
      await tester.pumpAndSettle();
    }

    testWidgets('Refundable only searches again with refundable=true', (
      tester,
    ) async {
      await pump(tester);
      expect(flights.searches.single.refundable, isFalse);
      expect(find.text('2 fares'), findsOneWidget);

      await tester.tap(finders.chip('Refundable only'));
      await tester.pumpAndSettle();
      expect(flights.searches, hasLength(2));
      expect(flights.searches.last.refundable, isTrue);
      expect(flights.searches.last.toQuery()['refundable'], 'true');
      // The late tier is not refundable now, the same rule as the server.
      expect(find.text('Synthetic Air free'), findsOneWidget);
      expect(find.text('Synthetic Air late'), findsNothing);
      final chip = tester.widget<FilterChip>(finders.chip('Refundable only'));
      expect(chip.selected, isTrue);

      await tester.tap(finders.chip('Refundable only'));
      await tester.pumpAndSettle();
      expect(flights.searches, hasLength(3));
      expect(flights.searches.last.refundable, isFalse);
      expect(find.text('2 fares'), findsOneWidget);
    });

    testWidgets('the toggled chip stays in place while it searches again', (
      tester,
    ) async {
      // Review regression: the filters used to leave the tree during the
      // new search, so a screen reader lost focus on the chip it toggled.
      final semantics = tester.ensureSemantics();
      await pump(tester);
      final waiting = Completer<List<Offer>>();
      flights.handler = (_) => waiting.future;
      final chip = finders.chip('Refundable only');
      final before = tester.getSemantics(chip).id;
      final element = tester.element(chip);

      await tester.tap(chip);
      await tester.pump();
      expect(flights.searches.last.refundable, isTrue);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(chip, findsOneWidget);
      expect(tester.element(chip), same(element));
      expect(tester.getSemantics(chip).id, before);
      final searching = tester.widget<FilterChip>(chip);
      expect(searching.selected, isTrue);
      // The chip stays enabled (PM decision 25), but a second toggle while
      // that search runs is ignored: one search, and the chip keeps its state.
      expect(searching.onSelected, isNotNull);
      await tester.tap(chip);
      await tester.pump();
      expect(flights.searches, hasLength(2));
      expect(tester.widget<FilterChip>(chip).selected, isTrue);

      waiting.complete([
        _flight('free', {
          'tier': 'free',
          'feeMinor': 0,
          'deadlineAt': _deadline,
        }),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('1 fare'), findsOneWidget);
      expect(tester.widget<FilterChip>(chip).onSelected, isNotNull);
      semantics.dispose();
    });

    testWidgets('focus stays on the chip during the new search and the count '
        'is announced politely (PM decision 25)', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      final chip = finders.chip('Refundable only');
      // The chip has keyboard or switch-access focus when it is toggled.
      final node = Focus.of(tester.element(find.text('Refundable only')));
      node.requestFocus();
      await tester.pump();
      expect(node.hasPrimaryFocus, isTrue);
      final element = tester.element(chip);
      final semanticsId = tester.getSemantics(chip).id;

      final waiting = Completer<List<Offer>>();
      flights.handler = (_) => waiting.future;
      await tester.tap(chip);
      await tester.pump();
      // Searching: the same element and node, still enabled, focused (a
      // disabled chip would give focus up) and selected.
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(tester.element(chip), same(element));
      expect(tester.getSemantics(chip).id, semanticsId);
      expect(
        tester.getSemantics(chip),
        containsSemantics(isEnabled: true, isFocused: true, isSelected: true),
      );
      expect(node.hasPrimaryFocus, isTrue);
      expect(tester.widget<FilterChip>(chip).selected, isTrue);

      // A second finders.toggle (keyboard activation this time) is ignored.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(flights.searches, hasLength(2));
      expect(tester.widget<FilterChip>(chip).selected, isTrue);
      expect(node.hasPrimaryFocus, isTrue);

      waiting.complete([
        _flight('free', {
          'tier': 'free',
          'feeMinor': 0,
          'deadlineAt': _deadline,
        }),
      ]);
      await tester.pumpAndSettle();
      expect(node.hasPrimaryFocus, isTrue);
      expect(tester.element(chip), same(element));
      expect(flights.searches.last.refundable, isTrue);
      // The count sits in a polite live region, read without moving focus.
      expect(
        tester.getSemantics(find.text('1 fare')),
        containsSemantics(isLiveRegion: true),
      );

      // Once that search has answered, the chip toggles again from the
      // keyboard and the filter semantics are unchanged (server filter plus
      // the app-clock check).
      flights.handler = (_) async => [
        _flight('free', {
          'tier': 'free',
          'feeMinor': 0,
          'deadlineAt': _deadline,
        }),
        _flight('late', {
          'tier': 'late',
          'feeMinor': 5000,
          'deadlineAt': '2027-02-07T13:10:00.000Z',
        }),
      ];
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(flights.searches, hasLength(3));
      expect(flights.searches.last.refundable, isFalse);
      expect(tester.widget<FilterChip>(chip).selected, isFalse);
      expect(node.hasPrimaryFocus, isTrue);
      expect(find.text('2 fares'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a fare whose tier ended since the search is not kept', (
      tester,
    ) async {
      await pump(tester, now: DateTime.parse(_deadline).toLocal());
      await tester.tap(finders.chip('Refundable only'));
      await tester.pumpAndSettle();
      expect(find.text('Synthetic Air free'), findsNothing);
      expect(
        find.text(
          'No flights match. Remove a filter or choose different dates and airports.',
        ),
        findsOneWidget,
      );
    });
  });

  group('copy aligned with the web', () {
    test('an ended fee tier names the passed deadline', () {
      expect(
        cancellationEndedSentence(
          const CancellationStatus(tier: 'fee', feeMinor: 2500),
          'Fri, Feb 5, 2027 · 15:00 (Belize time)',
        ),
        'The cancellation deadline passed at Fri, Feb 5, 2027 · 15:00 (Belize time). Get a fresh quote to see the current terms.',
      );
      expect(
        cancellationEndedSentence(
          const CancellationStatus(tier: 'free'),
          'Fri, Feb 5, 2027 · 10:00 (Toronto time)',
          hint: refreshStatusHint,
        ),
        'Free cancellation ended at Fri, Feb 5, 2027 · 10:00 (Toronto time). Refresh status to see the current terms.',
      );
      expect(freeCancellationEnded, 'Free cancellation has ended');
    });

    testWidgets('the receipt action reads "Refresh status"', (tester) async {
      final trips = FakeTripsRepository();
      final session = await testSession(signedInAs: 'traveler_A');
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, trips: trips),
          home: ReceiptPage(
            session: session,
            repository: trips,
            initial: trip(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.ancestor(
          of: find.text('Refresh status'),
          matching: find.byWidgetPredicate((widget) => widget is TextButton),
        ),
        findsOneWidget,
      );
      expect(find.text('Refresh trip'), findsNothing);
      await tester.tap(find.text('Refresh status'));
      await tester.pumpAndSettle();
      expect(trips.gets, hasLength(2));
    });

    for (final (width, scale) in [(390.0, 2.0), (320.0, 1.0), (390.0, 1.0)]) {
      testWidgets('"Refresh status" fits at ${width.toInt()} px and '
          '${(scale * 100).toInt()}% text', (tester) async {
        // Review regression: in the app bar the labelled action overflowed
        // by 33 px at 390 px and 200% text and squeezed the title to 0 px.
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final trips = FakeTripsRepository();
        final session = await testSession(signedInAs: 'traveler_A');
        await tester.pumpWidget(
          TestApp(
            services: testServices(session, trips: trips),
            home: ReceiptPage(
              session: session,
              repository: trips,
              initial: trip(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final button = tester.getRect(
          find.ancestor(
            of: find.text('Refresh status'),
            matching: find.byWidgetPredicate((widget) => widget is TextButton),
          ),
        );
        expect(button.left, greaterThanOrEqualTo(0));
        expect(button.right, lessThanOrEqualTo(width));
        expect(tester.getSize(find.text('Trip receipt')).width, greaterThan(0));
        await tester.tap(find.text('Refresh status'));
        await tester.pumpAndSettle();
        expect(trips.gets, hasLength(2));
      });
    }
  });
}
