// R3: PM decisions 91 to 97 and the three small defects of the round, each
// with its allowed and denied outcome (docs/design/mobile.md 6.7 to 6.11,
// 7.2, PRD v11_decisions 91 to 97).
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/features/account/presentation/widgets/form_sheet_route.dart';
import 'package:djl_travel/features/cars/data/cars_repository.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_details.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/features/flights/presentation/pages/fare_details_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/shared/widgets/filter_refresh.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/hotel_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import 'cars/car_catalog.dart';
import 'trips/trip_fixtures.dart';

void _view(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

/// A plain host for one component at [scale] text in [width] points.
Widget _host(Widget child, {double scale = 1, double width = 402}) =>
    MaterialApp(
      theme: travelAppTheme(platform: TargetPlatform.iOS),
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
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

/// The Toronto deadline of the free stay below, ten minutes after [_before].
const _deadline = '2027-02-05T20:00:00.000Z';
final _before = DateTime.parse(
  _deadline,
).subtract(const Duration(minutes: 10)).toLocal();

Offer _stay({Map<String, dynamic> details = const {}}) => Offer.fromJson({
  ...hotelOffer.toJson(),
  'title': 'The Harbourfront',
  'subtitle': 'Toronto, Ontario, Canada',
  'details': {
    ...hotelOffer.details,
    'room': 'Lake View King',
    'guests': 1,
    'timeZone': 'America/Toronto',
    'localCheckInTime': '15:00',
    'localCheckOutTime': '11:00',
    'cancellationDeadline': '2027-02-05T15:00:00',
    'cancellationTimeZone': 'America/Toronto',
    'cancellationDeadlineAt': _deadline,
    'cancellation': {'tier': 'free', 'feeMinor': 0, 'deadlineAt': _deadline},
    ...details,
  },
});

Future<void> _pumpPage(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(402, 2600),
  double scale = 1,
  DateTime? today,
  TargetPlatform? platform,
}) async {
  _view(tester, size);
  await tester.pumpWidget(
    TestApp(
      services: testServices(await testSession(), today: today),
      platform: platform,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: page,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The line index of the character at [offset] in [finder]'s paragraph (a
/// `Text` that carries its own semantics label wraps its paragraph).
int _lineOf(WidgetTester tester, Finder finder, int offset) {
  final rich = find.descendant(
    of: finder,
    matching: find.byType(RichText),
    matchRoot: true,
  );
  final paragraph = tester.renderObject<RenderParagraph>(rich.first);
  final box = paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: offset, extentOffset: offset + 1),
      )
      .first;
  return (box.top / paragraph.preferredLineHeight).floor();
}

Color? _color(WidgetTester tester, Finder text) =>
    tester.widget<Text>(text).style?.color;

void main() {
  group('91: the stay panel is a route line with the times set large', () {
    testWidgets('allowed: side by side while it fits, times over short '
        'dates, the nights on the line, each sentence spoken', (tester) async {
      // Plain widget tests set every glyph a full em wide: a wide window is
      // where the two ends and the capsule fit side by side.
      await _pumpPage(
        tester,
        hotelOfferDetails(_stay()),
        size: const Size(800, 2600),
      );
      final panel = find.byType(HotelStayPanel);
      expect(
        find.descendant(of: panel, matching: find.byType(DatedRoute)),
        findsOneWidget,
      );
      final checkIn = find.descendant(of: panel, matching: find.text('15:00'));
      final checkOut = find.descendant(of: panel, matching: find.text('11:00'));
      expect(
        tester.widget<Text>(checkIn).style?.fontSize,
        DjlType.compactSize(30),
      );
      expect(
        tester.getCenter(checkIn).dy,
        moreOrLessEquals(tester.getCenter(checkOut).dy),
      );
      expect(
        tester.getTopLeft(checkOut).dx,
        greaterThan(tester.getTopRight(checkIn).dx),
      );
      // The short dates sit under the times.
      expect(
        tester.getTopLeft(find.text('Sat, Feb 6')).dy,
        greaterThan(tester.getBottomLeft(checkIn).dy),
      );
      expect(find.text('Mon, Feb 8'), findsOneWidget);
      // The nights ride the route line between the ends.
      expect(
        find.descendant(of: panel, matching: find.byType(RouteLine)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(RouteLine),
          matching: find.text('2 nights'),
        ),
        findsOneWidget,
      );
      // The exact sentences are the ends' spoken labels.
      expect(spoken('Sat, Feb 6, 2027 · 15:00'), findsOneWidget);
      expect(spoken('Mon, Feb 8, 2027 · 11:00'), findsOneWidget);
      // ...and are no longer drawn as one line.
      expect(find.text('Sat, Feb 6, 2027 · 15:00'), findsNothing);
    });

    testWidgets('allowed: at 200% the ends stack with the nights between '
        'them, read as the same sentence', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpPage(tester, hotelOfferDetails(_stay()), scale: 2);
      expect(tester.takeException(), isNull);
      final panel = find.byType(HotelStayPanel);
      final checkIn = find.descendant(of: panel, matching: find.text('15:00'));
      final checkOut = find.descendant(of: panel, matching: find.text('11:00'));
      expect(
        tester.getTopLeft(checkOut).dy,
        greaterThan(tester.getBottomLeft(checkIn).dy),
      );
      expect(
        find.descendant(of: panel, matching: find.byType(RouteLine)),
        findsNothing,
      );
      expect(
        find.bySemanticsLabel(
          'Check-in Sat, Feb 6, 2027 15:00, Check-out Mon, Feb 8, 2027 11:00, '
          '2 nights',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('allowed: at 130% the ends stay side by side while they fit, '
        'as the comp shows; they stack only when they do not', (tester) async {
      await _pumpPage(
        tester,
        hotelOfferDetails(_stay()),
        size: const Size(1000, 2600),
        scale: 1.3,
      );
      final panel = find.byType(HotelStayPanel);
      final checkIn = find.descendant(of: panel, matching: find.text('15:00'));
      final checkOut = find.descendant(of: panel, matching: find.text('11:00'));
      expect(
        tester.getCenter(checkIn).dy,
        moreOrLessEquals(tester.getCenter(checkOut).dy),
      );
    });

    testWidgets('denied: without local times the ends show their dates, '
        'never an invented time', (tester) async {
      await _pumpPage(
        tester,
        hotelOfferDetails(
          _stay(details: {'localCheckInTime': null, 'localCheckOutTime': null}),
        ),
        size: const Size(900, 2600),
      );
      final panel = find.byType(HotelStayPanel);
      expect(
        find.descendant(of: panel, matching: find.text('15:00')),
        findsNothing,
      );
      expect(
        find.descendant(of: panel, matching: find.text('Sat, Feb 6')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: panel, matching: find.text('2027')),
        findsWidgets,
      );
      expect(spoken('Sat, Feb 6, 2027'), findsOneWidget);
    });
  });

  group('92: the binding total with its caption', () {
    LedgerTotal pageTotal(WidgetTester tester) => tester.widget<LedgerTotal>(
      find.descendant(
        of: find.byKey(OfferDetails.pageBodyKey),
        matching: find.byType(LedgerTotal),
      ),
    );

    testWidgets('allowed: a stay ends its money with the large total and '
        '"2 nights · 1 guest", in the page and in the price details sheet', (
      tester,
    ) async {
      await _pumpPage(tester, hotelOfferDetails(_stay()));
      final total = pageTotal(tester);
      expect(total.label, 'Stay total');
      expect(total.amount, 'USD 316.00');
      expect(total.caption, '2 nights · 1 guest');
      expect(keptText('2 nights · 1 guest'), findsOneWidget);
      await tester.tap(keptText('2 nights · Feb 6 – 8'));
      await tester.pumpAndSettle();
      final sheet = tester.widget<LedgerTotal>(
        find.descendant(
          of: find.byType(PriceDetailsSheet),
          matching: find.byType(LedgerTotal),
        ),
      );
      expect(sheet.caption, '2 nights · 1 guest');
    });

    testWidgets('allowed: a fare reads "One way · 1 passenger" and a rental '
        '"3 days" under their totals (PM decision 98)', (tester) async {
      await _pumpPage(tester, const FareDetailsPage(offer: flightOffer));
      expect(pageTotal(tester).label, 'Trip total');
      expect(pageTotal(tester).caption, 'One way · 1 passenger');
      await _pumpPage(tester, CarOfferDetails(offer: carOffer));
      expect(pageTotal(tester).label, 'Rental total');
      // PM decision 98: the rental length only under "Rental total".
      expect(pageTotal(tester).caption, '3 days');
      expect(pageTotal(tester).caption, carTotalCaption(carOffer));
      // Denied: the label is never repeated in its caption; the price stub
      // keeps "Rental total · 3 days".
      expect(pageTotal(tester).caption, isNot(contains('Rental total')));
      expect(
        tester.widget<PriceStub>(priceStub()).caption,
        carPriceStubCaption(carOffer),
      );
      await tester.tap(
        find.descendant(
          of: priceStub(),
          matching: keptText(carPriceStubCaption(carOffer)!),
        ),
      );
      await tester.pumpAndSettle();
      final sheet = tester.widget<LedgerTotal>(
        find.descendant(
          of: find.byType(PriceDetailsSheet),
          matching: find.byType(LedgerTotal),
        ),
      );
      expect(sheet.label, 'Rental total');
      expect(sheet.caption, '3 days');
    });

    test('denied: details that carry neither dates nor party give no '
        'caption, and the default kind view has none', () {
      expect(
        hotelTotalCaption(
          Offer.fromJson({
            ...hotelOffer.toJson(),
            'details': <String, dynamic>{},
          }),
        ),
        isNull,
      );
      expect(
        hotelTotalCaption(
          Offer.fromJson({
            ...hotelOffer.toJson(),
            'details': {'guests': 3},
          }),
        ),
        '3 guests',
      );
      expect(const CarKindView().totalCaption(unknownKindOffer), isNull);
    });

    testWidgets('allowed: a deadline passing while the page is open swaps '
        'its sentence with no movement of the page', (tester) async {
      _view(tester, const Size(402, 2600));
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession(), today: _before),
          home: hotelOfferDetails(_stay()),
        ),
      );
      await tester.pump();
      final price = tester.getTopLeft(find.text('Price details')).dy;
      final timeline = tester.getTopLeft(find.byType(CancellationTimeline)).dy;
      expect(find.text(hotelOffer.terms), findsOneWidget);
      await tester.pump(const Duration(minutes: 10));
      // Swapped: the terms hide and the step reads the ended sentence.
      expect(find.text(hotelOffer.terms), findsNothing);
      expect(find.textContaining('Free cancellation ended at'), findsOneWidget);
      // Nothing after the section moved.
      expect(tester.getTopLeft(find.text('Price details')).dy, price);
      // The timeline moved up by the terms only, inside the held room.
      expect(
        tester.getTopLeft(find.byType(CancellationTimeline)).dy,
        lessThan(timeline),
      );
    });

    testWidgets('denied: a page opened after the deadline holds no room '
        'for terms it never showed', (tester) async {
      _view(tester, const Size(402, 2600));
      await tester.pumpWidget(
        TestApp(
          services: testServices(
            await testSession(),
            today: _before.add(const Duration(minutes: 20)),
          ),
          home: hotelOfferDetails(_stay()),
        ),
      );
      await tester.pump();
      final section = tester.getRect(
        find.ancestor(
          of: find.byType(CancellationTimeline),
          matching: find.byType(HoldRoom),
        ),
      );
      expect(
        section.height,
        moreOrLessEquals(
          tester.getSize(find.byType(CancellationTimeline)).height,
        ),
      );
    });

    testWidgets('HoldRoom keeps its room once held, follows its child while '
        'free, and measures again at a new width', (tester) async {
      Widget box(double height, {required bool hold, double width = 200}) =>
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: HoldRoom(
                  hold: hold,
                  child: SizedBox(height: height),
                ),
              ),
            ),
          );
      Size size() => tester.getSize(find.byType(HoldRoom));
      await tester.pumpWidget(box(100, hold: false));
      expect(size().height, 100);
      // Denied: free, the box follows its child down.
      await tester.pumpWidget(box(60, hold: false));
      expect(size().height, 60);
      // Allowed: held, it keeps its room and still grows.
      await tester.pumpWidget(box(30, hold: true));
      expect(size().height, 60);
      await tester.pumpWidget(box(90, hold: true));
      expect(size().height, 90);
      // A new width measures the room again.
      await tester.pumpWidget(box(30, hold: true, width: 300));
      expect(size().height, 30);
    });
  });

  group('93: units kept together', () {
    test('allowed: units, dates, ranges and routes are bound; lines break at '
        'the separators', () {
      expect(
        keepUnitsTogether('Round trip · 1 passenger'),
        'Round\u00A0trip\u00A0· 1\u00A0passenger',
      );
      expect(
        keepUnitsTogether('2 nights · Jan 8 – 10'),
        '2\u00A0nights\u00A0· Jan\u00A08\u00A0–\u2060\u00A010',
      );
      expect(
        keepUnitsTogether('Jan 31 – Feb 1 · 1 guest'),
        'Jan\u00A031\u00A0–\u2060\u00A0Feb\u00A01\u00A0· 1\u00A0guest',
      );
      expect(keepUnitsTogether('YYZ → BZE'), 'YYZ\u00A0→\u00A0BZE');
      expect(
        keepUnitsTogether('3 days · USD 39.00 a day'),
        '3\u00A0days\u00A0· USD\u00A039.00\u00A0a\u00A0day',
      );
      for (final text in [
        'Round trip · 1 passenger',
        '2 nights · Jan 8 – 10',
        'Sat, Feb 6 – Mon, Feb 8 · 3 guests',
        'Fri, Jan 8, 10:00 → Mon, Jan 11, 10:00',
        'Toronto · Lake View King',
      ]) {
        expect(plainText(keepUnitsTogether(text)), text);
      }
    });

    test('denied: a long range, a pick-up to drop-off line and long free '
        'text may still wrap, so no word is ever cut', () {
      expect(
        keepUnitsTogether('Sat, Feb 6 – Mon, Feb 8'),
        'Sat,\u00A0Feb\u00A06\u00A0– Mon,\u00A0Feb\u00A08',
      );
      expect(
        keepUnitsTogether('Fri, Jan 8, 10:00 → Mon, Jan 11, 10:00'),
        'Fri,\u00A0Jan\u00A08, 10:00\u00A0→ Mon,\u00A0Jan\u00A011, 10:00',
      );
      expect(
        keepUnitsTogether('Toronto Pearson Airport'),
        'Toronto Pearson Airport',
      );
      expect(keepUnitsTogether('Toronto'), 'Toronto');
    });

    testWidgets('allowed: a stub caption that wraps breaks at its dot, never '
        'inside "1 passenger"', (tester) async {
      // 13 pt glyphs a full em wide: 18 characters fit, so "Round trip · 1"
      // would fit on the first line if the unit could split.
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 13 * 18,
              child: Text(
                keepUnitsTogether('Round trip · 1 passenger'),
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ),
        ),
      );
      final text = keptText('Round trip · 1 passenger');
      // "1" and "passenger" share a line; "Round trip ·" is the line above.
      expect(_lineOf(tester, text, 13), _lineOf(tester, text, 15));
      expect(_lineOf(tester, text, 13), greaterThan(_lineOf(tester, text, 0)));
      expect(_lineOf(tester, text, 11), _lineOf(tester, text, 0));
    });

    testWidgets('denied: the plain string, given the same width, splits the '
        'unit', (tester) async {
      await tester.pumpWidget(
        _host(
          const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 13 * 18,
              child: Text(
                'Round trip · 1 passenger',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ),
        ),
      );
      final text = find.text('Round trip · 1 passenger');
      expect(_lineOf(tester, text, 13), isNot(_lineOf(tester, text, 15)));
    });

    testWidgets('allowed: the price stub, the search stub, the card and trip '
        'stub lines draw their words kept together', (tester) async {
      await tester.pumpWidget(
        _host(
          Column(
            children: [
              PriceStub(
                lead: 'USD 438.50',
                caption: 'Round trip · 1 passenger',
                action: 'Review final quote',
                inFlow: true,
                onAction: () {},
                onOpen: () {},
              ),
              const SearchStub(
                title: 'YYZ → BZE',
                subtitle: 'Sat, Jan 9 · 1 passenger',
              ),
              const TripStubCard(
                title: 'Maple Air',
                status: SizedBox(),
                semanticLabel: 'Trip',
                detail: 'Depart 08:15 · Nonstop · Economy',
                meta: 'Toronto · Lake View King',
                total: 'USD 438.50',
              ),
              const StayStubCard(
                name: 'The Harbourfront',
                place: 'Toronto',
                roomLine: 'Lake View King',
                stubLabel: 'Stay total · 2 nights',
                unitLine: 'USD 243.00 a night',
                total: 'USD 486.00',
                semanticLabel: 'Stay',
              ),
            ],
          ),
          width: 420,
        ),
      );
      for (final line in [
        'Round trip · 1 passenger',
        'Sat, Jan 9 · 1 passenger',
        'Depart 08:15 · Nonstop · Economy',
        'Toronto · Lake View King',
        'Stay total · 2 nights',
        'USD 243.00 a night',
      ]) {
        expect(
          tester.widget<Text>(keptText(line)).data,
          // PM decision 124: beside their totals the trip stub's meta
          // (150 pt) is narrower here than "Lake View King" bound whole, so its
          // word spaces stay places to break (no word is cut) and only the
          // units stay bound, each dot held to the word before it. The stay
          // card's price row gives its label the full width, so it binds whole.
          switch (line) {
            'Toronto · Lake View King' => 'Toronto\u00A0· Lake View King',
            _ => keepUnitsTogether(line),
          },
          reason: line,
        );
      }
      // The route line draws its arrow as the glyph (PM decision 107), so
      // it is found as routeText; its units are kept together as before.
      expect(
        tester.widget<RouteText>(routeText('YYZ → BZE')).text,
        keepUnitsTogether('YYZ → BZE'),
        reason: 'YYZ → BZE',
      );
    });

    Widget stub({double scale = 1, double width = 1000, bool wait = true}) =>
        _host(
          PriceStub(
            lead: 'USD 1.00',
            caption: '2 nights',
            action: 'Pay',
            inFlow: true,
            onAction: () {},
            onOpen: () {},
            footnote: wait
                ? const WaitLine(
                    'Try again in 5 seconds.',
                    color: DjlColor.onInkQuiet,
                  )
                : null,
          ),
          scale: scale,
          width: width,
        );

    testWidgets('allowed: a side-by-side stub keeps its layout during a '
        'Retry-After wait, the wait under the capsule in Secondary', (
      tester,
    ) async {
      _view(tester, const Size(1200, 2000));
      await tester.pumpWidget(stub(wait: false));
      final payTop = tester.getTopLeft(find.text('Pay')).dy;
      final captionBottom = tester.getBottomLeft(keptText('2 nights')).dy;
      expect(payTop, lessThan(captionBottom));
      await tester.pumpWidget(stub());
      // Still side by side: the vertical perforation and the same rows.
      expect(
        tester.widget<Perforation>(find.byType(Perforation)).vertical,
        isTrue,
      );
      expect(tester.getTopLeft(find.text('Pay')).dy, payTop);
      final wait = find.text('Try again in 5 seconds.');
      // Under the 76 pt capsule, on the page.
      final capsuleBottom =
          tester.getTopLeft(find.byType(PriceStub)).dy + PriceStub.height;
      expect(tester.getTopLeft(wait).dy, greaterThan(capsuleBottom));
      final t = DjlType.of(tester.element(wait));
      expect(_color(tester, wait), t.secondary);
    });

    testWidgets('denied: a stacked stub shows the wait under its action, in '
        'the quiet tone on Ink', (tester) async {
      _view(tester, const Size(1200, 2400));
      await tester.pumpWidget(stub(scale: 1.3));
      expect(
        tester.widget<Perforation>(find.byType(Perforation)).vertical,
        isFalse,
      );
      final wait = find.text('Try again in 5 seconds.');
      expect(
        tester.getTopLeft(wait).dy,
        greaterThan(tester.getBottomLeft(find.text('Pay')).dy),
      );
      expect(_color(tester, wait), DjlColor.onInkQuiet);
    });

    testWidgets('allowed: the search stub keeps "1 guest" whole at 200%; '
        'denied: it still reads the plain sentence', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          const SearchStub(
            title: 'Toronto',
            subtitle: 'Sat, Feb 6 – Mon, Feb 8 · 1 guest',
          ),
          scale: 2,
          width: 360,
        ),
      );
      final line = keptText('Sat, Feb 6 – Mon, Feb 8 · 1 guest');
      final text = tester.widget<Text>(line).data!;
      final guest = text.indexOf('guest');
      expect(_lineOf(tester, line, guest - 2), _lineOf(tester, line, guest));
      expect(
        find.bySemanticsLabel(
          'Edit search: Toronto, Sat, Feb 6 – Mon, Feb 8 · 1 guest',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });

  group('94: the destination picker presents as the other pickers', () {
    testWidgets('allowed on iOS: the sheet with its grabber and Cancel, no '
        'title; Cancel keeps the ticket', (tester) async {
      _view(tester, const Size(402, 1600));
      final services = testServices(await testSession());
      await tester.pumpWidget(
        TestApp(
          services: services,
          platform: TargetPlatform.iOS,
          home: Scaffold(
            body: HotelsPage(
              repository: services.hotels,
              clock: services.clock,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await hotelSearch.openDestination(tester);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(DjlGrabber), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
      expect(find.byTooltip('Close'), findsNothing);
      final route = ModalRoute.of(
        tester.element(find.byKey(destinationDoneKey)),
      );
      expect(route, isA<DjlFormSheetRoute<void>>());
      expect((route! as DjlFormSheetRoute<void>).presentsSheet, isTrue);
      // No title of its own: the field's label is its first words.
      expect(
        find.descendant(
          of: find.byType(DjlNavBar),
          matching: find.byType(Text),
        ),
        findsOneWidget, // "Cancel" only
      );
      await tester.enterText(hotelSearch.destination, 'Lisbon');
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.byKey(destinationDoneKey), findsNothing);
      expect(tester.widget<TicketCell>(cell('Destination')).value, isNull);
    });

    testWidgets('allowed on Android: the full-screen dialog with Close; '
        'denied: no grabber and no Cancel', (tester) async {
      _view(tester, const Size(402, 1600));
      final services = testServices(await testSession());
      await tester.pumpWidget(
        TestApp(
          services: services,
          platform: TargetPlatform.android,
          home: Scaffold(
            body: HotelsPage(
              repository: services.hotels,
              clock: services.clock,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await hotelSearch.openDestination(tester);
      final route = ModalRoute.of(
        tester.element(find.byKey(destinationDoneKey)),
      );
      expect((route! as PageRoute<void>).fullscreenDialog, isTrue);
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byType(DjlGrabber), findsNothing);
      expect(find.widgetWithText(TextButton, 'Cancel'), findsNothing);
      expect(
        tester.getSize(find.byType(DjlNavBar)).width,
        402,
        reason: 'full screen',
      );
    });
  });

  group('95: closing places kept whole, read as the exact sentence', () {
    const sentence =
        'USD 25.00 fee until Thu, Jan 7, 2027 · 15:00 (Toronto time)';

    testWidgets('allowed: the tier line draws "(Toronto time)" bound and '
        'reads the plain sentence', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(const TierLine(sentence, tier: TierTone.fee)),
      );
      final text = tester.widget<Text>(keptText(sentence));
      expect(text.data, contains('(Toronto\u00A0time)'));
      expect(text.semanticsLabel, sentence);
      expect(find.bySemanticsLabel(sentence), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('\u00A0')),
        findsNothing,
        reason: 'no no-break space reaches assistive technology',
      );
      semantics.dispose();
    });

    testWidgets('allowed: a timeline step and the rental timeline at 200% '
        'keep the place on one line', (tester) async {
      await tester.pumpWidget(
        _host(
          const CancellationTimeline(
            steps: [
              TimelineStep(
                when: 'Cancelling now',
                what: sentence,
                tier: TierTone.fee,
                current: true,
              ),
            ],
          ),
          scale: 2,
          // Wide enough at 200% for the whole place on a line, in the test
          // font's full-em glyphs.
          width: 760,
        ),
      );
      final step = keptText(sentence);
      final open = sentence.indexOf('(');
      expect(
        _lineOf(tester, step, open),
        _lineOf(tester, step, sentence.length - 1),
      );
      await tester.pumpWidget(
        _host(
          RentalTimeline(car: carDetailsOf(carOffer.details)!),
          scale: 2,
          width: 760,
        ),
      );
      final rich = find.descendant(
        of: find.byType(RentalTimeline),
        matching: find.byType(RichText),
      );
      // The stop's "Counter (CODE)\nDate · time (Place time)" paragraph.
      final paragraph = tester
          .renderObjectList<RenderParagraph>(rich)
          .firstWhere((p) => p.text.toPlainText().contains('\n'));
      final plain = paragraph.text.toPlainText();
      final start = plain.lastIndexOf('(');
      final end = plain.lastIndexOf(')');
      expect(start, greaterThan(0));
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: end + 1),
      );
      expect(
        {for (final box in boxes) box.top.round()},
        hasLength(1),
        reason: 'the place is on one line',
      );
    });

    testWidgets('allowed: where the line would break inside the place, the '
        'whole place moves to the next line', (tester) async {
      // 15 pt glyphs a full em wide and a 22 pt rail plus a 12 pt gap: the
      // first line holds 55 characters, which ends inside "(Toronto time)".
      _view(tester, const Size(1200, 1200));
      await tester.pumpWidget(
        _host(
          const CancellationTimeline(
            steps: [
              TimelineStep(
                when: 'Cancelling now',
                what: sentence,
                tier: TierTone.fee,
                current: true,
              ),
            ],
          ),
          width: 15 * 55 + 34,
        ),
      );
      final step = keptText(sentence);
      final open = sentence.indexOf('(');
      expect(
        _lineOf(tester, step, open),
        greaterThan(_lineOf(tester, step, 0)),
      );
      expect(
        _lineOf(tester, step, open),
        _lineOf(tester, step, sentence.length - 1),
      );
    });

    testWidgets('denied: a sentence without a place is drawn as it is', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const TierLine('No refund after booking.', tier: TierTone.none)),
      );
      expect(find.text('No refund after booking.'), findsOneWidget);
    });
  });

  group('96: declined and pending receipts keep the generic terms', () {
    Future<void> open(WidgetTester tester, Trip trip) async {
      _view(tester, const Size(420, 2400));
      await tester.pumpWidget(
        TestApp(
          services: testServices(
            await testSession(signedInAs: 'traveler_A'),
            trips: FakeTripsRepository(onGet: (_) async => trip),
          ),
          home: const Scaffold(body: Center(child: Text('Under'))),
        ),
      );
      AppNavigator.push(tester.element(find.text('Under')), ReceiptRoute(trip));
      await tester.pumpAndSettle();
    }

    const terms =
        'Cancel before the deadline for a refund less a USD 25.00 fee.';

    testWidgets('allowed: a declined booking shows its terms once', (
      tester,
    ) async {
      await open(tester, stayTrip(status: 'declined', paymentStatus: 'failed'));
      expect(find.byType(ReceiptPage), findsOneWidget);
      expect(find.text(terms), findsOneWidget);
      expect(find.text('Cancelling now'), findsNothing);
    });

    testWidgets('denied: a confirmed booking does not repeat them on the '
        'ticket; they read once, in its Cancellation document', (tester) async {
      await open(tester, stayTrip());
      expect(find.text(terms), findsOneWidget);
      expect(find.text('Cancelling now'), findsOneWidget);
    });
  });

  group('97: the status bar, markers at large text, the consent row', () {
    testWidgets('allowed: once scrolled, the status bar is covered solidly '
        'and the fade runs below it; denied: at rest nothing shows', (
      tester,
    ) async {
      Widget edge(bool visible, {bool contrast = false}) => MediaQuery(
        data: MediaQueryData(
          padding: const EdgeInsets.only(top: 62),
          highContrast: contrast,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topCenter,
            child: StatusBarEdge(visible: visible),
          ),
        ),
      );
      await tester.pumpWidget(edge(true));
      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(StatusBarEdge),
          matching: find.byType(DecoratedBox),
        ),
      );
      final gradient = (box.decoration as BoxDecoration).gradient!;
      expect(gradient.colors[0].a, 1);
      expect(gradient.colors[1].a, 1);
      expect(gradient.colors[2].a, 0);
      expect(gradient.stops![1], moreOrLessEquals(62 / 78));
      expect(tester.getSize(find.byType(StatusBarEdge)).height, 78);
      await tester.pumpWidget(edge(false));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.descendant(
                of: find.byType(StatusBarEdge),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity,
        0,
      );
    });

    testWidgets('allowed: Explore scrolled through the destination guide '
        'raises the edge', (tester) async {
      // A short phone, so the notice scrolls the page.
      _view(tester, const Size(402, 640));
      final services = testServices(await testSession());
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: HomeShell(services: services),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(tab('Explore'));
      await tester.pumpAndSettle();
      final page = tester.state<ScrollableState>(find.byType(Scrollable).first);
      await tester.dragFrom(const Offset(201, 480), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('guide-saved')).hitTestable(),
        findsOneWidget,
      );
      expect(page.position.pixels, greaterThan(0));
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.descendant(
                of: find.byType(StatusBarEdge),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity,
        1,
      );
    });

    double dot(WidgetTester tester, Finder within) {
      final circles = tester
          .widgetList<Container>(
            find.descendant(of: within, matching: find.byType(Container)),
          )
          .where(
            (box) =>
                box.decoration is BoxDecoration &&
                (box.decoration! as BoxDecoration).shape == BoxShape.circle,
          );
      return tester.getSize(find.byWidget(circles.first)).width;
    }

    const steps = [
      TimelineStep(when: 'When you book', what: 'USD 316.00 paid online'),
      TimelineStep(
        when: 'Cancelling now',
        what: 'Free until Fri, Feb 5',
        tier: TierTone.free,
        current: true,
      ),
    ];

    for (final (scale, expected) in const [
      (1.0, 14.0),
      (1.3, 14.0 * 1.3),
      (2.0, 14.0 * 1.5),
    ]) {
      testWidgets('the timeline dot is ${expected.toStringAsFixed(1)} pt at '
          '${(scale * 100).round()}% (capped at 1.5x)', (tester) async {
        await tester.pumpWidget(
          _host(const CancellationTimeline(steps: steps), scale: scale),
        );
        expect(
          dot(tester, find.byType(CancellationTimeline)),
          moreOrLessEquals(expected),
        );
      });
    }

    testWidgets('allowed: the dot stays level with its first line at 200%', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const CancellationTimeline(steps: steps), scale: 2),
      );
      final when = find.text('When you book');
      final circle = find
          .descendant(
            of: find.byType(CancellationTimeline),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Container &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration! as BoxDecoration).shape ==
                      BoxShape.circle,
            ),
          )
          .first;
      final line = tester
          .renderObject<RenderParagraph>(when)
          .preferredLineHeight;
      expect(
        tester.getCenter(circle).dy,
        moreOrLessEquals(tester.getTopLeft(when).dy + line / 2, epsilon: 1),
      );
    });

    testWidgets('allowed: the fare and car timelines and the route line '
        'markers grow with the text too', (tester) async {
      await tester.pumpWidget(
        _host(const RouteLine(stops: 1, endRings: true), scale: 2),
      );
      final painter =
          tester
                  .widget<CustomPaint>(
                    find.descendant(
                      of: find.byType(RouteLine),
                      matching: find.byType(CustomPaint),
                    ),
                  )
                  .painter!
              as RouteDashPainter;
      expect(painter.scale, 1.5);
      expect(
        tester.getSize(find.byType(RouteLine)).height,
        greaterThanOrEqualTo(
          (RouteDashPainter.stopRadius + RouteDashPainter.stopHalo) * 3,
        ),
      );
      await tester.pumpWidget(_host(const RouteLine(stops: 1)));
      expect(
        (tester
                    .widget<CustomPaint>(
                      find.descendant(
                        of: find.byType(RouteLine),
                        matching: find.byType(CustomPaint),
                      ),
                    )
                    .painter!
                as RouteDashPainter)
            .scale,
        1,
      );
      await tester.pumpWidget(
        _host(RentalTimeline(car: carDetailsOf(carOffer.details)!), scale: 2),
      );
      expect(dot(tester, find.byType(RentalTimeline)), 15);
    });

    for (final scale in const [1.0, 1.5, 2.0]) {
      testWidgets('the consent checkbox sits level with the first line of '
          'its label at ${(scale * 100).round()}%', (tester) async {
        await tester.pumpWidget(
          _host(
            ConsentRow(
              text:
                  'I accept the total of USD 486.00 and the booking terms '
                  'shown above.',
              emphasis: 'USD 486.00',
              value: false,
              onChanged: (_) {},
            ),
            scale: scale,
          ),
        );
        final label = find.descendant(
          of: find.byType(ConsentRow),
          matching: find.byType(RichText),
        );
        final paragraph = tester.renderObject<RenderParagraph>(label);
        final first = paragraph
            .getBoxesForSelection(
              const TextSelection(baseOffset: 0, extentOffset: 1),
            )
            .first;
        final lineCentre =
            tester.getTopLeft(label).dy + (first.top + first.bottom) / 2;
        // The label wraps, so a centred box would sit lower.
        final tops = {
          for (final box in paragraph.getBoxesForSelection(
            TextSelection(
              baseOffset: 0,
              extentOffset: paragraph.text.toPlainText().length,
            ),
          ))
            box.top.round(),
        };
        expect(tops.length, greaterThan(1));
        expect(
          tester.getCenter(find.byType(Checkbox)).dy,
          moreOrLessEquals(lineCentre, epsilon: 1.5),
        );
      });
    }
  });

  group('known defects of the round', () {
    testWidgets('UpdatingCaption: allowed, the live caption while updating; '
        'denied, no node left behind once it ends', (tester) async {
      final semantics = tester.ensureSemantics();
      Widget page(bool updating) =>
          _host(Row(children: [UpdatingCaption(updating: updating)]));
      await tester.pumpWidget(page(false));
      final rest = tester.getSize(find.byType(UpdatingCaption));
      expect(find.bySemanticsLabel(updatingResultsLabel), findsNothing);
      await tester.pumpWidget(page(true));
      expect(tester.getSize(find.byType(UpdatingCaption)), rest);
      expect(find.bySemanticsLabel(updatingResultsLabel), findsOneWidget);
      expect(
        tester.getSemantics(find.text(updatingResultsLabel)),
        containsSemantics(isLiveRegion: true),
      );
      await tester.pumpWidget(page(false));
      expect(tester.getSize(find.byType(UpdatingCaption)), rest);
      expect(find.bySemanticsLabel(updatingResultsLabel), findsNothing);
      semantics.dispose();
    });

    const route = DatedRoute(
      from: RouteAnchor(label: 'In', value: '15:00'),
      to: RouteAnchor(label: 'Out', value: '11:00'),
      span: 'a much longer span label',
    );

    testWidgets('DatedRoute: allowed, a span that does not fit between the '
        'ends stacks whole instead of being cut', (tester) async {
      // The ends (5 glyphs at 30 pt each) fit with a short line between
      // them, the 24-character span does not.
      await tester.pumpWidget(_host(route, width: 420));
      expect(find.byType(RouteLine), findsNothing);
      final span = tester.renderObject<RenderParagraph>(
        find.text('a much longer span label'),
      );
      expect(span.didExceedMaxLines, isFalse);
      expect(
        tester.getSize(find.text('a much longer span label')).width,
        moreOrLessEquals(12.5 * 24, epsilon: 2),
      );
    });

    testWidgets('DatedRoute: denied, a short span between the same ends '
        'stays on the line', (tester) async {
      await tester.pumpWidget(
        _host(
          const DatedRoute(
            from: RouteAnchor(label: 'In', value: '15:00'),
            to: RouteAnchor(label: 'Out', value: '11:00'),
            span: '2 n',
          ),
          width: 420,
        ),
      );
      expect(find.byType(RouteLine), findsOneWidget);
    });

    Future<void> pumpTicket(WidgetTester tester, {double scale = 2}) async {
      _view(tester, const Size(360, 3200));
      final cars = FakeCarsRepository((_) => Completer<List<Offer>>().future);
      final services = testServices(
        await testSession(),
        cars: cars,
        today: carsNow,
      );
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: CarsPage(repository: cars, clock: services.clock),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder action() => find.ancestor(
      of: find.textContaining(RegExp(r'^Search(ing)? cars$')),
      matching: find.byType(FilledButton),
    );

    testWidgets('"Searching cars": allowed, the stacked action keeps its '
        'height while a search runs at 200%', (tester) async {
      await pumpTicket(tester);
      final rest = tester.getSize(action());
      await tester.tap(find.text(carSearchLabel));
      await tester.pump();
      expect(find.text(carSearchingLabel), findsOneWidget);
      expect(tester.getSize(action()), rest);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('"Searching cars": denied, a pill without reserved labels '
        'grows when its longer label wraps', (tester) async {
      Widget pill(String label, {List<String> reserve = const []}) => _host(
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 17 * 12,
            child: DjlPill(
              label,
              reserveLabels: reserve,
              onPressed: () {},
              expand: true,
            ),
          ),
        ),
      );
      await tester.pumpWidget(pill('Search'));
      final short = tester.getSize(find.byType(FilledButton)).height;
      await tester.pumpWidget(pill('Searching for cars now'));
      final long = tester.getSize(find.byType(FilledButton)).height;
      expect(long, greaterThan(short));
      await tester.pumpWidget(
        pill('Search', reserve: const ['Search', 'Searching for cars now']),
      );
      expect(tester.getSize(find.byType(FilledButton)).height, long);
    });
  });
}
