// The cars screens on the F1d design system (P3): the results chips as
// DjlChip (width-stable, wrapping), driver age and sort in the shell's
// content-sized sheet, the titled dates and times sheet, the vehicle
// detail's price details sheet with its own tier block (the sheet-only tier
// hook), a cancelled rental's struck dates and muted route on the receipt
// sections, a lost connection in the Warning tone with the wifi-off glyph,
// and the ticket's action keeping one width while a search runs. Allowed
// and denied paths for each.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_details.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/car_search_driver.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/fixtures.dart';
import 'car_catalog.dart';

void main() {
  late FakeCarsRepository cars;

  Future<void> pumpTicket(
    WidgetTester tester, {
    FakeCarsRepository? repository,
    Size size = const Size(420, 3200),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    cars = repository ?? FakeCarsRepository((_) async => carCatalog);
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
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: Scaffold(
              body: CarsPage(repository: cars, clock: services.clock),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('results chips (DjlChip)', () {
    const labels = [
      'Free cancellation only',
      'Automatic',
      'Manual',
      'Sort',
      'Filters',
    ];

    testWidgets('every results chip is the design system chip', (tester) async {
      await pumpTicket(tester);
      await carSearch.search(tester);
      for (final label in labels) {
        expect(
          find.ancestor(of: find.text(label), matching: find.byType(DjlChip)),
          findsOneWidget,
          reason: label,
        );
      }
    });

    testWidgets('allowed: turning a chip on moves no chip and keeps every '
        'width', (tester) async {
      await pumpTicket(tester);
      await carSearch.search(tester);
      // The chip may lie past the edge of its sideways row (decision 108).
      await tester.ensureVisible(chip('Automatic'));
      await tester.pumpAndSettle();
      final before = {
        for (final label in labels) label: tester.getRect(chip(label)),
      };
      await tester.tap(chip('Automatic'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(chip('Automatic')).selected, isTrue);
      expect(find.text('3 cars'), findsOneWidget);
      for (final label in labels) {
        expect(tester.getRect(chip(label)), before[label], reason: label);
      }
    });

    testWidgets('denied: at 310% on a 320 pt phone a long label wraps but is '
        'never cut, and still keeps its width when on', (tester) async {
      await pumpTicket(tester, size: const Size(320, 9000), textScale: 3.1);
      await carSearch.search(tester);
      const free = 'Free cancellation only';
      final label = tester.renderObject<RenderParagraph>(find.text(free));
      expect(label.didExceedMaxLines, isFalse);
      final off = tester.getRect(chip(free));
      expect(off.right, lessThanOrEqualTo(320));
      await tester.tap(chip(free));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(chip(free)).selected, isTrue);
      expect(tester.getSize(chip(free)).width, off.width);
      expect(
        tester.renderObject<RenderParagraph>(find.text(free)).didExceedMaxLines,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('sheets on the shell presenter', () {
    double sheetHeight(WidgetTester tester) =>
        tester.getSize(find.byType(BottomSheet)).height;

    bool namesRoute(WidgetTester tester, String title) {
      final flags = tester
          .getSemantics(
            find.descendant(
              of: find.byType(BottomSheet),
              matching: find.text(title),
            ),
          )
          .flagsCollection;
      return flags.isHeader && flags.namesRoute;
    }

    testWidgets('allowed: driver age opens sized to its content under the '
        'title that names it, with no Close', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester, size: const Size(420, 900));
      await carSearch.openDriverAge(tester);
      expect(find.text('Driver age'), findsWidgets);
      expect(namesRoute(tester, 'Driver age'), isTrue);
      expect(sheetHeight(tester), lessThan(900 * .7));
      expect(find.byTooltip('Close'), findsNothing);
      // The content is all there: the bands, the explanation and Done.
      expect(find.text(driverAgeExplanation), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('denied: Back closes the driver age sheet and changes '
        'nothing', (tester) async {
      await pumpTicket(tester, size: const Size(420, 900));
      await carSearch.openDriverAge(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(driverAgeExplanation), findsNothing);
      expect(tester.widget<TicketCell>(cell('Driver age')).value, '25–69');
    });

    testWidgets('allowed: sort opens sized to its content under "Sort by"', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester, size: const Size(420, 900));
      await carSearch.search(tester);
      // The chip may lie past the edge of its sideways row (decision 108).
      await tester.ensureVisible(chip('Sort'));
      await tester.pumpAndSettle();
      await tester.tap(chip('Sort'));
      await tester.pumpAndSettle();
      expect(namesRoute(tester, 'Sort by'), isTrue);
      expect(sheetHeight(tester), lessThan(900 * .6));
      expect(find.byTooltip('Close'), findsNothing);
      for (final option in ['Recommended', 'Lowest price', 'Highest price']) {
        expect(find.text(option), findsOneWidget, reason: option);
      }
      semantics.dispose();
    });

    testWidgets('denied: the dates and times sheet keeps the large detent, '
        'its title beside Close, said once', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester, size: const Size(420, 900));
      await carSearch.openDates(tester, 'Pick-up date');
      expect(find.text(CarSearchDriver.datesTitle), findsOneWidget);
      expect(datesAndTimesTitle, CarSearchDriver.datesTitle);
      expect(namesRoute(tester, CarSearchDriver.datesTitle), isTrue);
      expect(sheetHeight(tester), greaterThan(900 * .9));
      final close = find.byTooltip('Close');
      expect(close, findsOneWidget);
      // One header row: the title and Close share a line.
      expect(
        (tester.getCenter(find.text(CarSearchDriver.datesTitle)).dy -
                tester.getCenter(close).dy)
            .abs(),
        lessThan(4),
      );
      // The title sits above the header fields, outside the content.
      expect(
        find.descendant(
          of: find.byType(RentalDatesSheet),
          matching: find.text(CarSearchDriver.datesTitle),
        ),
        findsNothing,
      );
      semantics.dispose();
    });

    testWidgets('the filters sheet carries its title beside Close', (
      tester,
    ) async {
      await pumpTicket(tester, size: const Size(420, 900));
      await carSearch.search(tester);
      // The chip may lie past the edge of its sideways row (decision 108).
      await tester.ensureVisible(chip('Filters'));
      await tester.pumpAndSettle();
      await tester.tap(chip('Filters'));
      await tester.pumpAndSettle();
      final title = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Filters'),
      );
      expect(title, findsOneWidget);
      expect(
        (tester.getCenter(title).dy -
                tester.getCenter(find.byTooltip('Close')).dy)
            .abs(),
        lessThan(4),
      );
      // Denied: nothing applies until "Show N cars".
      await tester.tap(find.text('Minivan').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('4 cars'), findsOneWidget);
    });
  });

  group('price details sheet tier (the sheet-only tier hook)', () {
    const view = CarKindView();
    final now = carsNow;

    TierBlock tierOf(Offer offer, [DateTime? at]) =>
        view.priceDetailsTier(offer, at ?? now)! as TierBlock;

    String plain(String text) => text.replaceAll(' ', ' ');

    test('allowed: a free tier is mint, labelled Cancellation, worded as '
        'checkout words it', () {
      final tier = tierOf(freeEconomy);
      expect(tier.tier, TierTone.free);
      expect(tier.label, 'Cancellation');
      expect(
        plain(tier.text),
        'Free until Fri, Feb 5, 2027 · 10:00 (Toronto time)',
      );
      // The place never breaks inside its parentheses.
      expect(tier.text, endsWith('(Toronto time)'));
      expect(tier.note, isNull);
    });

    test('allowed: a late tier is amber with the fee until pick-up and the '
        'ended note', () {
      final tier = tierOf(lateFeePremium);
      expect(tier.tier, TierTone.late);
      expect(
        plain(tier.text),
        'USD 15.00 fee until pick-up at Sat, Feb 6, 2027 · 10:00 (Toronto time)',
      );
      expect(tier.note, 'Free cancellation has ended.');
    });

    test('allowed: a free tier read before its deadline and shown after it '
        'reads as ended', () {
      final tier = tierOf(freeEconomy, DateTime.utc(2027, 2, 5, 15, 1));
      expect(tier.tier, TierTone.ended);
      expect(plain(tier.text), startsWith('Free cancellation ended at '));
      expect(plain(tier.text), isNot(contains('Free until')));
    });

    test('allowed: a prepaid rate reads its timeline\'s own sentence, '
        'whatever tier the server sent', () {
      final prepaid = carOfferWith(
        refundable: false,
        details: {...carDetails(refundable: false), 'cancellation': freeTier},
      );
      for (final offer in [prepaidManual, prepaid]) {
        final tier = tierOf(offer);
        expect(tier.tier, TierTone.none);
        expect(tier.text, prepaidRateSentence);
        expect(tier.label, 'Cancellation');
      }
    });

    test('allowed: tier none on a refundable rate is neutral', () {
      final offer = carOfferWith(
        details: {
          ...carDetails(),
          'cancellation': {'tier': 'none', 'lateFeeMinor': 1500},
        }..removeWhere((key, _) => key.startsWith('cancellationDeadline')),
      );
      final tier = tierOf(offer);
      expect(tier.tier, TierTone.none);
      expect(tier.text, closedRefundableRate);
    });

    test('denied: no server tier, or malformed details, give the sheet no '
        'block', () {
      expect(view.priceDetailsTier(carOffer, now), isNull);
      expect(
        view.priceDetailsTier(
          carOfferWith(details: const {'pickup': 'YYZ'}),
          now,
        ),
        isNull,
      );
    });

    testWidgets('the sheet shows the tier block once and does not repeat '
        'the page timeline; the page keeps its timeline', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 4800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession(), today: carsNow),
          home: CarOfferDetails(offer: freeEconomy),
        ),
      );
      await tester.pumpAndSettle();
      // Denied: closed, nothing of the sheet shows.
      expect(find.byType(TierBlock), findsNothing);
      expect(
        keptText('Until Fri, Feb 5, 2027 · 10:00 (Toronto time)'),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(of: priceStub(), matching: find.text('USD 132.21')),
      );
      await tester.pumpAndSettle();
      final sheet = find.byType(PriceDetailsSheet);
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.byType(TierBlock)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: sheet,
          matching: stampValue(
            'Free until Fri, Feb 5, 2027 · 10:00 (Toronto time)',
          ),
        ),
        findsOneWidget,
      );
      // The timeline's steps stay on the page only.
      for (final step in [
        'Until Fri, Feb 5, 2027 · 10:00 (Toronto time)',
        'From then until pick-up at Sat, Feb 6, 2027 · 10:00 (Toronto time)',
        'No refund',
      ]) {
        expect(
          find.descendant(of: sheet, matching: keptText(step)),
          findsNothing,
          reason: step,
        );
        expect(keptText(step), findsOneWidget, reason: step);
      }
    });
  });

  group('receipt sections of a cancelled rental', () {
    Future<void> pumpSections(
      WidgetTester tester,
      Trip trip,
      TripSectionsState? state,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 3000);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession(), today: carsNow),
          home: Scaffold(
            body: Builder(
              builder: (context) => ListView(
                padding: const EdgeInsets.all(20),
                children: state == null
                    ? const CarKindView().tripSections(context, trip)
                    : const CarKindView().tripSectionsFor(context, trip, state),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    const pickUpPlace = 'Toronto Pearson Airport (YYZ)';
    const pickUpTime = 'Sat, Feb 6, 2027 · 10:00 (Toronto time)';
    const dropOffTime = 'Tue, Feb 9, 2027 · 10:00 (Toronto time)';

    /// Every text span of the rental timeline, with its style.
    Map<String, TextStyle?> spans(WidgetTester tester) {
      final found = <String, TextStyle?>{};
      for (final rich in tester.widgetList<RichText>(
        find.descendant(
          of: find.byType(RentalTimeline),
          matching: find.byType(RichText),
        ),
      )) {
        rich.text.visitChildren((span) {
          if (span is TextSpan && span.text != null) {
            // Read as drawn: a kept "(Toronto time)" (PM decision 95).
            found[span.text!.replaceAll('\u00A0', ' ')] = span.style;
          }
          return true;
        });
      }
      return found;
    }

    testWidgets('allowed: a cancelled booking strikes the dates and times '
        'and mutes the counters; the words stay the same', (tester) async {
      await pumpSections(
        tester,
        carTrip(status: 'cancelled'),
        const TripSectionsState(cancelled: true),
      );
      expect(
        tester.widget<RentalTimeline>(find.byType(RentalTimeline)).struck,
        isTrue,
      );
      final styles = spans(tester);
      for (final time in [pickUpTime, dropOffTime]) {
        expect(
          styles[time]?.decoration,
          TextDecoration.lineThrough,
          reason: time,
        );
      }
      expect(
        styles[pickUpPlace]?.decoration,
        isNot(TextDecoration.lineThrough),
      );
      expect(styles[pickUpPlace]?.color, isNot(DjlColor.ink));
      expect(keptText('$pickUpPlace\n$pickUpTime'), findsOneWidget);
      expect(find.text('Kia Rio or similar'), findsOneWidget);
      // A cancelled rental shows no tier and no deadline (as before).
      expect(find.text('Free cancellation'), findsNothing);
    });

    testWidgets('denied: a live or pending booking, and the plain sections, '
        'are not struck', (tester) async {
      for (final (trip, state) in [
        (carTrip(), TripSectionsState.live),
        (carTrip(status: 'pending'), const TripSectionsState(pending: true)),
        (carTrip(), null),
      ]) {
        await pumpSections(tester, trip, state);
        expect(
          tester.widget<RentalTimeline>(find.byType(RentalTimeline)).struck,
          isFalse,
        );
        final styles = spans(tester);
        expect(
          styles[pickUpTime]?.decoration,
          isNot(TextDecoration.lineThrough),
        );
        expect(styles[pickUpPlace]?.color, DjlColor.ink);
        expect(keptText('$pickUpPlace\n$pickUpTime'), findsOneWidget);
      }
    });
  });

  group('a lost connection', () {
    FakeCarsRepository failingRefine(Object failure) =>
        FakeCarsRepository((request) async {
          if (request.refundable) throw failure;
          return carCatalog;
        });

    testWidgets('allowed: a failed re-search for a lost connection is a '
        'Warning notice with the wifi-off glyph', (tester) async {
      await pumpTicket(
        tester,
        repository: failingRefine(
          const TravelFailure('offline', uncertain: true),
        ),
      );
      await carSearch.search(tester);
      await tester.tap(chip('Free cancellation only'));
      await tester.pumpAndSettle();
      final notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
      expect(notice.tone, DjlTone.warning);
      expect(notice.icon, TravelIcons.offline);
      expect(
        notice.message,
        errorMessage(const TravelFailure('offline', uncertain: true)),
      );
    });

    testWidgets('denied: any other failed re-search is an Error notice '
        'without it', (tester) async {
      await pumpTicket(
        tester,
        repository: failingRefine(
          TravelFailure.fromResponse(500, {
            'error': {'code': 'INTERNAL', 'message': 'x'},
          }),
        ),
      );
      await carSearch.search(tester);
      await tester.tap(chip('Free cancellation only'));
      await tester.pumpAndSettle();
      final notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
      expect(notice.tone, DjlTone.error);
      expect(notice.icon, isNull);
    });

    testWidgets('a lost connection on the ticket is a Warning notice with '
        'the wifi-off glyph too', (tester) async {
      await pumpTicket(
        tester,
        repository: FakeCarsRepository(
          (_) => Future.error(const TravelFailure('offline', uncertain: true)),
        ),
      );
      await tester.tap(find.text(carSearchLabel));
      await tester.pumpAndSettle();
      final notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
      expect(notice.tone, DjlTone.warning);
      expect(notice.icon, TravelIcons.offline);
    });
  });

  group('the ticket action while a search runs', () {
    Finder action() => find.ancestor(
      of: find.textContaining(RegExp(r'^Search(ing)? cars$')),
      matching: find.byType(FilledButton),
    );

    // Explore C: the action ends the form at its full width at every text
    // size, and keeps its size when a search starts.
    for (final (width, scale) in const [
      (600.0, 1.0),
      (600.0, 1.2),
      (360.0, 1.0),
      (360.0, 1.3),
    ]) {
      testWidgets('allowed: at ${(scale * 100).round()}% in ${width.round()} '
          'pt the action takes the full width under the driver age and '
          'keeps its size while a search runs', (tester) async {
        await pumpTicket(
          tester,
          size: Size(width, 2400),
          textScale: scale,
          repository: FakeCarsRepository(
            (_) => Completer<List<Offer>>().future,
          ),
        );
        final rest = tester.getSize(action());
        expect(rest.width, tester.getSize(find.byType(SearchTicket)).width);
        expect(
          tester.getRect(cell('Driver age')).bottom,
          lessThan(tester.getRect(action()).top),
        );
        await tester.tap(find.text(carSearchLabel));
        await tester.pump();
        expect(find.text(carSearchingLabel), findsOneWidget);
        expect(tester.getSize(action()), rest);
        await tester.pumpWidget(const SizedBox());
      });
    }
  });
}
