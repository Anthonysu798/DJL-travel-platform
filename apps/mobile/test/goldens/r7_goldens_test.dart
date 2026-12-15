// R7 goldens (PM decision 127, items 1 and 6), on the iPhone 17 Pro and the
// Android phone at 100% and 200% text. Real widgets, synthetic data, Geist
// loaded through the harness:
//
// * the receipt with a failed status refresh: its notice docked at the
//   bottom over the page, above the home indicator or the navigation bar,
//   the title and the ledger where they always are (the booking reference
//   inked in place as in every golden, its label and Copy in view, PM
//   decision 130 (9)); and the same receipt scrolled to its end, "Booking help" clear
//   of the notice;
// * flight results whose first search failed: the notice under the
//   reserved updating slot, spaced as on the hotel and car results.
//
// Update with:
//   flutter test test/goldens/r7_goldens_test.dart --update-goldens
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/trips/presentation/widgets/receipt_parts.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/r6_text_scan_test.dart' show scanServices;
import '../features/trips/trip_fixtures.dart';
import '../support/fakes.dart';
import 'harness.dart';
import 'reference_mask.dart' show isInked;

DateTime _now() => DateTime(2027, 1, 7, 9);

const _offline = TravelFailure('offline', uncertain: true);

/// [route] as the app's router builds it.
Route<dynamic> _route(AppRoute<Object?> route) => AppRouter.onGenerateRoute(
  RouteSettings(name: route.path, arguments: route),
)!;

/// [route] pushed over a blank page in the app's router, so it shows its
/// Back, compared with `r7/<device>/<name>_<reader>.png`.
Future<void> _pushed(
  WidgetTester tester, {
  required String name,
  required Device device,
  required Reader reader,
  required AppServices services,
  required AppRoute<Object?> route,
  Future<void> Function(WidgetTester tester)? prepare,
  bool compare = true,
}) => shootScreen(
  tester,
  path: 'r7/${device.name}/${name}_${reader.tag}.png',
  device: device,
  reader: reader,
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
  compare: compare,
);

/// The receipt scrolled to its end.
Future<void> _toEnd(WidgetTester tester) async {
  final page = tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position;
  page.jumpTo(page.maxScrollExtent);
  await tester.pumpAndSettle();
}

/// What each receipt golden does to the settled screen before the harness
/// masks its booking reference and compares it.
final Map<String, Future<void> Function(WidgetTester tester)> _receiptShots = {
  // The harness inks the reference in place (PM decisions 128 (2) and 130
  // (9)): its label and Copy stay in view, under the docked notice too.
  'receipt_refresh_failure': (_) async {},
  'receipt_refresh_failure_end': _toEnd,
};

/// The Ink boxes drawn over the screen (a mask laid over it, not the
/// reference's own inked text).
Iterable<Rect> _inkBoxes(WidgetTester tester) => find
    .byWidgetPredicate((w) => w is ColoredBox && w.color == DjlColor.ink)
    .evaluate()
    .where((e) {
      final above = <Widget>[];
      e.visitAncestorElements((a) {
        above.add(a.widget);
        return above.length < 2;
      });
      // A box laid over the screen: Positioned > IgnorePointer > ColoredBox.
      return above.length == 2 &&
          above[0] is IgnorePointer &&
          above[1] is Positioned;
    })
    .map((e) => tester.getRect(find.byElementPredicate((x) => x == e)));

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final device in devices) {
    for (final scale in const [1.0, 2.0]) {
      final reader = Reader(textScale: scale);
      group('${device.name} at ${reader.tag}%', () {
        testWidgets('the receipt with its refresh failure docked', (
          tester,
        ) async {
          final services = await scanServices(
            trips: FakeTripsRepository(onGet: (_) async => throw _offline),
          );
          await _pushed(
            tester,
            name: 'receipt_refresh_failure',
            device: device,
            reader: reader,
            services: services,
            route: ReceiptRoute(stayTrip()),
            prepare: _receiptShots['receipt_refresh_failure'],
          );
        });

        testWidgets('the receipt\'s end, clear of the docked notice', (
          tester,
        ) async {
          final services = await scanServices(
            trips: FakeTripsRepository(onGet: (_) async => throw _offline),
          );
          await _pushed(
            tester,
            name: 'receipt_refresh_failure_end',
            device: device,
            reader: reader,
            services: services,
            route: ReceiptRoute(stayTrip()),
            prepare: _receiptShots['receipt_refresh_failure_end'],
          );
        });

        // PM decision 130 (9): the R7 goldens mask the booking reference as
        // every other golden does: its text inked in place, with the label
        // and Copy in view and nothing laid over the screen.
        for (final shot in _receiptShots.entries) {
          testWidgets('${shot.key}: the reference is inked in place; '
              '"Booking reference" and Copy stay in view', (tester) async {
            final services = await scanServices(
              trips: FakeTripsRepository(onGet: (_) async => throw _offline),
            );
            await _pushed(
              tester,
              name: shot.key,
              device: device,
              reader: reader,
              services: services,
              route: ReceiptRoute(stayTrip()),
              prepare: shot.value,
              compare: false,
            );
            final boxes = _inkBoxes(tester).toList();
            expect(
              boxes,
              isEmpty,
              reason: 'no Ink box is laid over the screen',
            );
            // Scrolled to its end at large text, the receipt may no longer
            // build the reference: then nothing is left to mask.
            if (find.byType(ReferenceBlock).evaluate().isEmpty) return;
            final reference = find.descendant(
              of: find.byKey(ReferenceBlock.textKey),
              matching: find.byType(RichText),
            );
            expect(reference, findsWidgets);
            for (final element in reference.evaluate()) {
              final paragraph = element.renderObject! as RenderParagraph;
              expect(isInked(paragraph.text), isTrue);
            }
            for (final words in ['Booking reference', 'Copy']) {
              final rect = tester.getRect(
                find.descendant(
                  of: find.byType(ReferenceBlock),
                  matching: find.text(words),
                ),
              );
              expect(
                boxes.where((box) => box.overlaps(rect)),
                isEmpty,
                reason: '"$words" stays in view',
              );
            }
          });
        }

        testWidgets('flight results whose first search failed', (tester) async {
          final services = await scanServices();
          final search = FlightSearchController(
            repository: FakeFlightsRepository((_) async => throw _offline),
            clock: _now,
          )..chooseDates(depart: DateTime(2027, 1, 10));
          addTearDown(search.dispose);
          await search.search();
          await _pushed(
            tester,
            name: 'flight_results_failure',
            device: device,
            reader: reader,
            services: services,
            route: FlightResultsRoute(search),
          );
        });
      });
    }
  }
}
