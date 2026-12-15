// Round 9, lane E: Explore, hotels, flights and the shared ui they use (PM
// decision 132, items 7, 8, 9, 10, 12, 13, 14, 15, 17, 20 and 21).
//
// (7)  units stay together: the fare-detail layover chip ("1 h 35 min"),
//      the zone labels ("Toronto time") and the Explore board basis line
//      ("Feb 6, 2027");
// (8)  a "Continue your search" row gives the place name the row's room;
// (9)  the dates sheet never shows a clipped sliver of calendar digits at
//      the top of its fields;
// (10) the ticket's error line is scrolled into view above what floats
//      over the page's foot, and announced;
// (12) two-digit calendar days keep a visible gap at large text;
// (13) the Flights ticket's route line keeps its dashes at 100%;
// (14) a fare's route line draws in once, from the left, as it first
//      paints after a search; never again on rebuild or remount; static
//      under reduced motion;
// (15) the results skeletons are in the pushed page's first frame, and no
//      frame between skeleton and first card is empty;
// (17) focus given back to a chip by a touch leaves no focus ring;
// (20) the carried category pill never passes over the incoming title;
//      Explore keeps the traveler's view when a recent row is added while
//      results are open; the vertical switch never empties the ticket area;
// (21) the Explore lead uses a DjlType role.
//
// iOS and Android, at 100% and 200% (and AX5 3.12 where text is involved),
// with animations on and with disableAnimations where motion is involved.
// Synthetic data only.
import 'dart:async';
import 'dart:math' as math;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/features/flights/data/flights_repository.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/flights/presentation/widgets/fare_view.dart';
import 'package:djl_travel/features/home/data/home_browse.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_stay_form.dart';
import '../guide_journey_test.dart' show sample;
import '../goldens/harness.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import 'home/fake_home_browse.dart';

const _platforms = [TargetPlatform.iOS, TargetPlatform.android];

String _name(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? 'iOS' : 'Android';

String _pct(double scale) => '${(scale * 100).round()}%';

/// The golden devices' screens.
Size _screen(TargetPlatform platform) => platform == TargetPlatform.iOS
    ? const Size(402, 874)
    : const Size(411, 914);

/// The text sizes each text rule is checked at: 100%, 200% and, on iOS,
/// AX5 (312%).
List<double> _scales(TargetPlatform platform) => [
  1,
  2,
  if (platform == TargetPlatform.iOS) 3.12,
];

void _view(WidgetTester tester, Size size, {double bottom = 0}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  final padding = FakeViewPadding(bottom: bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
}

/// [home] in the app's theme on [platform] at [scale], with [reduced] as
/// disableAnimations.
Widget _app(
  Widget home, {
  required TargetPlatform platform,
  double scale = 1,
  bool reduced = false,
  AppServices? services,
  GlobalKey<NavigatorState>? navigator,
}) {
  final app = MaterialApp(
    navigatorKey: navigator,
    theme: travelAppTheme(platform: platform),
    onGenerateRoute: AppRouter.onGenerateRoute,
    onUnknownRoute: AppRouter.onUnknownRoute,
    builder: (context, page) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        disableAnimations: reduced,
        supportsAnnounce: true,
      ),
      child: page!,
    ),
    home: home,
  );
  return services == null ? app : AppScope(services: services, child: app);
}

Future<AppServices> _services({
  FakeHotelsRepository? hotels,
  FakeFlightsRepository? flights,
  RecentSearches? recents,
}) async {
  final base = testServices(
    await testSession(),
    hotels: hotels,
    flights: flights,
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
    homeBrowse: FakeHomeBrowse(),
    recentSearches: recents,
  );
}

/// The paragraph that draws [unit] (its words as written, bound or not),
/// and whether it draws it on more than one line.
bool _splits(WidgetTester tester, String unit, {Finder? within}) {
  final words = unit.split(' ').map(RegExp.escape).join('[  ]⁠?');
  final pattern = RegExp(words);
  final paragraphs = tester.renderObjectList<RenderParagraph>(
    within == null
        ? find.byType(RichText)
        : find.descendant(of: within, matching: find.byType(RichText)),
  );
  for (final paragraph in paragraphs) {
    final text = paragraph.text.toPlainText(includeSemanticsLabels: false);
    final match = pattern.firstMatch(text);
    if (match == null) continue;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: match.start, extentOffset: match.end),
    );
    final lines = {for (final box in boxes) box.top.round()};
    return lines.length > 1;
  }
  fail('no paragraph draws "$unit"');
}

/// [finder]'s opacity as drawn: the product of the fades around it, up to
/// (not including) [upTo].
double _opacity(WidgetTester tester, Finder finder, {RenderObject? upTo}) {
  var opacity = 1.0;
  RenderObject? node = tester.renderObject(finder);
  while (node != null && !identical(node, upTo)) {
    if (node is RenderAnimatedOpacity) opacity *= node.opacity.value;
    if (node is RenderOpacity) opacity *= node.opacity;
    if (node is RenderOffstage && node.offstage) return 0;
    node = node.parent;
  }
  return opacity;
}

/// A fare with a layover in MIA of 1 h 35 min, from Toronto to Belize.
Map<String, dynamic> _layoverLeg() => {
  'origin': 'YYZ',
  'destination': 'BZE',
  'originLabel': 'Toronto Pearson',
  'destinationLabel': 'Belize City',
  'departureLocal': '2027-02-06T22:30:00',
  'arrivalLocal': '2027-02-07T06:15:00',
  'departureTimeZone': 'America/Toronto',
  'arrivalTimeZone': 'America/Belize',
  'dayOffset': 1,
  'stops': 1,
  'layover': 'MIA',
  'layoverMinutes': 95,
  'durationMinutes': 525,
};

Offer _fare(String id, {int stops = 0, int totalMinor = 44500}) =>
    Offer.fromJson({
      ...flightOffer.toJson(),
      'id': id,
      'title': 'Synthetic Air $id',
      'totalMinor': totalMinor,
      'details': {
        ...flightOffer.details,
        'segments': [
          {
            ...(flightOffer.details['segments'] as List).first
                as Map<String, dynamic>,
            'stops': stops,
            if (stops > 0) 'layover': 'MIA',
            if (stops > 0) 'layoverMinutes': 95,
          },
        ],
      },
    });

void main() {
  setUpAll(() async {
    await loadBrandFonts();
  });

  // ---------------------------------------------------------------------
  // (7) Units stay together.
  // ---------------------------------------------------------------------
  group('132 (7): durations, dates and zones keep their units together', () {
    for (final platform in _platforms) {
      for (final scale in [..._scales(platform), 1.5]) {
        testWidgets('${_name(platform)} at ${_pct(scale)}: the fare-detail '
            'layover chip, the leg duration and the zone labels never split', (
          tester,
        ) async {
          _view(tester, _screen(platform));
          await tester.pumpWidget(
            _app(
              Scaffold(
                body: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DjlSpace.gutter,
                  ),
                  children: [FareTimeline(index: 0, segment: _layoverLeg())],
                ),
              ),
              platform: platform,
              scale: scale,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (final unit in const [
            '1 h 35 min',
            '8 h 45 min',
            'Toronto time',
            'Belize time',
          ]) {
            expect(_splits(tester, unit), isFalse, reason: unit);
          }
          // The chip still reads as written.
          expect(
            find.bySemanticsLabel(RegExp(r'Layover in MIA · 1 h 35 min$')),
            findsOneWidget,
          );
        });
      }

      for (final scale in [..._scales(platform), 1.3, 1.5, 1.65]) {
        testWidgets('${_name(platform)} at ${_pct(scale)}: the "Fly from '
            'Canada" basis line keeps "Feb 6, 2027" whole', (tester) async {
          _view(tester, _screen(platform));
          await tester.pumpWidget(
            _app(
              Scaffold(
                body: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DjlSpace.gutter,
                  ),
                  children: [
                    BoardHead(
                      title: 'Fly from Canada',
                      basis: HomeSamples.faresLineOn(DateTime(2027, 2, 6)),
                    ),
                  ],
                ),
              ),
              platform: platform,
              scale: scale,
            ),
          );
          await tester.pumpAndSettle();
          expect(_splits(tester, 'Feb 6, 2027'), isFalse);
        });
      }
    }
  });

  // ---------------------------------------------------------------------
  // (8) Continue your search: the place gets the row's room.
  // ---------------------------------------------------------------------
  group('132 (8): a recent row keeps a fitting place name whole', () {
    for (final platform in _platforms) {
      for (final scale in [..._scales(platform), 1.5]) {
        for (final place in const ['Vancouver', 'Belize City', 'Toronto']) {
          testWidgets('${_name(platform)} at ${_pct(scale)}: "$place" never '
              'breaks inside a word', (tester) async {
            _view(tester, _screen(platform));
            var restored = 0;
            var removed = 0;
            await tester.pumpWidget(
              _app(
                Scaffold(
                  body: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: DjlSpace.gutter,
                    ),
                    children: [
                      // Explore's Desk panel around the rows.
                      Container(
                        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                        color: DjlColor.desk,
                        child: RecentSearchRow(
                          entry: RecentSearch(
                            vertical: 'hotel',
                            place: place,
                            start: DateTime(2027, 1, 9),
                            end: DateTime(2027, 1, 11),
                            party: 2,
                          ),
                          onTap: () => restored++,
                          onRemove: () => removed++,
                        ),
                      ),
                    ],
                  ),
                ),
                platform: platform,
                scale: scale,
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            for (final word in place.split(' ')) {
              expect(_splits(tester, word), isFalse, reason: word);
            }
            // The units of the dates stay together too.
            expect(_splits(tester, 'Sat, Jan 9'), isFalse);
            // Both buttons still work and read as before.
            await tester.tap(find.bySemanticsLabel(RegExp('^$place, ')));
            await tester.tap(
              find.byTooltip('Remove $place from recent searches'),
            );
            expect((restored, removed), (1, 1));
            final title = tester.getRect(find.text(place));
            final remove = tester.getRect(
              find.byTooltip('Remove $place from recent searches'),
            );
            if (scale == 1) {
              // At 100% the row is laid out as before: the place beside the
              // glyph.
              expect(title.left, greaterThan(40 + DjlSpace.gutter));
            }
            // The place is never drawn under the remove control.
            expect(title.overlaps(remove), isFalse);
          });
        }
      }
    }
  });

  // ---------------------------------------------------------------------
  // (9) The hotel dates sheet: no sliver of digits at the fields' top.
  // ---------------------------------------------------------------------
  group(
    '132 (9): no clipped sliver of calendar digits at the fields\' top',
    () {
      for (final device in devices) {
        for (final scale in [1.0, 1.5, 2.0, if (device.ios) 3.12]) {
          testWidgets('${device.name} at ${_pct(scale)}: the pixel rows at the '
              'top of the scroll are Paper', (tester) async {
            applyDevice(tester, device, Reader(textScale: scale));
            tester.view.physicalSize = device.physical;
            final search =
                HotelSearchController(
                  repository: FakeHotelsRepository(),
                  // December, so the month before the check-in's scrolls under
                  // the fields.
                  clock: () => DateTime(2026, 12, 10, 9),
                )..chooseRange(
                  checkIn: DateTime(2027, 1, 9),
                  checkOut: DateTime(2027, 1, 11),
                );
            addTearDown(search.dispose);
            await tester.pumpWidget(
              themed(
                device,
                Builder(
                  builder: (context) => Center(
                    child: TextButton(
                      onPressed: () =>
                          showStayDatesPicker(context, search, checkOut: false),
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            );
            await tester.tap(find.text('Open'));
            await tester.pumpAndSettle();
            final months = find
                .ancestor(
                  of: find.byType(RangeCalendar).first,
                  matching: find.byType(Scrollable),
                )
                .first;

            Future<void> expectClean(String when) async {
              final top = tester.getRect(months).top * device.ratio;
              final image = await tester.runAsync(
                () => captureImage(find.byType(MaterialApp).evaluate().single),
              );
              final bytes = (await tester.runAsync(() => image!.toByteData()))!;
              final width = image!.width;
              int dark(int y) {
                var count = 0;
                for (
                  var x = (24 * device.ratio).round();
                  x < width - 24 * device.ratio;
                  x++
                ) {
                  final i = (y * width + x) * 4;
                  final sum =
                      bytes.getUint8(i) +
                      bytes.getUint8(i + 1) +
                      bytes.getUint8(i + 2);
                  if (sum < 690) count++;
                }
                return count;
              }

              for (var y = top.floor() - 2; y <= top.ceil() + 1; y++) {
                expect(dark(y), 0, reason: '$when, pixel row $y');
              }
              image.dispose();
            }

            await expectClean('at open');
            // Down, then back up far enough for the fields to float back in
            // whole over the months.
            final fields = find.byKey(hotelDatesFieldsKey);
            final extent = fields.evaluate().isEmpty
                ? 120.0
                : tester
                      .getSize(
                        find
                            .descendant(
                              of: fields,
                              matching: find.byType(ColoredBox),
                            )
                            .first,
                      )
                      .height;
            await tester.drag(months, Offset(0, -(2 * extent + 120)));
            await tester.pumpAndSettle();
            await tester.drag(months, Offset(0, extent + 40));
            await tester.pumpAndSettle();
            await expectClean('after scrolling back');
          });
        }
      }
    },
  );

  // ---------------------------------------------------------------------
  // (10) The ticket's error line: in view above the floating bar, and
  // announced.
  // ---------------------------------------------------------------------
  group('132 (10): the ticket error is scrolled into view and announced', () {
    for (final platform in _platforms) {
      for (final reduced in const [false, true]) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('${_name(platform)} at ${_pct(scale)}'
              '${reduced ? ' (reduced motion)' : ''}: "Enter a destination." '
              'sits above the floating tab bar', (tester) async {
            // The floating capsule's room, as the shell gives it to the
            // page under it.
            const floating = 96.0;
            _view(tester, _screen(platform), bottom: floating);
            final services = await _services();
            await tester.pumpWidget(
              _app(
                HomeShell(services: services),
                platform: platform,
                scale: scale,
                reduced: reduced,
                services: services,
              ),
            );
            await tester.pumpAndSettle();
            tester
                .widget<HomeStayForm>(find.byType(HomeStayForm))
                .searches
                .hotels
                .setDestination('');
            await tester.pumpAndSettle();
            tester.takeAnnouncements();
            final search = find.text('Search hotels');
            await tester.ensureVisible(search);
            await tester.pumpAndSettle();
            // The search action at the foot of the screen, as on the
            // device.
            final scroll = tester
                .state<ScrollableState>(
                  find
                      .descendant(
                        of: find.byType(TravelHome),
                        matching: find.byType(Scrollable),
                      )
                      .first,
                )
                .position;
            final screen = _screen(platform).height;
            final actionBottom = tester.getRect(search).bottom;
            scroll.jumpTo(
              (scroll.pixels - (screen - floating - 12 - actionBottom)).clamp(
                0,
                scroll.maxScrollExtent,
              ),
            );
            await tester.pumpAndSettle();
            await tester.tap(search);
            await tester.pumpAndSettle();
            final error = find.text('Enter a destination.');
            expect(error, findsOneWidget);
            final line = tester.getRect(error);
            expect(
              line.bottom,
              lessThanOrEqualTo(screen - floating + .5),
              reason: 'the line is not under the floating bar',
            );
            expect(line.top, greaterThanOrEqualTo(0));
            // Announced: a live region everywhere, and on iOS spoken too.
            final node = tester.getSemantics(
              find.bySemanticsLabel('Error: Enter a destination.'),
            );
            expect(node.flagsCollection.isLiveRegion, isTrue);
            final spoken = [
              for (final a in tester.takeAnnouncements()) a.message,
            ];
            if (platform == TargetPlatform.iOS) {
              expect(spoken, contains('Error: Enter a destination.'));
            }
          });
        }
      }
    }
  });

  // ---------------------------------------------------------------------
  // (12) Two-digit days keep a visible gap.
  // ---------------------------------------------------------------------
  group('132 (12): two-digit calendar days keep a visible gap', () {
    for (final platform in _platforms) {
      for (final scale in [
        1.0,
        2.0,
        if (platform == TargetPlatform.iOS) 3.12,
      ]) {
        testWidgets('${_name(platform)} at ${_pct(scale)}: neighbouring '
            'numerals stay at least 14 pt apart', (tester) async {
          final screen = _screen(platform);
          _view(tester, screen);
          await tester.pumpWidget(
            _app(
              Scaffold(
                body: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DjlSpace.gutter,
                  ),
                  children: [
                    RangeCalendar(
                      months: [DateTime(2027, 2)],
                      today: DateTime(2027, 1, 7),
                      firstDay: DateTime(2027, 1, 7),
                      lastDay: DateTime(2027, 12, 31),
                      start: DateTime(2027, 2, 6),
                      end: DateTime(2027, 2, 8),
                      onDay: (_) {},
                    ),
                  ],
                ),
              ),
              platform: platform,
              scale: scale,
            ),
          );
          await tester.pumpAndSettle();
          final numerals = <Rect>[
            for (final element
                in find
                    .descendant(
                      of: find.byType(RangeCalendar),
                      matching: find.byWidgetPredicate(
                        (w) =>
                            w is Text &&
                            RegExp(r'^\d+$').hasMatch(w.data ?? ''),
                      ),
                    )
                    .evaluate())
              tester.getRect(find.byWidget(element.widget)),
          ];
          expect(numerals, hasLength(28));
          var pairs = 0;
          for (final a in numerals) {
            for (final b in numerals) {
              if ((a.center.dy - b.center.dy).abs() > 1 || b.left <= a.left) {
                continue;
              }
              // Only the next day on the same week row.
              final between = numerals.where(
                (c) =>
                    (c.center.dy - a.center.dy).abs() <= 1 &&
                    c.left > a.left &&
                    c.left < b.left,
              );
              if (between.isNotEmpty) continue;
              pairs++;
              expect(
                b.left - a.right,
                greaterThanOrEqualTo(14),
                reason: 'between $a and $b',
              );
            }
          }
          expect(pairs, greaterThan(15));
        });
      }
    }
  });

  // ---------------------------------------------------------------------
  // (13) The Flights ticket's route line keeps its dashes.
  // ---------------------------------------------------------------------
  group('132 (13): the Flights ticket route line keeps its dashes at 100%', () {
    for (final platform in _platforms) {
      for (final destination in const ['LHR', 'JFK', 'BZE']) {
        testWidgets('${_name(platform)}: YYZ to $destination', (tester) async {
          _view(tester, _screen(platform));
          final search = FlightSearchController(repository: _NamedAirports())
            ..chooseAirport(outbound: false, code: destination);
          addTearDown(search.dispose);
          await tester.pumpWidget(
            _app(
              Scaffold(
                body: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DjlSpace.gutter,
                  ),
                  children: [FlightSearchForm(search: search)],
                ),
              ),
              platform: platform,
            ),
          );
          await tester.pumpAndSettle();
          final line = find.descendant(
            of: find.byType(RouteHead),
            matching: find.byType(RouteLine),
          );
          expect(line, findsOneWidget);
          final paint = find
              .descendant(of: line, matching: find.byType(CustomPaint))
              .first;
          // Dashes are lines; the plane disc sits over the middle.
          expect(tester.renderObject(paint), paints..line());
          expect(tester.getSize(line).width, greaterThanOrEqualTo(76));
        });
      }
    }
  });

  // ---------------------------------------------------------------------
  // (14) and (15) Results: the route line draws once; skeletons from the
  // first frame; no empty frame before the first card.
  // ---------------------------------------------------------------------
  group('132 (14, 15): results skeletons and the route line draw', () {
    RouteDashPainter painterIn(WidgetTester tester, Finder of) =>
        tester
                .widget<CustomPaint>(
                  find
                      .descendant(
                        of: find
                            .descendant(
                              of: of,
                              matching: find.byType(RouteLine),
                            )
                            .first,
                        matching: find.byType(CustomPaint),
                      )
                      .first,
                )
                .painter!
            as RouteDashPainter;

    for (final platform in _platforms) {
      for (final reduced in const [false, true]) {
        final mode = reduced ? ' (reduced motion)' : '';
        testWidgets('${_name(platform)}$mode: flights from the Home ticket', (
          tester,
        ) async {
          _view(tester, _screen(platform));
          final answer = Completer<List<Offer>>();
          final flights = FakeFlightsRepository((_) => answer.future);
          final services = await _services(flights: flights);
          await tester.pumpWidget(
            _app(
              HomeShell(services: services),
              platform: platform,
              reduced: reduced,
              services: services,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(vertical('Flights'));
          await tester.pumpAndSettle();
          final action = find.text('Search flights');
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          await tester.tap(action);
          // The first frame of the pushed page.
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1));
          final page = find.byType(FlightResultsPage);
          expect(page, findsOneWidget);
          final root = tester.renderObject(page);
          final skeleton = find
              .descendant(of: page, matching: find.byType(SkeletonBlock))
              .first;
          expect(skeleton, findsOneWidget);
          expect(
            _opacity(tester, skeleton, upTo: root),
            1,
            reason: 'the skeletons are drawn in the first frame',
          );
          // The skeleton's line draws in from its first paint (static under
          // reduced motion).
          final first = painterIn(tester, page).progress;
          expect(first, reduced ? 1 : lessThan(.2));
          var drawing = <double>[];
          for (var t = 0; t < 1000; t += 16) {
            await tester.pump(const Duration(milliseconds: 16));
            drawing.add(painterIn(tester, page).progress);
          }
          expect(drawing.last, 1);
          if (!reduced) {
            // Drawn from the left over 600 ms, never back.
            final from = drawing.indexWhere((p) => p > 0);
            final to = drawing.indexWhere((p) => p == 1);
            expect((to - from) * 16, inInclusiveRange(560, 680));
            for (var i = 1; i < drawing.length; i++) {
              expect(drawing[i], greaterThanOrEqualTo(drawing[i - 1]));
            }
          }
          drawing = [];

          // The answer: three fares, one with a stop.
          answer.complete([
            _fare('a'),
            _fare('b', stops: 1, totalMinor: 40000),
            _fare('c', totalMinor: 50000),
          ]);
          await tester.pump();
          var cardSeen = false;
          for (var t = 0; t < 900; t += 16) {
            final cards = find.descendant(
              of: page,
              matching: find.byType(FlightResult),
            );
            final cardOpacity = cards.evaluate().isEmpty
                ? 0.0
                : _opacity(tester, cards.first, upTo: root);
            final skeletons = find.descendant(
              of: page,
              matching: find.byType(SkeletonBlock),
            );
            final skeletonOpacity = skeletons.evaluate().isEmpty
                ? 0.0
                : _opacity(tester, skeletons.first, upTo: root);
            expect(
              math.max(cardOpacity, skeletonOpacity),
              greaterThanOrEqualTo(.5),
              reason: 'no empty frame at $t ms',
            );
            if (!cardSeen && cardOpacity > .01) {
              cardSeen = true;
              // The card's line starts drawing as the card first shows.
              final progress = painterIn(tester, cards.first).progress;
              expect(progress, reduced ? 1 : lessThan(.5));
            }
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(cardSeen, isTrue);
          await tester.pump(const Duration(seconds: 2));
          final cards = find.descendant(
            of: page,
            matching: find.byType(FlightResult),
          );
          for (final card in cards.evaluate()) {
            expect(painterIn(tester, find.byWidget(card.widget)).progress, 1);
          }
          // A rebuild and a remount never draw it again.
          await tester.tap(find.widgetWithText(FilterChip, 'Lowest total'));
          await tester.pump();
          await tester.tap(find.widgetWithText(FilterChip, 'Nonstop'));
          await tester.pump();
          await tester.tap(find.widgetWithText(FilterChip, 'Nonstop'));
          await tester.pump();
          for (final card
              in find
                  .descendant(of: page, matching: find.byType(FlightResult))
                  .evaluate()) {
            expect(painterIn(tester, find.byWidget(card.widget)).progress, 1);
          }
          await tester.pumpAndSettle();
        });

        testWidgets('${_name(platform)}$mode: hotels from the Home ticket', (
          tester,
        ) async {
          _view(tester, _screen(platform));
          final answer = Completer<List<Offer>>();
          final hotels = FakeHotelsRepository((_) => answer.future);
          final services = await _services(hotels: hotels);
          await tester.pumpWidget(
            _app(
              HomeShell(services: services),
              platform: platform,
              reduced: reduced,
              services: services,
            ),
          );
          await tester.pumpAndSettle();
          tester
              .widget<HomeStayForm>(find.byType(HomeStayForm))
              .searches
              .hotels
              .setDestination('Toronto');
          await tester.pumpAndSettle();
          final action = find.text('Search hotels');
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          await tester.tap(action);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1));
          final page = find.byType(HotelResultsPage);
          expect(page, findsOneWidget);
          final root = tester.renderObject(page);
          final skeleton = find
              .descendant(of: page, matching: find.byType(SkeletonBlock))
              .first;
          expect(_opacity(tester, skeleton, upTo: root), 1);
          await tester.pump(const Duration(milliseconds: 500));
          answer.complete(sampleCatalog().take(3).toList());
          await tester.pump();
          for (var t = 0; t < 900; t += 16) {
            final cards = find.descendant(
              of: page,
              matching: find.byType(HotelResult),
            );
            final cardOpacity = cards.evaluate().isEmpty
                ? 0.0
                : _opacity(tester, cards.first, upTo: root);
            // Photo placeholders inside each incoming card load
            // independently. Only the outgoing list fades in this slot.
            final skeletons = find.descendant(
              of: find.descendant(of: page, matching: find.byType(HandOffFade)),
              matching: find.byType(SkeletonBlock),
            );
            final skeletonOpacity = skeletons.evaluate().isEmpty
                ? 0.0
                : _opacity(tester, skeletons.first, upTo: root);
            expect(
              math.max(cardOpacity, skeletonOpacity),
              greaterThanOrEqualTo(.5),
              reason: 'no empty frame at $t ms',
            );
            await tester.pump(const Duration(milliseconds: 16));
          }
          await tester.pumpAndSettle();
          // Handed over: no list skeleton obscures the three answers.
          final loaded = find.descendant(
            of: page,
            matching: find.byType(HotelResult),
          );
          expect(loaded, findsNWidgets(3));
          expect(_opacity(tester, loaded.first, upTo: root), 1);
          expect(
            find.descendant(of: page, matching: find.byType(HandOffFade)),
            findsNothing,
          );
        });
      }
    }
  });

  // ---------------------------------------------------------------------
  // (17) A touch leaves no focus ring on a chip.
  // ---------------------------------------------------------------------
  group('132 (17): focus given back to a chip by a touch shows no ring', () {
    BorderSide drawnSide(WidgetTester tester) {
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(FilterChip),
              matching: find.byType(Material),
            )
            .first,
      );
      return (material.shape! as OutlinedBorder).side;
    }

    for (final platform in _platforms) {
      testWidgets('${_name(platform)}: Retry by touch focuses the chip with no '
          'ring; a keyboard shows it', (tester) async {
        final chip = FocusNode();
        addTearDown(chip.dispose);
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: Column(
                children: [
                  DjlChip(
                    label: 'Refundable only',
                    selected: true,
                    onSelected: (_) {},
                    focusNode: chip,
                  ),
                  TextButton(
                    onPressed: chip.requestFocus,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
            platform: platform,
          ),
        );
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(chip.hasFocus, isTrue);
        expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
        expect(drawnSide(tester).color, isNot(DjlColor.focus));
        // A key press: focus highlights show, and so does the ring.
        await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.highlightMode,
          FocusHighlightMode.traditional,
        );
        expect(drawnSide(tester).color, DjlColor.focus);
        // Touch again: gone.
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(drawnSide(tester).color, isNot(DjlColor.focus));
      });
    }
  });

  // ---------------------------------------------------------------------
  // (20) Nits: the carried pill; Explore's view; the vertical switch.
  // ---------------------------------------------------------------------
  group('132 (20): the carried pill never passes over the incoming title', () {
    for (final platform in _platforms) {
      testWidgets('${_name(platform)}: push and pop', (tester) async {
        final nav = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          _app(
            const Scaffold(
              body: Align(
                alignment: Alignment(0, .7),
                child: PhotoHero(
                  tag: 'photo',
                  child: SizedBox(width: 300, height: 120),
                ),
              ),
            ),
            platform: platform,
            navigator: nav,
          ),
        );
        final detail = MaterialPageRoute<void>(
          builder: (_) => const Scaffold(
            body: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PhotoHero(tag: 'photo', child: SizedBox(height: 260)),
                  PhotoHeroLanding(
                    tag: 'photo',
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text('Waterfront'),
                    ),
                  ),
                  SizedBox(height: DjlSpace.sm),
                  Text('The Harbourfront', style: TextStyle(fontSize: 28)),
                ],
              ),
            ),
          ),
        );

        var checked = 0;
        void check(String when) {
          // The carried copy: the "Waterfront" that is not the page's own.
          final copies = [
            for (final element in find.text('Waterfront').evaluate())
              if (element.findAncestorWidgetOfExactType<PhotoHeroLanding>() ==
                  null)
                element,
          ];
          if (copies.isEmpty) return;
          final copy = copies.single;
          final box = copy.renderObject! as RenderBox;
          final title = tester.getRect(find.text('The Harbourfront'));
          final rect = box.localToGlobal(Offset.zero) & box.size;
          // How far down it is drawn: clipped at the foot of its slot where
          // the build clips it.
          var bottom = rect.bottom;
          RenderObject? node = box;
          var opacity = 1.0;
          while (node != null) {
            if (node is RenderAnimatedOpacity) opacity *= node.opacity.value;
            if (node is RenderOpacity) opacity *= node.opacity;
            if (node.runtimeType.toString() == 'RenderLandingCopyClip') {
              final visible = (node as dynamic).visibleBottom as double?;
              if (visible != null) bottom = math.min(bottom, visible);
            }
            node = node.parent;
          }
          if (opacity < .01 || bottom <= rect.top + .5) return;
          final drawn = Rect.fromLTRB(rect.left, rect.top, rect.right, bottom);
          checked++;
          final over = drawn.intersect(title);
          expect(
            over.height > .5 && over.width > .5,
            isFalse,
            reason: '$when: the pill $drawn is over the title $title',
          );
        }

        unawaited(nav.currentState!.push(detail));
        await tester.pump();
        for (var i = 0; i < 40; i++) {
          check('push frame $i');
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pumpAndSettle();
        expect(find.text('Waterfront'), findsOneWidget);
        nav.currentState!.pop();
        await tester.pump();
        for (var i = 0; i < 40; i++) {
          check('pop frame $i');
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pumpAndSettle();
        expect(checked, greaterThan(0));
      });
    }
  });

  group('132 (20): Explore keeps the traveler\'s view when a recent row is '
      'added under the results', () {
    for (final platform in _platforms) {
      for (final reduced in const [false, true]) {
        testWidgets('${_name(platform)}${reduced ? ' (reduced motion)' : ''}: '
            'a fare from "Sample flights"', (tester) async {
          _view(tester, _screen(platform));
          final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
          final services = await _services(recents: recents);
          final boards = HomeBoardsSource(browse: null, clock: services.clock);
          boards.fares.fares = [sample()];
          boards.fares.phase = BoardsPhase.loaded;
          addTearDown(boards.dispose);
          await tester.pumpWidget(
            _app(
              Scaffold(
                body: ExplorePage(services: services, boards: boards),
              ),
              platform: platform,
              reduced: reduced,
              services: services,
            ),
          );
          await tester.pumpAndSettle();
          final fare = find.byKey(const ValueKey('fare-YVR'));
          await tester.scrollUntilVisible(
            fare,
            230,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await Scrollable.ensureVisible(tester.element(fare), alignment: .4);
          await tester.pumpAndSettle();
          final before = tester.getRect(fare).top;
          expect(recents.entries, isEmpty);
          await tester.tap(fare);
          await tester.pumpAndSettle();
          expect(
            recents.entries,
            isEmpty,
            reason: 'Previewing is not a search',
          );
          final action = find.byKey(const ValueKey('guide-fare-search'));
          await Scrollable.ensureVisible(tester.element(action), alignment: .6);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Check flights'));
          await tester.pumpAndSettle();
          expect(find.byType(FlightResultsPage), findsOneWidget);
          // The search is kept once the results have covered Explore.
          expect(recents.entries, hasLength(1));
          Navigator.of(tester.element(find.byType(FlightResultsPage))).pop();
          await tester.pump();
          // From the first frame of the way back.
          expect(
            tester.getRect(fare).top,
            moreOrLessEquals(before, epsilon: .5),
          );
          await tester.pumpAndSettle();
          expect(
            tester.getRect(fare).top,
            moreOrLessEquals(before, epsilon: .5),
          );
          expect(recents.entries.single.place, 'YYZ-YVR');
          expect(recents.entries.single.vertical, 'flight');
          expect(fare.hitTestable(), findsOneWidget);
        });
      }
    }
  });

  group('132 (20): the vertical switch never draws an empty ticket area', () {
    for (final platform in _platforms) {
      testWidgets('${_name(platform)}: Hotels to Flights, frame by frame', (
        tester,
      ) async {
        _view(tester, _screen(platform));
        final services = await _services();
        await tester.pumpWidget(
          _app(
            HomeShell(services: services),
            platform: platform,
            services: services,
          ),
        );
        await tester.pumpAndSettle();
        final hotelTicket = tester.element(find.byType(HomeStayForm));
        await tester.tap(vertical('Flights'));
        await tester.pump();
        var frames = 0;
        for (var t = 0; t <= 160; t += 8) {
          final hotel = find.text('Search hotels', skipOffstage: false);
          final flight = find.text('Search flights', skipOffstage: false);
          final out = hotel.evaluate().isEmpty ? 0.0 : _opacity(tester, hotel);
          final into = flight.evaluate().isEmpty
              ? 0.0
              : _opacity(tester, flight);
          // The incoming ticket draws over the outgoing one.
          final cover = into + out * (1 - into);
          expect(cover, greaterThanOrEqualTo(.75), reason: 'at $t ms');
          if (hotel.evaluate().isNotEmpty) {
            // The outgoing ticket is the one that was there, not rebuilt
            // from nothing for its exit.
            expect(
              find.byType(HomeStayForm, skipOffstage: false).evaluate(),
              contains(hotelTicket),
              reason: 'at $t ms',
            );
            frames++;
          }
          await tester.pump(const Duration(milliseconds: 8));
        }
        expect(frames, greaterThan(5));
        await tester.pumpAndSettle();
        expect(find.text('Search hotels'), findsNothing);
        expect(find.text('Search flights').hitTestable(), findsOneWidget);
      });
    }
  });

  // ---------------------------------------------------------------------
  // (21) The Explore lead uses a DjlType role.
  // ---------------------------------------------------------------------
  group('132 (21): the Explore lead is set in the lead role', () {
    for (final platform in _platforms) {
      testWidgets(
        '${_name(platform)}: the guide title has the shared scale cap and clears search',
        (tester) async {
          _view(tester, _screen(platform));
          final services = await _services();
          await tester.pumpWidget(
            _app(
              Scaffold(body: ExplorePage(services: services)),
              platform: platform,
              services: services,
            ),
          );
          await tester.pumpAndSettle();
          final heading = find.ancestor(
            of: find.text(exploreLead),
            matching: find.byType(FitText),
          );
          final role = tester.widget<FitText>(heading);
          expect(role.cap, DjlType.titleScaleCap);
          final expected = DjlType.of(
            tester.element(heading),
          ).geist(42, 830, trackingEm: -.035);
          expect(role.style, expected);
          expect(
            tester.getRect(find.text(exploreLead)).right,
            lessThan(tester.getRect(find.byTooltip('Search places')).left),
          );
        },
      );
    }
  });
}

/// The airports the Flights ticket names, London Heathrow included.
class _NamedAirports extends FakeFlightsRepository {
  @override
  List<Airport> get airports => [
    ...syntheticAirports,
    const Airport('LHR', 'London Heathrow'),
  ];
}
