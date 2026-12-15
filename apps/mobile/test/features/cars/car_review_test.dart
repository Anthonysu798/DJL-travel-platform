// P3 review fixes (mobile.md 6.9, 6.15, 7.2): the results title names the
// route and follows a new search, offline failures read in the Warning tone
// with the wifi-off glyph, the dates and times sheet opens on the month (or
// on the times) at large text, and the vehicle detail's rail runs from the
// pick-up dot to the drop-off dot. Allowed and denied paths for each.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_details.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/car_search_driver.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import 'car_catalog.dart';

const _title = 'Rental cars at Toronto Pearson Airport';

const _offline = TravelFailure('offline', uncertain: true);

final _serverError = TravelFailure.fromResponse(503, {
  'error': {'code': 'SERVICE_UNAVAILABLE', 'message': 'x'},
});

void main() {
  late FakeCarsRepository cars;

  Future<void> pumpTicket(
    WidgetTester tester, {
    FakeCarsRepository? repository,
    Size size = const Size(420, 3200),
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
        home: Scaffold(
          body: CarsPage(repository: cars, clock: services.clock),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  InlineNotice notice(WidgetTester tester, String message) =>
      tester.widget<InlineNotice>(find.widgetWithText(InlineNotice, message));

  group('results title', () {
    testWidgets('names the route and the screen', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpTicket(tester);
      await carSearch.search(tester);
      expect(find.text(_title), findsOneWidget);
      expect(
        tester.getSemantics(find.text(_title)),
        containsSemantics(isHeader: true, namesRoute: true),
      );
      semantics.dispose();
    });

    testWidgets('follows a new search from the sheet while it runs, as the '
        'stub does; a re-search keeps it', (tester) async {
      // Searches at Toronto answer at once; the search at Vancouver waits.
      final waiting = Completer<List<Offer>>();
      await pumpTicket(
        tester,
        repository: FakeCarsRepository(
          (request) => request.pickup.code == 'YVR'
              ? waiting.future
              : Future.value(carCatalog),
        ),
      );
      await carSearch.search(tester);
      // Denied: a re-search on the same pick-up leaves the title alone.
      await tester.tap(chip('Free cancellation only'));
      await tester.pumpAndSettle();
      expect(find.text(_title), findsOneWidget);

      // Allowed: a new search for another pick-up names it while it runs.
      await carSearch.openTicket(tester);
      await tester.tap(cell('Pick-up · YYZ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vancouver International Airport'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search cars'));
      await tester.pump();
      // Three card skeletons, as hotels and flights draw (PM decision 125).
      expect(find.byType(Skeleton), findsNWidgets(3));
      expect(
        find.text('Rental cars at Vancouver International Airport'),
        findsOneWidget,
      );
      expect(find.text(_title), findsNothing);
      waiting.complete(const []);
      await tester.pumpAndSettle();
    });
  });

  group('offline', () {
    testWidgets('a search that loses the connection says so in the Warning '
        'tone with the wifi-off glyph', (tester) async {
      await pumpTicket(
        tester,
        repository: FakeCarsRepository((_) => Future.error(_offline)),
      );
      await tester.tap(find.text('Search cars'));
      await tester.pumpAndSettle();
      final shown = notice(tester, _offline.message);
      expect(shown.tone, DjlTone.warning);
      expect(shown.icon, TravelIcons.offline);
    });

    testWidgets('denied: a server error keeps the Error tone and its own '
        'glyph', (tester) async {
      await pumpTicket(
        tester,
        repository: FakeCarsRepository((_) => Future.error(_serverError)),
      );
      await tester.tap(find.text('Search cars'));
      await tester.pumpAndSettle();
      final shown = notice(tester, _serverError.message);
      expect(shown.tone, DjlTone.error);
      expect(shown.icon, isNull);
    });

    testWidgets('a next page that loses the connection keeps the list and '
        'warns under it; a later server error is an error', (tester) async {
      var pages = 0;
      await pumpTicket(
        tester,
        repository: FakeCarsRepository(null, (request, cursor) {
          if (cursor == null) {
            return Future.value(
              OfferPage(items: [freeEconomy], nextCursor: 'next'),
            );
          }
          return Future.error(pages++ == 0 ? _offline : _serverError);
        }),
      );
      await carSearch.search(tester);
      final more = action('Show more cars');
      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('1 car'), findsOneWidget);
      var shown = notice(tester, _offline.message);
      expect(shown.tone, DjlTone.warning);
      expect(shown.icon, TravelIcons.offline);

      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();
      shown = notice(tester, _serverError.message);
      expect(shown.tone, DjlTone.error);
      expect(shown.icon, isNull);
    });
  });

  group('dates and times sheet at 200%', () {
    Future<void> pumpLarge(WidgetTester tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpTicket(tester, size: const Size(402, 874));
    }

    bool onScreen(WidgetTester tester, Finder finder) {
      final rect = tester.getRect(finder);
      return rect.top >= 0 && rect.bottom <= 874;
    }

    Finder rail(String label) =>
        find.byWidgetPredicate((w) => w is SlotRail && w.label == label);

    // PM decision 134 (1) (FAB-1) overrides 130 (3) for the car sheet: from
    // 150% it opens at its top, so the rails show before the calendar.
    testWidgets('opened from a date, it opens at its top with the rails in '
        'view', (tester) async {
      await pumpLarge(tester);
      await carSearch.openDates(tester, 'Drop-off date');
      expect(onScreen(tester, rail('Pick-up time')), isTrue);
      expect(onScreen(tester, rail('Drop-off time')), isTrue);
    });

    testWidgets('opened from a time, the rails stay in view', (tester) async {
      await pumpLarge(tester);
      await carSearch.openDates(tester, 'Drop-off time');
      expect(onScreen(tester, rail('Drop-off time')), isTrue);
      expect(onScreen(tester, find.text('February 2027')), isFalse);
    });
  });

  testWidgets('the vehicle detail rail runs unbroken from the pick-up dot '
      'to the drop-off dot', (tester) async {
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
    final timeline = find.byType(RentalTimeline);
    final rails =
        find
            .descendant(of: timeline, matching: find.byType(CustomPaint))
            .evaluate()
            .where(
              (element) =>
                  '${(element.widget as CustomPaint).painter.runtimeType}' ==
                  '_RailPainter',
            )
            .map((element) {
              final box = element.renderObject! as RenderBox;
              return box.localToGlobal(Offset.zero) & box.size;
            })
            .where((rect) => rect.height > 0)
            .toList()
          ..sort((a, b) => a.top.compareTo(b.top));
    expect(rails, hasLength(greaterThanOrEqualTo(2)));
    for (var i = 1; i < rails.length; i++) {
      // Each piece starts where the one above it ends, or past one dot.
      expect(rails[i].top - rails[i - 1].bottom, lessThanOrEqualTo(10.5));
    }
    double middle(String text) => tester
        .getCenter(find.descendant(of: timeline, matching: find.text(text)))
        .dy;
    expect(rails.first.top, lessThan(middle('Pick-up') + 8));
    expect(rails.last.bottom, greaterThan(middle('Drop-off') - 8));
  });
}
