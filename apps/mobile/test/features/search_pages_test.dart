import 'dart:ui' show SemanticsValidationResult;

import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SemanticsData;
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/hotel_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart' as finders;
import '../support/fixtures.dart';

void main() {
  // Tall enough that results and errors render without scrolling.
  Future<void> pumpPage(
    WidgetTester tester,
    Widget page, {
    required AppServices services,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Scaffold(body: page),
      ),
    );
  }

  Finder control(String label) => finders.cell(label);

  BorderSide? outline(WidgetTester tester, String label) {
    final box = tester.widget<AnimatedContainer>(
      find
          .descendant(
            of: control(label),
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    final side = ((box.decoration! as BoxDecoration).border! as Border).top;
    return side.color.a == 0 ? null : side;
  }

  SemanticsData semanticsOf(WidgetTester tester, String label) =>
      tester.getSemantics(control(label)).getSemanticsData();

  const errorOutline = BorderSide(color: DjlColor.error, width: 1.5);

  Future<void> chooseDate(WidgetTester tester, String control, DateTime day) =>
      control == 'Check-in'
      ? hotelSearch.chooseDates(tester, checkIn: day)
      : hotelSearch.chooseDates(tester, checkOut: day);

  group('HotelsPage', () {
    testWidgets('an empty destination shows an inline error and takes focus', (
      tester,
    ) async {
      final hotels = FakeHotelsRepository();
      final services = testServices(await testSession(), hotels: hotels);
      await pumpPage(
        tester,
        HotelsPage(repository: hotels, clock: services.clock),
        services: services,
      );

      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a destination.'), findsOneWidget);
      expect(hotels.searches, isEmpty);
      final field = tester.widget<TicketCell>(finders.cell('Destination'));
      expect(field.focusNode!.hasFocus, isTrue);

      await hotelSearch.enterDestination(tester, 'Belize');
      await tester.pumpAndSettle();
      expect(find.text('Enter a destination.'), findsNothing);
    });

    // PM decision 50: the API's refusal of a long destination, shown on the
    // field before any search is sent.
    testWidgets('a destination over 100 characters shows the API sentence '
        'inline, takes focus and sends nothing', (tester) async {
      const tooLong = 'Enter a destination of up to 100 characters.';
      final hotels = FakeHotelsRepository();
      final services = testServices(await testSession(), hotels: hotels);
      await pumpPage(
        tester,
        HotelsPage(repository: hotels, clock: services.clock),
        services: services,
      );
      final destination = finders.cell('Destination');

      await hotelSearch.enterDestination(tester, 'B' * 101);
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
      expect(find.text(tooLong), findsOneWidget);
      expect(hotels.searches, isEmpty);
      expect(
        tester.widget<TicketCell>(destination).focusNode!.hasFocus,
        isTrue,
      );
      // Shown as the field's own error, under it.
      expect(
        find.descendant(
          of: find.byType(SearchTicket),
          matching: find.text(tooLong),
        ),
        findsOneWidget,
      );

      // Shortening it to 100 characters clears the message as it is typed,
      // and the search sends it.
      await hotelSearch.enterDestination(tester, '  ${'B' * 100}  ');
      await tester.pumpAndSettle();
      expect(find.text(tooLong), findsNothing);
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
      expect(hotels.searches.single.toQuery()['destination'], 'B' * 100);
      expect(find.text('1 stay'), findsOneWidget);

      // Made too long again after results are listed, the "Refundable only"
      // chip sends nothing and stays off (decision 21's refused fields).
      await hotelSearch.openTicket(tester);
      await hotelSearch.enterDestination(tester, 'B' * 101);
      await hotelSearch.closeTicket(tester);
      await tester.tap(find.text('Refundable only'));
      await tester.pumpAndSettle();
      expect(hotels.searches, hasLength(1));
      await hotelSearch.openTicket(tester);
      expect(find.text(tooLong), findsOneWidget);
      expect(
        tester.widget<FilterChip>(finders.chip('Refundable only')).selected,
        isFalse,
      );
      expect(find.text('1 stay'), findsOneWidget);
    });

    testWidgets('search uses clock-based dates and lists results', (
      tester,
    ) async {
      final hotels = FakeHotelsRepository();
      final services = testServices(await testSession(), hotels: hotels);
      await pumpPage(
        tester,
        HotelsPage(repository: hotels, clock: services.clock),
        services: services,
      );
      await hotelSearch.enterDestination(tester, ' Belize City ');
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();

      final query = hotels.searches.single.toQuery();
      expect(query['destination'], 'Belize City');
      expect(query['startDate'], '2027-02-06');
      expect(query['endDate'], '2027-02-08');
      expect(find.text('1 stay'), findsOneWidget);
      expect(find.text(hotelOffer.title), findsOneWidget);

      await tester.tap(find.text(hotelOffer.title));
      await tester.pumpAndSettle();
      expect(find.text('Hotel details'), findsOneWidget);
      expect(find.text('Review final quote'), findsOneWidget);
    });

    testWidgets('a failed search shows the mapped message, not raw text', (
      tester,
    ) async {
      final hotels = FakeHotelsRepository(
        (_) => throw const TravelFailure('offline', uncertain: true),
      );
      final services = testServices(await testSession(), hotels: hotels);
      await pumpPage(
        tester,
        HotelsPage(repository: hotels, clock: services.clock),
        services: services,
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Connection interrupted. Check your connection and try again.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the refundable filter asks the server, which drops offers '
        'without cancel', (tester) async {
      final nonRefundable = hotelOfferWith(
        id: 'mock-nonrefundable',
        title: 'Synthetic Final Sale',
        capabilities: const ['book'],
      );
      // The fake stands in for the server's refundable=true filter.
      final hotels = FakeHotelsRepository(
        (search) async =>
            search.refundable ? [hotelOffer] : [hotelOffer, nonRefundable],
      );
      final services = testServices(await testSession(), hotels: hotels);
      await pumpPage(
        tester,
        HotelsPage(repository: hotels, clock: services.clock),
        services: services,
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
      expect(find.text('2 stays'), findsOneWidget);
      await tester.tap(find.text('Refundable only'));
      await tester.pumpAndSettle();
      expect(hotels.searches.last.refundable, isTrue);
      expect(find.text('1 stay'), findsOneWidget);
      expect(find.text('Synthetic Final Sale'), findsNothing);
    });

    testWidgets('a stay longer than 30 nights shows an inline error', (
      tester,
    ) async {
      final hotels = FakeHotelsRepository();
      final services = testServices(await testSession(), hotels: hotels);
      await pumpPage(
        tester,
        HotelsPage(repository: hotels, clock: services.clock),
        services: services,
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      // Check-in defaults to 2027-02-06; choose check-out 31 nights later.
      await hotelSearch.chooseDates(tester, checkOut: DateTime(2027, 3, 9));
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();

      expect(find.text('Choose a stay of 1 to 30 nights.'), findsOneWidget);
      expect(hotels.searches, isEmpty);
    });

    testWidgets('a check-in that became past overnight is refused inline', (
      tester,
    ) async {
      var now = DateTime(2027, 1, 7, 9);
      final hotels = FakeHotelsRepository();
      final services = testServices(await testSession(), hotels: hotels);
      await pumpPage(
        tester,
        HotelsPage(repository: hotels, clock: () => now),
        services: services,
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      // The default check-in (30 days ahead) is now in the past.
      now = DateTime(2027, 3, 1, 9);
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();

      expect(
        find.text('Choose a check-in date from today onward.'),
        findsOneWidget,
      );
      expect(hotels.searches, isEmpty);
    });

    testWidgets(
      'a date error outlines both date controls and is read on each of them',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final hotels = FakeHotelsRepository();
        final services = testServices(await testSession(), hotels: hotels);
        await pumpPage(
          tester,
          HotelsPage(repository: hotels, clock: services.clock),
          services: services,
        );
        await hotelSearch.enterDestination(tester, 'Belize');
        // Valid dates: the themed outline and no error in semantics.
        for (final label in ['Check-in', 'Check-out']) {
          expect(outline(tester, label), isNull, reason: label);
          final data = semanticsOf(tester, label);
          expect(data.hint, isEmpty, reason: label);
          expect(data.validationResult, SemanticsValidationResult.none);
        }

        // Check-in defaults to 2027-02-06; 31 nights is too long.
        await chooseDate(tester, 'Check-out', DateTime(2027, 3, 9));
        await tester.tap(find.text('Search hotels'));
        await tester.pumpAndSettle();

        const message = 'Choose a stay of 1 to 30 nights.';
        expect(find.text(message), findsOneWidget);
        expect(hotels.searches, isEmpty);
        for (final label in ['Check-in', 'Check-out']) {
          expect(outline(tester, label), errorOutline, reason: label);
          final data = semanticsOf(tester, label);
          expect(data.hint, 'Error: $message', reason: label);
          expect(
            data.validationResult,
            SemanticsValidationResult.invalid,
            reason: label,
          );
          // Still announced as the same button with its own label.
          expect(data.flagsCollection.isButton, isTrue, reason: label);
          expect(data.label, contains(label));
        }
        // Showing the error kept focus on the first date control.
        expect(
          tester.widget<TicketCell>(control('Check-in')).focusNode!.hasFocus,
          isTrue,
        );

        // Fixing the dates clears the outline and the semantics together.
        await chooseDate(tester, 'Check-out', DateTime(2027, 2, 10));
        expect(find.text(message), findsNothing);
        for (final label in ['Check-in', 'Check-out']) {
          expect(outline(tester, label), isNull, reason: label);
          final data = semanticsOf(tester, label);
          expect(data.hint, isEmpty, reason: label);
          expect(data.validationResult, SemanticsValidationResult.none);
        }
        semantics.dispose();
      },
    );
  });
}
