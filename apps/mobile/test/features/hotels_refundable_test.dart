import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/hotels/data/hotels_repository.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/ui/ticket.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/hotel_search_driver.dart';
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart' as finders;
import '../support/fixtures.dart';

/// PM decision 21: hotels "Refundable only" uses the server filter
/// (refundable=true), exactly like flights and the web. The app applies no
/// tier rule of its own, and focus stays on the chip during the new search.

const _deadline = '2027-02-05T15:00:00.000Z';

Offer _stay(String id, Map<String, dynamic>? status) => Offer.fromJson({
  ...hotelOffer.toJson(),
  'id': id,
  'title': 'Synthetic Stay $id',
  'details': {...hotelOffer.details, 'cancellation': ?status},
});

void main() {
  group('HotelSearch.toQuery', () {
    HotelSearch search({bool refundable = false}) => HotelSearch(
      destination: ' Belize ',
      checkIn: DateTime(2027, 2, 6),
      checkOut: DateTime(2027, 2, 8),
      guests: 2,
      refundable: refundable,
    );

    test('sends refundable=true only when asked', () {
      expect(search().toQuery().containsKey('refundable'), isFalse);
      expect(search(refundable: true).toQuery(), {
        'destination': 'Belize',
        'startDate': '2027-02-06',
        'endDate': '2027-02-08',
        'guests': '2',
        'refundable': 'true',
      });
    });

    test('the API repository puts it on the hotels request', () async {
      final transport = FakeTransport()
        ..on(
          'GET',
          '/v1/hotels',
          (_) => {'items': <Object>[], 'nextCursor': null},
        );
      final repository = ApiHotelsRepository(
        TravelApi(
          origin: Uri.parse('http://127.0.0.1:4300'),
          transport: transport.call,
        ),
      );
      await repository.search(search(refundable: true));
      await repository.search(search());
      expect(
        transport.requests.first.uri.queryParameters['refundable'],
        'true',
      );
      expect(
        transport.requests.last.uri.queryParameters.containsKey('refundable'),
        isFalse,
      );
    });
  });

  group('hotels page', () {
    late FakeHotelsRepository hotels;

    Future<void> pump(WidgetTester tester, {DateTime? now}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 2400);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      hotels = FakeHotelsRepository(
        (search) async => [
          _stay('free', {
            'tier': 'free',
            'feeMinor': 0,
            'deadlineAt': _deadline,
          }),
          if (!search.refundable)
            _stay('late', {
              'tier': 'late',
              'feeMinor': 2500,
              'deadlineAt': '2027-02-06T21:00:00.000Z',
            }),
        ],
      );
      final today = now ?? DateTime(2027, 1, 7, 9);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession(), hotels: hotels),
          home: Scaffold(
            body: HotelsPage(repository: hotels, clock: () => today),
          ),
        ),
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
    }

    final chip = finders.chip('Refundable only');

    testWidgets('Refundable only searches again with refundable=true and '
        'shows what the server kept', (tester) async {
      await pump(tester);
      expect(hotels.searches.single.refundable, isFalse);
      expect(find.text('2 stays'), findsOneWidget);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(hotels.searches, hasLength(2));
      expect(hotels.searches.last.toQuery()['refundable'], 'true');
      // The same destination, dates and guests as the first search.
      expect(
        hotels.searches.last.toQuery()..remove('refundable'),
        hotels.searches.first.toQuery(),
      );
      expect(find.text('1 stay'), findsOneWidget);
      expect(find.text('Synthetic Stay free'), findsOneWidget);
      expect(find.text('Synthetic Stay late'), findsNothing);
      expect(tester.widget<FilterChip>(chip).selected, isTrue);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(hotels.searches, hasLength(3));
      expect(hotels.searches.last.refundable, isFalse);
      expect(find.text('2 stays'), findsOneWidget);
    });

    testWidgets('no client tier filter: a stay the server keeps is shown, '
        'even one whose tier ended since it was read', (tester) async {
      // The device clock is past the free deadline: the old client filter
      // (refundableNow) would have dropped this stay.
      await pump(tester, now: DateTime.parse(_deadline).toLocal());
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(hotels.searches.last.refundable, isTrue);
      expect(find.text('1 stay'), findsOneWidget);
      expect(find.text('Synthetic Stay free'), findsOneWidget);
    });

    testWidgets('focus stays on the chip during the new search and the count '
        'is announced politely', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      // The chip has keyboard or switch-access focus when it is toggled.
      final node = Focus.of(tester.element(find.text('Refundable only')));
      node.requestFocus();
      await tester.pump();
      expect(node.hasPrimaryFocus, isTrue);
      final element = tester.element(chip);
      final semanticsId = tester.getSemantics(chip).id;

      final waiting = Completer<List<Offer>>();
      hotels.handler = (_) => waiting.future;
      await tester.tap(chip);
      await tester.pump();
      // Searching: the chip is the same element and node, still focused
      // (a disabled chip would give focus up) and selected.
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(tester.element(chip), same(element));
      expect(tester.getSemantics(chip).id, semanticsId);
      expect(node.hasPrimaryFocus, isTrue);
      expect(tester.widget<FilterChip>(chip).selected, isTrue);
      // A second toggle while that search runs is ignored: one search, and
      // the chip keeps its state.
      await tester.tap(chip);
      await tester.pump();
      expect(hotels.searches, hasLength(2));
      expect(tester.widget<FilterChip>(chip).selected, isTrue);
      expect(node.hasPrimaryFocus, isTrue);

      waiting.complete([
        _stay('free', {'tier': 'free', 'feeMinor': 0, 'deadlineAt': _deadline}),
      ]);
      await tester.pumpAndSettle();
      expect(node.hasPrimaryFocus, isTrue);
      expect(tester.element(chip), same(element));
      expect(hotels.searches.last.refundable, isTrue);
      // The count sits in a live region (polite: read without moving focus).
      expect(
        tester.getSemantics(find.text('1 stay')),
        containsSemantics(isLiveRegion: true),
      );
      semantics.dispose();
    });

    testWidgets('a plain search still moves focus off the form', (
      tester,
    ) async {
      await pump(tester);
      await hotelSearch.backToTicket(tester);
      final field = finders.cell('Destination');
      FocusNode focusOf() => tester.widget<TicketCell>(field).focusNode!;
      focusOf().requestFocus();
      await tester.pump();
      expect(focusOf().hasPrimaryFocus, isTrue);
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
      await hotelSearch.backToTicket(tester);
      expect(hotels.searches.last.refundable, isFalse);
      expect(focusOf().hasFocus, isFalse);
    });
  });
}
