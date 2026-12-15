// Round 4, results lane (PM decisions 98, 102, 108, 111; docs/design/
// mobile.md 6.4, 6.6, 6.8, 6.9, 14): the results chip rows as one sideways
// row at a fixed height, the vehicle detail's one price ledger, the Cars
// ticket on the route line, "Continue your search" per vertical and written
// after the push, recent searches cleared on the first run after an
// install and left out of Android backups, and Explore's Flights and Cars
// boards. Each rule is tested allowed and denied; layout at 100% and 200%
// text on iOS and Android where it differs.
import 'dart:async';
import 'dart:io';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show HomeShell;
import 'package:djl_travel/features/home/presentation/widgets/home_stay_form.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/features/cars/data/cars_repository.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_details.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/home/data/home_browse.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../goldens/r4_results_goldens_test.dart' show sampleFares;
import '../support/drivers/car_search_driver.dart';
import '../support/fake_transport.dart';
import '../support/drivers/hotel_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import '../support/text_scan.dart' show drawnLineOf;
import 'cars/car_catalog.dart';
import 'flights/flight_fixtures.dart';
import 'home/fake_home_browse.dart';

/// Services with Explore's optional sources.
Future<AppServices> _services({
  HomeBrowse? browse,
  RecentSearches? recents,
  FakeHotelsRepository? hotels,
  FakeFlightsRepository? flights,
  CarsRepository? cars,
  DateTime? today,
}) async {
  final base = testServices(
    await testSession(),
    hotels: hotels,
    flights: flights,
    cars: cars,
    today: today,
  );
  return AppServices(
    session: base.session,
    hotels: base.hotels,
    flights: base.flights,
    cars: base.cars,
    checkout: base.checkout,
    trips: base.trips,
    account: base.account,
    clock: base.clock,
    homeBrowse: browse,
    recentSearches: recents,
  );
}

/// The app's router and theme around [home], with no override of the
/// platform's reduced-motion setting (unlike `TestApp`), so the platform
/// accessibility features reach `MediaQuery.disableAnimations`.
Widget _app(
  AppServices services,
  Widget home, {
  TargetPlatform? platform,
  double textScale = 1,
}) {
  final theme = TravelTheme.light();
  return AppScope(
    services: services,
    child: MaterialApp(
      theme: platform == null ? theme : theme.copyWith(platform: platform),
      onGenerateRoute: AppRouter.onGenerateRoute,
      onUnknownRoute: AppRouter.onUnknownRoute,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );
}

void _size(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

RecentSearch _recent(
  String place, {
  String vertical = 'hotel',
  int day = 10,
  int? end = 12,
  int? party = 3,
}) => RecentSearch(
  vertical: vertical,
  place: place,
  start: DateTime(2027, 2, day),
  end: end == null ? null : DateTime(2027, 2, end),
  party: party,
);

/// An install mark in memory.
class _Marker implements InstallMarker {
  _Marker({this.marked = false, this.fails = false});

  bool marked;
  final bool fails;
  int checks = 0;

  @override
  Future<bool> present() async {
    checks++;
    if (fails) throw const FileSystemException('unreadable');
    return marked;
  }

  @override
  Future<void> mark() async => marked = true;
}

/// A cars repository with [counters] (the board lists them).
class _Counters extends FakeCarsRepository {
  _Counters(this._counters);

  final List<RentalLocation> _counters;

  @override
  List<RentalLocation> get counters => _counters;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  // ---------------------------------------------------------------------
  // F12, decision 108: one sideways chip row at a fixed height.
  // ---------------------------------------------------------------------
  group('results chip rows (decision 108)', () {
    Future<void> pumpCars(
      WidgetTester tester, {
      TargetPlatform platform = TargetPlatform.iOS,
      double textScale = 1,
      Size size = const Size(402, 2400),
      FakeCarsRepository? cars,
    }) async {
      // Geist, so the chips are as wide as on a device.
      await tester.runAsync(loadBrandFonts);
      _size(tester, size);
      final repository = cars ?? FakeCarsRepository((_) async => carCatalog);
      final services = testServices(
        await testSession(),
        cars: repository,
        today: carsNow,
      );
      await tester.pumpWidget(
        _app(
          services,
          Scaffold(
            body: CarsPage(repository: repository, clock: services.clock),
          ),
          platform: platform,
          textScale: textScale,
        ),
      );
      await tester.pumpAndSettle();
      await carSearch.search(tester);
    }

    const carChips = [
      'Free cancellation only',
      'Automatic',
      'Manual',
      'Sort',
      'Filters',
    ];

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('allowed: on ${platform.name} at ${(scale * 100).round()}% '
            'the car chips share one row in order, the first on the 20 pt '
            'gutter', (tester) async {
          await pumpCars(tester, platform: platform, textScale: scale);
          final rects = [
            for (final label in carChips) tester.getRect(chip(label)),
          ];
          // One row: every chip centred on the same line.
          for (final rect in rects) {
            expect(rect.center.dy, rects.first.center.dy);
          }
          expect(rects.first.left, DjlSpace.gutter);
          for (var i = 1; i < rects.length; i++) {
            expect(rects[i].left, greaterThan(rects[i - 1].right));
          }
          // The row runs past the screen's edge and fades there.
          expect(rects.last.right, greaterThan(402));
          final row = tester.state<ChipRowState>(
            find.ancestor(of: chip('Filters'), matching: find.byType(ChipRow)),
          );
          expect(row.fading, isTrue);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('allowed: the row keeps its height and the count keeps its '
        'place through toggles, a re-search and its answer', (tester) async {
      final waiting = Completer<List<Offer>>();
      await pumpCars(
        tester,
        cars: FakeCarsRepository(
          (request) =>
              request.refundable ? waiting.future : Future.value(carCatalog),
        ),
      );
      final row = find.ancestor(
        of: chip('Automatic'),
        matching: find.byType(ChipRow),
      );
      final height = tester.getSize(row).height;
      final count = tester.getTopLeft(find.text('4 cars'));
      await tester.tap(chip('Automatic'));
      await tester.pumpAndSettle();
      expect(tester.getSize(row).height, height);
      expect(tester.getTopLeft(find.text('3 cars')), count);
      await tester.tap(chip('Free cancellation only'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getSize(row).height, height);
      expect(tester.getTopLeft(find.text('3 cars')), count);
      waiting.complete([freeEconomy]);
      await tester.pumpAndSettle();
      expect(tester.getSize(row).height, height);
      expect(tester.getTopLeft(find.text('1 car')), count);
    });

    testWidgets('denied: a chip past the edge is not on screen until the row '
        'scrolls, and scrolling the row never moves the page', (tester) async {
      await pumpCars(tester);
      final filters = chip('Filters');
      expect(tester.getRect(filters).left, greaterThan(402));
      final title = tester.getTopLeft(
        find.text('Rental cars at Toronto Pearson Airport'),
      );
      final row = find.ancestor(of: filters, matching: find.byType(ChipRow));
      await tester.drag(row, const Offset(-900, 0));
      await tester.pumpAndSettle();
      expect(tester.getRect(filters).right, lessThanOrEqualTo(402));
      expect(
        tester.getTopLeft(find.text('Rental cars at Toronto Pearson Airport')),
        title,
      );
      // Scrolled to its end, the row no longer fades.
      expect(tester.state<ChipRowState>(row).fading, isFalse);
    });

    testWidgets('allowed: a chip slid under the screen edge still takes a tap '
        'there (the row runs edge to edge)', (tester) async {
      await pumpCars(tester);
      final automatic = chip('Automatic');
      final row = find.ancestor(of: automatic, matching: find.byType(ChipRow));
      // Slide Automatic until its leading edge is past the screen's edge.
      final left = tester.getRect(automatic).left;
      tester
          .state<ScrollableState>(
            find.descendant(of: row, matching: find.byType(Scrollable)),
          )
          .position
          .jumpTo(left + 10);
      await tester.pumpAndSettle();
      final rect = tester.getRect(automatic);
      expect(rect.left, lessThan(0));
      expect(rect.right, greaterThan(12));
      await tester.tapAt(Offset(6, rect.center.dy));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(automatic).selected, isTrue);
    });

    // PM decision 124: chips keep one line in their sideways row at every
    // size, so at 310% a long label is set smaller on its one line rather
    // than wrapped (this test asserted the wrap and squared corners before
    // decision 124).
    testWidgets('denied: at 310% a long label keeps one line inside its '
        'chip, never past the screen, and the chip keeps its pill', (
      tester,
    ) async {
      await pumpCars(tester, textScale: 3.1, size: const Size(320, 9000));
      const free = 'Free cancellation only';
      final rect = tester.getRect(chip(free));
      expect(rect.left, DjlSpace.gutter);
      expect(rect.right, lessThanOrEqualTo(320 - DjlSpace.gutter));
      final label = tester.renderObject<RenderParagraph>(find.text(free));
      expect(label.didExceedMaxLines, isFalse);
      expect(
        label.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(label.size.width + .5),
      );
      expect(drawnLineOf(label).toSet().where((line) => line >= 0), {0});
      expect(tester.widget<FilterChip>(chip(free)).shape, isNull);
      expect(
        tester.getSize(chip(free)).height,
        tester.getSize(chip('Sort')).height,
      );
      // A chip that fits keeps the pill too.
      expect(tester.widget<FilterChip>(chip('Sort')).shape, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hotel and flight chips: one row, toggles before the sort, '
        'and focus stays on the toggled chip through its re-search', (
      tester,
    ) async {
      _size(tester, const Size(402, 2400));
      final waiting = Completer<List<Offer>>();
      final hotels = FakeHotelsRepository(
        (request) =>
            request.refundable ? waiting.future : Future.value([hotelOffer]),
      );
      final services = testServices(await testSession(), hotels: hotels);
      final search = HotelSearchController(
        repository: hotels,
        clock: services.clock,
      )..destination.text = 'Toronto';
      addTearDown(search.dispose);
      await search.search();
      await tester.pumpWidget(_app(services, HotelResultsPage(search: search)));
      await tester.pumpAndSettle();
      final refundable = tester.getRect(chip('Refundable only'));
      final lowest = tester.getRect(chip('Lowest total'));
      expect(refundable.top, lowest.top);
      expect(refundable.left, DjlSpace.gutter);
      expect(lowest.left, greaterThan(refundable.right));
      final node = tester
          .widget<FilterChip>(chip('Refundable only'))
          .focusNode!;
      node.requestFocus();
      await tester.pump();
      await tester.tap(chip('Refundable only'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(node.hasPrimaryFocus, isTrue);
      expect(tester.getRect(chip('Refundable only')).top, refundable.top);
      waiting.complete([hotelOffer]);
      await tester.pumpAndSettle();
      expect(node.hasPrimaryFocus, isTrue);

      final flights = FakeFlightsRepository((_) async => oneWayFares);
      final fareSearch = FlightSearchController(
        repository: flights,
        clock: services.clock,
      );
      addTearDown(fareSearch.dispose);
      await fareSearch.search();
      await tester.pumpWidget(
        _app(services, FlightResultsPage(search: fareSearch)),
      );
      await tester.pumpAndSettle();
      final labels = ['Refundable only', 'Nonstop', 'Lowest total'];
      final tops = {for (final l in labels) tester.getRect(chip(l)).top};
      expect(tops, hasLength(1));
      expect(
        tester.getRect(chip('Nonstop')).left,
        greaterThan(tester.getRect(chip('Refundable only')).right),
      );
    });
  });

  group('TravelScroll bleed', () {
    testWidgets('allowed: a FullBleed child runs to the edges, the others '
        'keep the gutter', (tester) async {
      _size(tester, const Size(400, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: TravelScroll(
            bleed: true,
            children: [
              Container(key: const ValueKey('inset'), height: 10),
              FullBleed(
                child: Container(key: const ValueKey('bleed'), height: 10),
              ),
            ],
          ),
        ),
      );
      expect(tester.getRect(find.byKey(const ValueKey('inset'))).left, 20);
      expect(tester.getRect(find.byKey(const ValueKey('inset'))).right, 380);
      expect(tester.getRect(find.byKey(const ValueKey('bleed'))).left, 0);
      expect(tester.getRect(find.byKey(const ValueKey('bleed'))).right, 400);
    });

    testWidgets('denied: without bleed a FullBleed child stays on the gutter, '
        'and a keyed child keeps its state when a child appears before it', (
      tester,
    ) async {
      _size(tester, const Size(400, 800));
      Widget list({required bool bleed, required bool extra}) => MaterialApp(
        home: TravelScroll(
          bleed: bleed,
          children: [
            if (extra) const SizedBox(height: 30),
            const _Counter(key: ValueKey('counter')),
            FullBleed(
              child: Container(key: const ValueKey('bleed'), height: 10),
            ),
          ],
        ),
      );
      await tester.pumpWidget(list(bleed: false, extra: false));
      expect(tester.getRect(find.byKey(const ValueKey('bleed'))).left, 20);
      await tester.pumpWidget(list(bleed: true, extra: false));
      await tester.tap(find.byKey(const ValueKey('counter')));
      await tester.pump();
      expect(find.text('1'), findsOneWidget);
      await tester.pumpWidget(list(bleed: true, extra: true));
      expect(find.text('1'), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------
  // F13, decisions 98 and 108: one car price ledger; the ticket's route.
  // ---------------------------------------------------------------------
  group('vehicle detail ledger (decisions 98, 108)', () {
    Future<void> pumpDetail(WidgetTester tester, Offer offer) async {
      _size(tester, const Size(430, 4200));
      final services = testServices(await testSession(), today: carsNow);
      await tester.pumpWidget(_app(services, CarOfferDetails(offer: offer)));
      await tester.pumpAndSettle();
    }

    testWidgets('allowed: one "Price details" ledger ending in "Rental total" '
        'with "3 days"; the deposit keeps its own section outside the total', (
      tester,
    ) async {
      await pumpDetail(tester, oneWayYoungDriver);
      expect(find.text('Price details'), findsOneWidget);
      expect(find.text('At the counter'), findsOneWidget);
      // The rental and its fees, then the pre-tax price and the tax.
      final labels = [
        'Daily rate',
        'Rental, 3 days',
        'Young driver fee',
        'One-way fee',
        'Price before tax (rental and fees)',
        'Taxes',
      ];
      final tops = [
        for (final label in labels) tester.getTopLeft(find.text(label)).dy,
      ];
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i], greaterThan(tops[i - 1]), reason: labels[i]);
      }
      final total = tester.widget<LedgerTotal>(
        inPage(find.byType(LedgerTotal)),
      );
      expect(total.label, 'Rental total');
      expect(total.caption, '3 days');
      expect(inPage(find.text('USD 301.71')), findsOneWidget);
      // The deposit sits above the ledger, in "At the counter", in its own
      // currency, never inside the total.
      final deposit = tester.getTopLeft(
        find.text('Deposit held at the counter'),
      );
      expect(
        deposit.dy,
        lessThan(tester.getTopLeft(find.text('Price details')).dy),
      );
      expect(
        tester.getTopLeft(find.text('At the counter')).dy,
        lessThan(deposit.dy),
      );
    });

    testWidgets('denied: no "Paid online" ledger repeats the money, and a '
        'rental with no fees shows no pre-tax row that only repeats it', (
      tester,
    ) async {
      await pumpDetail(tester, oneWayYoungDriver);
      expect(find.text('Paid online'), findsNothing);
      expect(find.text('Taxes'), findsOneWidget);
      expect(find.text('USD 34.71'), findsOneWidget);
      expect(find.text('USD 75.00'), findsNWidgets(2));

      await pumpDetail(tester, freeEconomy);
      expect(find.text('Paid online'), findsNothing);
      expect(find.text('Rental, 3 days'), findsOneWidget);
      expect(find.text('Price before tax (rental and fees)'), findsNothing);
      expect(find.text('USD 117.00'), findsOneWidget);
      expect(find.text('Young driver fee'), findsNothing);
    });

    testWidgets('the price details sheet carries the same ledger', (
      tester,
    ) async {
      await pumpDetail(tester, oneWayYoungDriver);
      await tester.tap(
        find.descendant(of: priceStub(), matching: find.text('USD 301.71')),
      );
      await tester.pumpAndSettle();
      final sheet = find.byType(PriceDetailsSheet);
      for (final label in [
        'Daily rate',
        'Rental, 3 days',
        'Young driver fee',
        'One-way fee',
        'Price before tax (rental and fees)',
        'Taxes',
      ]) {
        expect(
          find.descendant(of: sheet, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      expect(
        find.descendant(of: sheet, matching: find.text('Paid online')),
        findsNothing,
      );
    });
  });

  group('cars ticket route line (decisions 84, 108)', () {
    Future<void> pumpTicket(
      WidgetTester tester, {
      TargetPlatform platform = TargetPlatform.iOS,
      double textScale = 1,
      Size size = const Size(402, 2400),
    }) async {
      // Geist, so the route's ends are as wide as on a device.
      await tester.runAsync(loadBrandFonts);
      _size(tester, size);
      final cars = FakeCarsRepository((_) async => carCatalog);
      final services = testServices(
        await testSession(),
        cars: cars,
        today: carsNow,
      );
      await tester.pumpWidget(
        _app(
          services,
          Scaffold(
            body: CarsPage(repository: cars, clock: services.clock),
          ),
          platform: platform,
          textScale: textScale,
        ),
      );
      await tester.pumpAndSettle();
    }

    /// The labels of the route's parts in reading order.
    List<String> readingOrder(WidgetTester tester) {
      final cell = tester.getSemantics(
        find.byKey(const ValueKey('Pick-up-time')),
      );
      var container = cell.parent!;
      while (!container
          .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
          .any((node) => node.label.startsWith('Local time at'))) {
        container = container.parent!;
      }
      // A part wrapped for its place in the order reads through the node
      // it wraps.
      String read(SemanticsNode node) {
        if (node.label.isNotEmpty) return node.label;
        final children = node.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        );
        return children.isEmpty ? '' : read(children.first);
      }

      return [
        for (final node in container.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        ))
          read(node),
      ];
    }

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('allowed on ${platform.name}: pick-up and drop-off on one '
          'line with the day count between, the hours sentence once under '
          'it, read in the ticket order', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpTicket(tester, platform: platform);
        final pickup = tester.getRect(cell('Pick-up date'));
        final dropoff = tester.getRect(cell('Drop-off date'));
        final days = tester.getRect(find.text('3 days'));
        expect(dropoff.top, pickup.top);
        expect(days.left, greaterThan(pickup.left));
        expect(days.right, lessThan(dropoff.right));
        expect(find.byKey(const ValueKey('Pick-up-time')), findsOneWidget);
        expect(find.byKey(const ValueKey('Drop-off-time')), findsOneWidget);
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('Drop-off-time'))).dy,
          greaterThan(dropoff.top),
        );
        final hours = keptText(counterHoursSentence(rentalLocations.first));
        expect(hours, findsOneWidget);
        expect(
          tester.getTopLeft(hours).dy,
          greaterThan(
            tester
                .getBottomLeft(find.byKey(const ValueKey('Drop-off-time')))
                .dy,
          ),
        );
        expect(find.textContaining('Local time at'), findsOneWidget);
        expect(readingOrder(tester), [
          'Pick-up date · Sat, Feb 6, 2027',
          'Pick-up time · 10:00',
          '3 days',
          counterHoursSentence(rentalLocations.first),
          'Drop-off date · Tue, Feb 9, 2027',
          'Drop-off time · 10:00',
        ]);
        semantics.dispose();
      });
    }

    testWidgets('denied at 200%: the line stacks, with the same reading '
        'order and the sentence still said once', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester, textScale: 2, size: const Size(402, 4000));
      final pickupDate = tester.getRect(cell('Pick-up date'));
      final pickupTime = tester.getRect(cell('Pick-up time'));
      final dropoffDate = tester.getRect(cell('Drop-off date'));
      expect(pickupTime.top, greaterThan(pickupDate.top));
      expect(dropoffDate.top, greaterThan(pickupTime.bottom));
      expect(
        tester.getTopLeft(find.text('3 days')).dy,
        greaterThan(pickupTime.bottom),
      );
      expect(find.textContaining('Counters open'), findsOneWidget);
      expect(readingOrder(tester), [
        'Pick-up date · Sat, Feb 6, 2027',
        'Pick-up time · 10:00',
        '3 days',
        counterHoursSentence(rentalLocations.first),
        'Drop-off date · Tue, Feb 9, 2027',
        'Drop-off time · 10:00',
      ]);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('denied: where the ends do not fit beside the day count '
        '(a narrow phone below 130%) the line stacks rather than wrap', (
      tester,
    ) async {
      await pumpTicket(tester, textScale: 1.2, size: const Size(300, 3000));
      expect(
        tester.getRect(cell('Drop-off date')).top,
        greaterThan(tester.getRect(cell('Pick-up date')).bottom),
      );
      for (final label in ['Pick-up date', 'Drop-off date']) {
        final value = find.descendant(
          of: cell(label),
          matching: find.byWidgetPredicate(
            (widget) => widget is Text && (widget.data ?? '').contains(', '),
          ),
        );
        final paragraph = tester.renderObject<RenderParagraph>(value);
        // On one line: laid out as wide as the whole value.
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(
            paragraph.getMaxIntrinsicWidth(double.infinity) - .5,
          ),
          reason: label,
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('a one-way drop-off at another counter names its place under '
        'the line; the same counter does not repeat it', (tester) async {
      await pumpTicket(tester, platform: TargetPlatform.android);
      expect(
        keptText(counterPlaceSentence(rentalLocations.first)),
        findsNothing,
      );
      await tester.tap(find.text('Return to a different location'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Counters open'), findsOneWidget);
      final place = keptText(
        'Local time at Vancouver International Airport (Vancouver time).',
      );
      expect(place, findsOneWidget);
      expect(
        tester.getTopLeft(place).dy,
        greaterThan(
          tester
              .getTopLeft(keptText(counterHoursSentence(rentalLocations.first)))
              .dy,
        ),
      );
    });
  });

  // ---------------------------------------------------------------------
  // F14, MF8, decision 102: recent searches.
  // ---------------------------------------------------------------------
  group('continue your search (decision 102)', () {
    Future<void> pumpExplore(
      WidgetTester tester,
      AppServices services, {
      bool reduced = false,
    }) async {
      _size(tester, const Size(430, 4000));
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(_app(services, HomeShell(services: services)));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Home restores either recent plan, while the destination sheet lists stays only',
      (tester) async {
        final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
        final services = await _services(recents: recents);
        await recents.add(_recent('Halifax'));
        await recents.add(
          _recent('YYZ-JFK', vertical: 'flight', day: 14, end: null, party: 2),
        );
        await pumpExplore(tester, services);
        expect(find.text('Continue planning'), findsOneWidget);
        expect(find.text('Halifax'), findsOneWidget);
        expect(routeText('YYZ → JFK'), findsOneWidget);
        await hotelSearch.openDestination(tester);
        expect(find.text('Continue your search'), findsOneWidget);
        expect(find.text('Halifax'), findsOneWidget);
        expect(routeText('YYZ → JFK'), findsNothing);
        await tester.tap(find.text('Halifax'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<HomeStayForm>(find.byType(HomeStayForm))
              .searches
              .hotels
              .destination
              .text,
          'Halifax',
        );
      },
    );

    testWidgets('a non-hotel recent never leaks into hotel suggestions', (
      tester,
    ) async {
      final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
      final services = await _services(recents: recents);
      await recents.add(
        _recent('YYZ-JFK', vertical: 'flight', day: 14, end: null, party: 2),
      );
      await pumpExplore(tester, services);
      await hotelSearch.openDestination(tester);
      expect(find.text('Continue your search'), findsNothing);
      expect(find.textContaining('JFK'), findsNothing);
      expect(recents.entries.single.vertical, 'flight');
    });

    for (final reduced in [false, true]) {
      testWidgets('allowed${reduced ? ' under reduced motion' : ''}: a search '
          'is kept only once its results have finished pushing, so Explore '
          'does not change under the transition', (tester) async {
        final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
        final services = await _services(recents: recents);
        await pumpExplore(tester, services, reduced: reduced);
        await hotelSearch.enterDestination(tester, 'Belize');
        final action = find.text('Search hotels');
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        await tester.tap(action);
        // The answer arrives and the results route starts to push.
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1));
        expect(find.byType(HotelResultsPage), findsOneWidget);
        if (!reduced) {
          // Mid-transition: nothing kept, so Explore shows no new rows.
          await tester.pump(const Duration(milliseconds: 100));
          expect(recents.entries, isEmpty);
          expect(find.text('Continue your search'), findsNothing);
        }
        await tester.pumpAndSettle();
        expect(recents.entries.single.place, 'Belize');
      });
    }

    // PM decision 121: Search opens the results at once, and a failure
    // shows there; a search is kept only once it has answered.
    testWidgets('denied: a search that fails is not kept, though its results '
        'open to show the failure; one sent from the sheet over results is '
        'kept as soon as it answers', (tester) async {
      final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
      final hotels = FakeHotelsRepository(
        (_) async => throw TravelFailure.fromResponse(500, {
          'error': {'code': 'INTERNAL', 'message': 'x'},
        }),
      );
      final services = await _services(recents: recents, hotels: hotels);
      await pumpExplore(tester, services);
      await hotelSearch.enterDestination(tester, 'Belize');
      await hotelSearch.search(tester);
      expect(find.byType(HotelResultsPage), findsOneWidget);
      expect(
        find.text('This action could not be completed. Try again.'),
        findsOneWidget,
      );
      expect(recents.entries, isEmpty);

      hotels.handler = (_) async => [hotelOffer];
      await hotelSearch.search(tester);
      expect(find.byType(HotelResultsPage), findsOneWidget);
      expect([for (final e in recents.entries) e.place], ['Belize']);
      // The ticket sheet over the results: Explore is covered, so the new
      // search is kept as soon as it answers.
      await hotelSearch.enterDestination(tester, 'Lisbon');
      final again = find.text('Search hotels').last;
      await tester.ensureVisible(again);
      await tester.tap(again);
      await tester.pump();
      await tester.pump();
      expect(recents.entries.first.place, 'Lisbon');
      await tester.pumpAndSettle();
    });
  });

  group('recent searches never outlive the install (decision 102)', () {
    Future<String?> stored() =>
        const FlutterSecureStorage().read(key: RecentSearches.storageKey);

    test('allowed: the first run after an install clears what the store '
        'still holds, then leaves its mark', () async {
      FlutterSecureStorage.setMockInitialValues({
        RecentSearches.storageKey:
            '[{"vertical":"hotel","place":"Whistler","start":"2027-02-06",'
            '"end":"2027-02-08","party":2}]',
      });
      final marker = _Marker();
      final recents = RecentSearches(
        clock: () => DateTime(2027, 1, 7, 9),
        installMarker: marker,
      );
      expect(await recents.load(), isEmpty);
      expect(await stored(), isNull);
      expect(marker.marked, isTrue);
      // Checked once per launch.
      await recents.load();
      expect(marker.checks, 1);
    });

    test(
      'denied: a later run (the mark is there) keeps the entries, and an '
      'unreadable mark fails safe and clears them (decision 132 (1))',
      () async {
        for (final (marker, kept) in [
          (_Marker(marked: true), ['Halifax']),
          (_Marker(fails: true), <String>[]),
        ]) {
          FlutterSecureStorage.setMockInitialValues({});
          final first = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
          await first.add(_recent('Halifax'));
          final next = RecentSearches(
            clock: () => DateTime(2027, 1, 7, 9),
            installMarker: marker,
          );
          expect([for (final e in await next.load()) e.place], kept);
        }
      },
    );

    test('decision 61 stays: at most five, removable, cleared on every '
        'sign-out, with the install mark in place', () async {
      final transport = FakeTransport();
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      final recents = RecentSearches(
        clock: () => DateTime(2027, 1, 7, 9),
        clearOnSignOut: session,
        installMarker: _Marker(marked: true),
      );
      for (final place in ['A', 'B', 'C', 'D', 'E', 'F']) {
        await recents.add(_recent(place));
      }
      expect(recents.entries, hasLength(RecentSearches.limit));
      await recents.remove(recents.entries.first);
      expect(recents.entries, hasLength(RecentSearches.limit - 1));
      transport.on('DELETE', '/v1/session', (_) => <String, dynamic>{});
      await session.signOut();
      await pumpEventQueue();
      expect(recents.entries, isEmpty);
      expect(await stored(), isNull);
    });

    test('the mark is a file in the app\'s own storage outside backups', () {
      expect(
        installMarkerPath(
          android: true,
          ios: false,
          temp: '/data/user/0/app.djl.travel/code_cache',
        ),
        '/data/user/0/app.djl.travel/no_backup/djl.install-marker',
      );
      expect(
        installMarkerPath(
          android: true,
          ios: false,
          temp: '/data/user/0/app.djl.travel/cache/',
        ),
        '/data/user/0/app.djl.travel/no_backup/djl.install-marker',
      );
      expect(
        installMarkerPath(
          android: false,
          ios: true,
          home: '/var/mobile/Containers/Data/Application/X',
        ),
        '/var/mobile/Containers/Data/Application/X/Library/'
        'Application Support/djl.install-marker',
      );
      // Denied: no app-private place known, so no mark and nothing cleared.
      expect(
        installMarkerPath(android: true, ios: false, temp: '/data/local/tmp'),
        isNull,
      );
      expect(installMarkerPath(android: false, ios: true, home: ''), isNull);
      expect(
        installMarkerPath(android: false, ios: false, home: '/Users/x'),
        isNull,
      );
      expect(FileInstallMarker.forPlatform(), isNull);
    });

    test('a file mark is absent until marked, then present', () async {
      final dir = await Directory.systemTemp.createTemp('djl-marker');
      addTearDown(() => dir.delete(recursive: true));
      final marker = FileInstallMarker(
        File('${dir.path}/no_backup/${FileInstallMarker.fileName}'),
      );
      expect(await marker.present(), isFalse);
      await marker.mark();
      expect(await marker.present(), isTrue);
    });

    test('Android backups and device transfers leave the secure storage out '
        'and change nothing else', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      expect(manifest, contains('android:allowBackup="false"'));
      expect(
        manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );
      expect(
        manifest,
        contains('android:fullBackupContent="@xml/backup_rules"'),
      );
      const files = [
        'FlutterSecureStorage.xml',
        'FlutterSecureKeyStorage.xml',
        'FlutterSecureStorageConfiguration.xml',
        'FlutterSecureStorageConfiguration:FlutterSecureStorage.xml',
      ];
      final extraction = File(
        'android/app/src/main/res/xml/data_extraction_rules.xml',
      ).readAsStringSync();
      for (final section in ['cloud-backup', 'device-transfer']) {
        final body = RegExp(
          '<$section>([\\s\\S]*?)</$section>',
        ).firstMatch(extraction)!.group(1)!;
        for (final file in files) {
          expect(
            body,
            contains('<exclude domain="sharedpref" path="$file" />'),
            reason: '$section $file',
          );
        }
        // Denied: nothing else is excluded, and no include narrows the rest.
        expect(RegExp('<exclude').allMatches(body), hasLength(files.length));
        expect(body, isNot(contains('<include')));
      }
      final backup = File(
        'android/app/src/main/res/xml/backup_rules.xml',
      ).readAsStringSync();
      for (final file in files) {
        expect(
          backup,
          contains('<exclude domain="sharedpref" path="$file" />'),
        );
      }
      expect(RegExp('<exclude').allMatches(backup), hasLength(files.length));
      expect(backup, isNot(contains('<include')));
    });
  });

  // ---------------------------------------------------------------------
  // Explore boards: "Fly from Canada" and "Pick up a car where you land".
  // ---------------------------------------------------------------------
  group('Explore Flights and Cars boards (mobile.md 6.4)', () {
    Future<void> pumpExplore(WidgetTester tester, AppServices services) async {
      _size(tester, const Size(430, 6000));
      // A fresh Explore for each set of services.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(body: ExplorePage(services: services)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'sample flights are quoted only for the active origin and never duplicated',
      (tester) async {
        final browse = FakeHomeBrowse(fares: () async => sampleFares);
        await pumpExplore(tester, await _services(browse: browse));
        expect(browse.fareCalls, 1);
        expect(find.text('Sample flights'), findsOneWidget);
        expect(
          find.text('Test fares only. One way, one traveler in economy.'),
          findsOneWidget,
        );
        for (final to in ['YVR', 'LHR', 'JFK']) {
          expect(find.byKey(ValueKey('fare-$to')), findsOneWidget);
          expect(routeText('YYZ → $to'), findsOneWidget);
        }
        expect(find.byKey(const ValueKey('fare-HND')), findsNothing);
        expect(find.byKey(const ValueKey('fare-CDG')), findsNothing);
        expect(find.text('USD 318.40'), findsOneWidget);
        expect(find.text('Search flights'), findsNothing);
        await tester.pumpAndSettle();
        expect(browse.fareCalls, 1);
      },
    );

    test(
      'the basis line follows the loaded fare instead of a fixed date',
      () async {
        final source = HomeFaresSource(
          browse: FakeHomeBrowse(),
          clock: () => DateTime(2027, 1, 7, 9),
        );
        addTearDown(source.dispose);
        await source.load();
        expect(source.basis, HomeSamples.faresLineOn(DateTime(2027, 2, 7)));
      },
    );

    testWidgets(
      'fare skeletons present one accessible loading state and no purchase',
      (tester) async {
        final answer = Completer<List<Offer>>();
        final browse = FakeHomeBrowse(fares: () => answer.future);
        _size(tester, const Size(430, 6000));
        final services = await _services(browse: browse);
        await tester.pumpWidget(
          TestApp(
            services: services,
            home: Scaffold(body: ExplorePage(services: services)),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.bySemanticsLabel('Loading fares'), findsOneWidget);
        expect(find.byType(SkeletonBlock), findsWidgets);
        expect(find.byKey(const ValueKey('fare-YVR')), findsNothing);
        answer.complete(sampleFares);
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Loading fares'), findsNothing);
        expect(find.byKey(const ValueKey('fare-YVR')), findsOneWidget);
      },
    );

    testWidgets(
      'a failed feed offers retry, empty answers and expired samples show no price',
      (tester) async {
        final failing = FakeHomeBrowse(
          fares: () async => throw StateError('offline'),
        );
        await pumpExplore(tester, await _services(browse: failing));
        expect(find.text('Retry fares'), findsOneWidget);
        expect(find.textContaining('USD '), findsNothing);
        failing.fares = () async => sampleFares;
        await tester.tap(find.text('Retry fares'));
        await tester.pumpAndSettle();
        expect(failing.fareCalls, 2);
        expect(find.byKey(const ValueKey('fare-JFK')), findsOneWidget);
        await pumpExplore(
          tester,
          await _services(browse: FakeHomeBrowse(fares: () async => [])),
        );
        expect(find.text('Sample flights'), findsNothing);
        expect(find.text('Retry fares'), findsNothing);
        final late = FakeHomeBrowse(fares: () async => sampleFares);
        await pumpExplore(
          tester,
          await _services(browse: late, today: DateTime(2027, 2, 7, 9)),
        );
        expect(late.fareCalls, 0);
        expect(find.text('Sample flights'), findsNothing);
      },
    );

    testWidgets(
      'preview is read only, then checks the quoted route once even across early Back',
      (tester) async {
        final answer = Completer<List<Offer>>();
        final flights = FakeFlightsRepository((_) => answer.future);
        final browse = FakeHomeBrowse(fares: () async => sampleFares);
        await pumpExplore(
          tester,
          await _services(browse: browse, flights: flights),
        );
        Future<void> choose(String to) async {
          await tester.tap(find.byKey(ValueKey('fare-$to')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          expect(find.text('Check flights'), findsOneWidget);
          if (to == 'JFK') expect(flights.searches, isEmpty);
          await tester.tap(find.text('Check flights'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 800));
          await tester.pump(const Duration(milliseconds: 600));
        }

        await choose('JFK');
        expect(find.byType(FlightResultsPage), findsOneWidget);
        final sent = flights.searches.single;
        expect(sent.origin, 'YYZ');
        expect(sent.destination, 'JFK');
        expect(sent.depart, HomeSamples.fareDate);
        expect(sent.returnDate, isNull);
        expect(sent.passengers, 1);
        await tester.pageBack();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 800));
        await choose('YVR');
        expect(flights.searches, hasLength(1));
        answer.complete([]);
        await tester.pumpAndSettle();
      },
    );

    Future<void> pumpCars(WidgetTester t, AppServices services) async {
      _size(t, const Size(430, 4000));
      await t.pumpWidget(
        TestApp(
          services: services,
          home: HomeShell(services: services),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(vertical('Cars'));
      await t.pumpAndSettle();
      await t.tap(cell('Pick-up'));
      await t.pumpAndSettle();
    }

    testWidgets('the car picker lists the actual counters grouped by country', (
      t,
    ) async {
      await pumpCars(t, await _services());
      expect(
        HomeSamples.countersIntro(rentalLocations),
        startsWith('Eight airport counters in four countries.'),
      );
      for (final country in ['Canada', 'Belize', 'United States']) {
        expect(find.text(country), findsOneWidget, reason: country);
      }
      for (final counter in rentalLocations) {
        expect(find.text(counter.label), findsWidgets, reason: counter.code);
      }
    });

    testWidgets(
      'a counter fills the Cars ticket and stays locked until search finishes',
      (t) async {
        final answer = Completer<List<Offer>>();
        final cars = FakeCarsRepository((_) => answer.future);
        await pumpCars(t, await _services(cars: cars));
        await t.tap(find.text('London Heathrow Airport'));
        await t.pumpAndSettle();
        expect(cell('Pick-up · LHR'), findsOneWidget);
        await t.tap(find.text('Search cars'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 800));
        expect(cars.searches, hasLength(1));
        await t.pageBack();
        await t.pump();
        await t.pump(const Duration(milliseconds: 700));
        expect(t.widget<CompactField>(cell('Pick-up')).onTap, isNull);
        expect(cell('Pick-up · LHR'), findsOneWidget);
        answer.complete([]);
        await t.pumpAndSettle();
        expect(t.widget<CompactField>(cell('Pick-up')).onTap, isNotNull);
      },
    );

    testWidgets(
      'a restricted counter catalog cannot select a missing counter',
      (t) async {
        final counters = rentalLocations.take(2).toList();
        await pumpCars(t, await _services(cars: _Counters(counters)));
        expect(
          HomeSamples.countersIntro(counters),
          startsWith('Two airport counters in one country.'),
        );
        for (final item in counters) {
          expect(find.text(item.label), findsWidgets);
        }
        expect(find.text(rentalLocations[2].label), findsNothing);
      },
    );

    test('the intro spells counts as the web does, and past twelve in '
        'figures', () {
      expect(
        HomeSamples.countersIntro(rentalLocations.take(1).toList()),
        startsWith('One airport counter in one country.'),
      );
      final many = [
        for (var i = 0; i < 13; i++)
          RentalLocation(
            'X$i',
            'Airport $i',
            rentalLocations.first.zone,
            'C$i',
          ),
      ];
      expect(
        HomeSamples.countersIntro(many),
        startsWith('13 airport counters in 13 countries.'),
      );
      expect(
        HomeSamples.faresLine,
        HomeSamples.faresLineOn(DateTime(2027, 2, 6)),
      );
    });
  });
}

/// A stateful child for the bleed list: a tap counts.
class _Counter extends StatefulWidget {
  const _Counter({super.key});

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => _count++),
    child: SizedBox(height: 40, child: Text('$_count')),
  );
}
