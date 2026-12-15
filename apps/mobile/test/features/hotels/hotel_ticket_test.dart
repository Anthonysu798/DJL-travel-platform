// The hotel search ticket and its pickers (docs/design/mobile.md 6.4 and
// 6.5): filled, empty with the Lemon dot, invalid, locked while a search
// runs, a failed search's notice, Retry-After; the destination sheet, the
// stay dates calendar and the guests stepper.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/hotel_search_driver.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/fixtures.dart';
import '../../support/icons.dart';

const _tooLong = 'Enter a destination of up to 100 characters.';

Future<FakeHotelsRepository> _pump(
  WidgetTester tester, {
  FakeHotelsRepository? hotels,
  double textScale = 1,
  RecentSearches? recents,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(402, 1600);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final repository = hotels ?? FakeHotelsRepository();
  final base = testServices(await testSession(), hotels: repository);
  final services = AppServices(
    session: base.session,
    hotels: base.hotels,
    flights: base.flights,
    cars: base.cars,
    checkout: base.checkout,
    trips: base.trips,
    account: base.account,
    clock: base.clock,
    recentSearches: recents,
  );
  await tester.pumpWidget(
    TestApp(
      services: services,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: HotelsPage(repository: repository, clock: services.clock),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

TicketCell _cell(WidgetTester tester, String text) =>
    tester.widget<TicketCell>(cell(text));

void main() {
  group('the ticket', () {
    testWidgets('empty: the Lemon dot marks Destination; filled: it goes', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester);
      expect(find.text('Find a stay'), findsOneWidget);
      final destination = _cell(tester, 'Destination');
      expect(destination.next, isTrue);
      expect(destination.value, isNull);
      expect(destination.placeholder, 'City, area or property name');
      // Today's spoken wording: "<label> · <value>".
      expect(
        tester.getSemantics(cell('Check-in')).label,
        'Check-in · Sat, Feb 6, 2027',
      );
      expect(
        tester.getSemantics(cell('Check-out')).label,
        'Check-out · Mon, Feb 8, 2027',
      );
      expect(tester.getSemantics(cell('Guests')).label, 'Guests · 1 guest');
      expect(find.text('2 nights'), findsOneWidget);

      await hotelSearch.enterDestination(tester, 'Belize');
      expect(_cell(tester, 'Destination').next, isFalse);
      expect(_cell(tester, 'Destination').value, 'Belize');
      semantics.dispose();
    });

    testWidgets('locked while a search runs: the cells open nothing and the '
        'action shows its progress', (tester) async {
      final answer = Completer<List<Offer>>();
      final hotels = await _pump(
        tester,
        hotels: FakeHotelsRepository((_) => answer.future),
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      await tester.tap(find.text('Search hotels'));
      await tester.pump();
      expect(find.text('Searching hotels'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(action('Searching hotels')).onPressed,
        isNull,
      );
      expect(
        tester.widget<SearchTicket>(find.byType(SearchTicket)).locked,
        isTrue,
      );
      await tester.tap(hotelSearch.destinationCell, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(hotelSearch.destination, findsNothing);
      expect(hotels.searches, hasLength(1));
      answer.complete(const []);
      await tester.pumpAndSettle();
    });

    testWidgets('a lost connection is a Warning notice under the ticket; a '
        'server error is an Error notice', (tester) async {
      var problem = const TravelFailure('offline', uncertain: true) as Object;
      await _pump(
        tester,
        hotels: FakeHotelsRepository((_) async => throw problem),
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
      var notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
      expect(
        notice.message,
        'Connection interrupted. Check your connection and try again.',
      );
      expect(notice.tone, DjlTone.warning);
      expect(notice.icon, same(TravelIcons.offline));

      problem = TravelFailure.fromResponse(500, {
        'error': {'code': 'INTERNAL', 'message': 'x'},
      });
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
      notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
      expect(notice.tone, DjlTone.error);
      expect(notice.icon, isNull);
    });

    testWidgets('Retry-After: "Too many attempts." under the ticket, Search '
        'held with the countdown under it', (tester) async {
      await _pump(
        tester,
        hotels: FakeHotelsRepository(
          (_) async => throw TravelFailure.fromResponse(429, {
            'error': {'code': 'RATE_LIMITED', 'message': 'x'},
          }, retryAfter: '2'),
        ),
      );
      await hotelSearch.enterDestination(tester, 'Belize');
      await tester.tap(find.text('Search hotels'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Too many attempts.'), findsOneWidget);
      expect(keptText('Try again in 2 seconds.'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(action('Search hotels')).onPressed,
        isNull,
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('Try again in'), findsNothing);
      expect(
        tester.widget<FilledButton>(action('Search hotels')).onPressed,
        isNotNull,
      );
    });

    testWidgets('at 130% text the dates and the stub stack, and Search '
        'fills the stub', (tester) async {
      await _pump(tester, textScale: 1.3);
      final checkIn = tester.getTopLeft(cell('Check-in'));
      final checkOut = tester.getTopLeft(cell('Check-out'));
      expect(checkOut.dy, greaterThan(checkIn.dy));
      expect(checkOut.dx, checkIn.dx);
      expect(
        tester.getTopLeft(action('Search hotels')).dy,
        greaterThan(tester.getBottomLeft(cell('Guests')).dy),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('at 200% text nothing overflows', (tester) async {
      await _pump(tester, textScale: 2);
      await hotelSearch.enterDestination(tester, 'Belize');
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('the destination picker', () {
    testWidgets('refuses a long destination in place; Close leaves the '
        'ticket as it was; Done keeps what is typed', (tester) async {
      await _pump(tester);
      await hotelSearch.openDestination(tester);
      expect(find.text('City, area or property name'), findsWidgets);
      await tester.enterText(hotelSearch.destination, 'B' * 101);
      await tester.pump();
      expect(find.text(_tooLong), findsOneWidget);
      await tester.enterText(hotelSearch.destination, 'Bel​ize');
      await tester.pump();
      expect(
        find.text('Remove hidden characters from the destination.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(_cell(tester, 'Destination').value, isNull);

      await hotelSearch.openDestination(tester);
      await tester.enterText(hotelSearch.destination, 'Lisbon');
      await tester.pump();
      // The clear control empties the field and keeps it focused.
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();
      expect(
        tester.widget<TextField>(hotelSearch.destination).controller!.text,
        isEmpty,
      );
      await tester.enterText(hotelSearch.destination, 'Lisbon');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(_cell(tester, 'Destination').value, 'Lisbon');
    });

    testWidgets('lists the hotel recent searches, each removable', (
      tester,
    ) async {
      final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
      await _pump(tester, recents: recents);
      await recents.add(
        RecentSearch(
          vertical: 'hotel',
          place: 'Halifax',
          start: DateTime(2027, 3, 1),
          end: DateTime(2027, 3, 4),
          party: 2,
        ),
      );
      await recents.add(
        RecentSearch(
          vertical: 'flight',
          place: 'YYZ-BZE',
          start: DateTime(2027, 3, 1),
        ),
      );
      await hotelSearch.openDestination(tester);
      expect(find.text('Continue your search'), findsOneWidget);
      expect(keptText('Mon, Mar 1 – Thu, Mar 4 · 2 guests'), findsOneWidget);
      // Flights are not hotel destinations.
      expect(find.text('YYZ to BZE'), findsNothing);
      // Typing filters the list on the device.
      await tester.enterText(hotelSearch.destination, 'zzz');
      await tester.pump();
      expect(find.text('Continue your search'), findsNothing);
      await tester.enterText(hotelSearch.destination, 'hal');
      await tester.pump();
      await tester.tap(find.byTooltip('Remove Halifax from recent searches'));
      await tester.pumpAndSettle();
      expect(find.text('Continue your search'), findsNothing);
      expect([for (final entry in recents.entries) entry.place], ['YYZ-BZE']);
    });
  });

  group('the stay dates picker', () {
    testWidgets('from Check-in: a new check-in, then the check-out, with the '
        'summary and the nights on Done', (tester) async {
      final hotels = await _pump(tester);
      await tester.tap(cell('Check-in'));
      await tester.pumpAndSettle();
      expect(keptText('Sat, Feb 6 – Mon, Feb 8 · 2 nights'), findsOneWidget);
      await hotelSearch.tapDay(tester, DateTime(2027, 2, 12));
      // The check-out before the new check-in is cleared: Done waits.
      expect(
        tester.widget<FilledButton>(find.byKey(datesDoneKey)).onPressed,
        isNull,
      );
      await hotelSearch.tapDay(tester, DateTime(2027, 2, 15));
      expect(keptText('Fri, Feb 12 – Mon, Feb 15 · 3 nights'), findsOneWidget);
      expect(find.text('Done · 3 nights'), findsOneWidget);
      await tester.tap(find.byKey(datesDoneKey));
      await tester.pumpAndSettle();
      expect(_cell(tester, 'Check-in').value, 'Fri, Feb 12');
      expect(_cell(tester, 'Check-out').value, 'Mon, Feb 15');
      expect(find.text('3 nights'), findsOneWidget);
      expect(hotels.searches, isEmpty);
    });

    testWidgets('over 30 nights keeps the selection and says so above Done; '
        'the header chooses the end being set', (tester) async {
      await _pump(tester);
      await tester.tap(cell('Check-out'));
      await tester.pumpAndSettle();
      await hotelSearch.tapDay(tester, DateTime(2027, 3, 9));
      expect(find.text('Choose a stay of 1 to 30 nights.'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(datesDoneKey)).onPressed,
        isNotNull,
      );
      // Back to the check-in end, a day before the check-out: a new
      // check-in, and the stay is short again.
      await tester.tap(find.bySemanticsLabel(RegExp('^Check-in, ')));
      await tester.pump();
      await hotelSearch.tapDay(tester, DateTime(2027, 3, 1));
      await tester.pumpAndSettle();
      expect(find.text('Choose a stay of 1 to 30 nights.'), findsNothing);
      expect(keptText('Mon, Mar 1 – Tue, Mar 9 · 8 nights'), findsOneWidget);
      // A day before today is struck and does nothing.
      await hotelSearch.tapDay(tester, DateTime(2027, 1, 6));
      expect(keptText('Mon, Mar 1 – Tue, Mar 9 · 8 nights'), findsOneWidget);
      // Close leaves the ticket as it was.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(_cell(tester, 'Check-in').value, 'Sat, Feb 6');
    });
  });

  group('sheet chrome (F1d, PM decision 87)', () {
    testWidgets('the dates sheet is titled "Dates": one header that names '
        'the route, read before the stay\'s ends', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester);
      await tester.tap(cell('Check-in'));
      await tester.pumpAndSettle();
      final title = find.text(datesSheetTitle);
      expect(datesSheetTitle, 'Dates');
      expect(title, findsOneWidget);
      expect(
        tester.getSemantics(title),
        containsSemantics(isHeader: true, namesRoute: true),
      );
      expect(
        tester.getTopLeft(title).dy,
        lessThan(
          tester.getTopLeft(find.bySemanticsLabel(RegExp('^Check-in, '))).dy,
        ),
      );
      // Close still leaves the ticket as it was.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text(datesSheetTitle), findsNothing);
      semantics.dispose();
    });

    testWidgets('the guests sheet is sized to its content and keeps the '
        'count as its heading', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester);
      await tester.tap(cell('Guests'));
      await tester.pumpAndSettle();
      final sheet = tester.getRect(find.byType(BottomSheet));
      // Well short of the large detent (94% of the 1600 pt screen).
      expect(sheet.height, lessThan(1600 * .5));
      expect(
        tester.getSemantics(
          find
              .descendant(
                of: find.byType(BottomSheet),
                matching: find.text('1 guest'),
              )
              .first,
        ),
        containsSemantics(isHeader: true, namesRoute: true),
      );
      await tester.tap(find.byKey(guestsDoneKey));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      semantics.dispose();
    });

    testWidgets('denied: the destination sheet adds no title of its own; '
        'its field\'s label names it, so "Destination" is not read twice', (
      tester,
    ) async {
      await _pump(tester);
      await hotelSearch.openDestination(tester);
      // The picker presents as the airport and counter pickers do (PM
      // decision 94): its sheet is the page its Done sits on.
      final sheet = find
          .ancestor(
            of: find.byKey(destinationDoneKey),
            matching: find.byType(Scaffold),
          )
          .first;
      expect(
        find.descendant(of: sheet, matching: find.text('Destination')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text(datesSheetTitle)),
        findsNothing,
      );
      // The large detent: the field, the lists and Done fill the sheet.
      expect(tester.getRect(sheet).height, greaterThan(1600 * .9));
    });
  });

  group('the guests picker', () {
    testWidgets('one stepper from 1 to 9; the title tracks the count', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester);
      await tester.tap(cell('Guests'));
      await tester.pumpAndSettle();
      final stepper = find.byType(DjlStepper);
      expect(tester.widget<DjlStepper>(stepper).value, 1);
      expect(
        tester.getSemantics(stepper),
        containsSemantics(label: 'Guests', value: '1 guest'),
      );
      Finder button(TravelIconData icon) => find
          .ancestor(
            of: find.descendant(of: stepper, matching: findTravelIcon(icon)),
            matching: find.byType(GestureDetector),
          )
          .first;
      for (var i = 0; i < 10; i++) {
        await tester.tap(button(TravelIcons.plus));
        await tester.pump();
      }
      expect(tester.widget<DjlStepper>(stepper).value, 9);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('9 guests'),
        ),
        findsWidgets,
      );
      await tester.tap(button(TravelIcons.minus));
      await tester.pump();
      await tester.tap(find.byKey(guestsDoneKey));
      await tester.pumpAndSettle();
      expect(_cell(tester, 'Guests').value, '8 guests');
      semantics.dispose();
    });
  });

  test('labels', () {
    expect(guestsLabel(1), '1 guest');
    expect(guestsLabel(4), '4 guests');
    expect(nightsLabel(1), '1 night');
    expect(daysBetween(DateTime(2027, 3, 13), DateTime(2027, 3, 15)), 2);
    const place = DestinationSuggestion(
      city: 'Toronto',
      region: 'Ontario, Canada',
      stays: 1,
    );
    expect(place.detail, 'Ontario, Canada · 1 stay');
    expect(place.matches(' ont'), isTrue);
    expect(place.matches('Paris'), isFalse);
    expect(stayTotal(hotelOffer), hotelOffer.totalMinor);
  });

  test('restore fills the ticket and keeps what it lacks', () {
    final search = HotelSearchController(repository: FakeHotelsRepository());
    addTearDown(search.dispose);
    final checkIn = search.checkIn;
    search.restore(destination: 'Halifax', checkIn: DateTime(2027, 4, 2));
    expect(search.destination.text, 'Halifax');
    expect(search.checkIn, checkIn);
    search.restore(
      destination: 'Halifax',
      checkIn: DateTime(2027, 4, 2),
      checkOut: DateTime(2027, 4, 5),
      guests: 40,
    );
    expect(search.nights, 3);
    expect(search.guests, HotelSearchController.maxGuests);
    search.setGuests(0);
    expect(search.guests, HotelSearchController.minGuests);
  });
}
