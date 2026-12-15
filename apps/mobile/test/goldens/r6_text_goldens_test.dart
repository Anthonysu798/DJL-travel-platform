// R6 text step goldens (PM decision 124 and the 200% rules it restates):
// the surfaces the device reviews found breaking the rules beyond 200%, on
// the iPhone 17 Pro at AX5 (a 3.1 text scale) and the Android phone at
// 200%. Real widgets, synthetic data, Geist loaded through the harness:
//
// * Explore's "Continue planning" rows: a line breaks after a " · ",
//   never before it, and never inside a unit;
// * the flight results' search capsule and first card: "YYZ → BZE" whole,
//   the dates and party broken at their dot, the capsule scrolling with
//   the list;
// * the car dates and times sheet with one rule: the rule's whole sentence
//   over Done, the months scrolling above it;
// * a hotel result card: the room line and nightly price kept whole;
// * the receipt's top: the room's words wrap between words (its booking
//   reference masked);
// * the cancellation quote sheet's end: "(Toronto time)" whole.
//
// Update with:
//   flutter test test/goldens/r6_text_goldens_test.dart --update-goldens
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/features/trips/presentation/widgets/receipt_parts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/r6_text_scan_test.dart' show scanServices;
import '../features/trips/trip_fixtures.dart';
import '../support/fakes.dart';
import 'harness.dart';

DateTime _now() => DateTime(2027, 1, 7, 9);

/// The devices and sizes the reviews read: iOS AX5, Android 200%.
const _settings = <(Device, double)>[(iPhone17Pro, 3.1), (androidPhone, 2)];

const _images = <ImageProvider>[
  AssetImage('assets/images/home/hero-cove.webp'),
];

/// [route] as the app's router builds it.
Route<dynamic> _route(AppRoute<Object?> route) => AppRouter.onGenerateRoute(
  RouteSettings(name: route.path, arguments: route),
)!;

/// [route] pushed over a blank page in the app's router, so it shows its
/// Back, compared with `r6/<device>/<name>.png`.
Future<void> _pushed(
  WidgetTester tester, {
  required String name,
  required Device device,
  required double scale,
  required AppServices services,
  required AppRoute<Object?> route,
  Future<void> Function(WidgetTester tester)? prepare,
}) => shootScreen(
  tester,
  path: 'r6/${device.name}/$name.png',
  device: device,
  reader: Reader(textScale: scale),
  screen: AppScope(
    services: services,
    child: Navigator(
      onGenerateRoute: (settings) => settings.name == '/'
          ? MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink())
          : AppRouter.onGenerateRoute(settings),
      onGenerateInitialRoutes: (_, _) => [
        MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
        _route(route),
      ],
    ),
  ),
  prepare: prepare,
);

/// Brings [finder] to the top of its scroll view.
Future<void> _toTop(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .hitTestable()
          .first,
    );
  }
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: .02);
  await tester.pumpAndSettle();
}

/// Covers every booking reference on screen with an Ink box, so a kept
/// image never shows one.
Future<void> _maskReferences(WidgetTester tester) async {
  final overlay = tester.state<OverlayState>(find.byType(Overlay).first);
  for (final element in find.byType(ReferenceBlock).evaluate()) {
    final rect = tester.getRect(find.byElementPredicate((e) => e == element));
    overlay.insert(
      OverlayEntry(
        builder: (_) => Positioned.fromRect(
          rect: rect,
          child: const IgnorePointer(child: ColoredBox(color: DjlColor.ink)),
        ),
      ),
    );
  }
  await tester.pump();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final (device, scale) in _settings) {
    group('${device.name} at ${(scale * 100).round()}%', () {
      testWidgets('Explore, "Continue planning"', (tester) async {
        final services = await scanServices();
        await shootScreen(
          tester,
          path: 'r6/${device.name}/explore_continue.png',
          device: device,
          reader: Reader(textScale: scale),
          images: _images,
          screen: AppScope(
            services: services,
            child: HomeShell(services: services),
          ),
          prepare: (tester) => _toTop(tester, find.text('Continue planning')),
        );
      });

      testWidgets('flight results, the capsule and the first card', (
        tester,
      ) async {
        final services = await scanServices();
        // The fixture fares' own date, so the capsule reads the search that
        // listed them (PM decision 129 (18)).
        final search = FlightSearchController(
          repository: services.flights,
          clock: _now,
        )..chooseDates(depart: DateTime(2027, 2, 7));
        addTearDown(search.dispose);
        await search.search();
        await _pushed(
          tester,
          name: 'flight_results_capsule',
          device: device,
          scale: scale,
          services: services,
          route: FlightResultsRoute(search),
        );
      });

      testWidgets('car dates and times with one rule', (tester) async {
        final services = await scanServices();
        final search =
            CarSearchController(repository: services.cars, clock: _now)
              ..chooseDate(pickup: true, selection: DateTime(2027, 1, 7))
              ..chooseDate(pickup: false, selection: DateTime(2027, 1, 7))
              ..setTime(pickup: true, value: '07:30')
              ..setTime(pickup: false, value: '07:00');
        addTearDown(search.dispose);
        await shootScreen(
          tester,
          path: 'r6/${device.name}/car_dates_rule.png',
          device: device,
          reader: Reader(textScale: scale),
          screen: AppScope(
            services: services,
            child: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () =>
                      showRentalDatesSheet(context, search, pickup: true),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
          prepare: (tester) async {
            await tester.tap(find.text('Open'));
            await tester.pumpAndSettle();
          },
        );
      });

      testWidgets('a hotel result card', (tester) async {
        final services = await scanServices();
        final search =
            HotelSearchController(repository: services.hotels, clock: _now)
              ..setDestination('Toronto')
              ..chooseRange(
                checkIn: DateTime(2027, 1, 9),
                checkOut: DateTime(2027, 1, 11),
              );
        addTearDown(search.dispose);
        await search.search();
        await _pushed(
          tester,
          name: 'hotel_result_card',
          device: device,
          scale: scale,
          services: services,
          route: HotelResultsRoute(search),
          prepare: (tester) => _toTop(tester, find.text('The Harbourfront')),
        );
      });

      testWidgets('the receipt\'s top', (tester) async {
        final services = await scanServices(
          trips: FakeTripsRepository(onGet: (_) async => stayTrip()),
        );
        await _pushed(
          tester,
          name: 'receipt_top',
          device: device,
          scale: scale,
          services: services,
          route: ReceiptRoute(stayTrip()),
          prepare: _maskReferences,
        );
      });

      testWidgets('the cancellation quote sheet\'s end', (tester) async {
        final stay = stayTrip();
        final issued = DateTime.utc(2027, 1, 7, 14);
        final quote = stayQuote(
          expiresAt: issued.add(const Duration(minutes: 5)).toIso8601String(),
        );
        expect(quote.feeMinor + quote.refundMinor, stay.totalMinor);
        expect(quote.deadlineAt, stay.details['cancellationDeadlineAt']);
        final services = await scanServices(
          today: issued,
          trips: FakeTripsRepository(
            onGet: (_) async => stay,
            onCancellationQuote: (_) async => quote,
          ),
        );
        await _pushed(
          tester,
          name: 'cancellation_quote_end',
          device: device,
          scale: scale,
          services: services,
          route: ReceiptRoute(stay),
          prepare: (tester) async {
            await _toTop(tester, find.text('Review cancellation'));
            await tester.tap(find.text('Review cancellation'));
            await tester.pumpAndSettle();
            // The sheet's own scroll, to its end.
            final scroll = tester
                .state<ScrollableState>(
                  find
                      .descendant(
                        of: find.byType(BottomSheet),
                        matching: find.byWidgetPredicate(
                          (widget) =>
                              widget is Scrollable &&
                              widget.axisDirection == AxisDirection.down,
                        ),
                      )
                      .first,
                )
                .position;
            scroll.jumpTo(scroll.maxScrollExtent);
            await tester.pumpAndSettle();
            await _maskReferences(tester);
          },
        );
      });
    });
  }
}
