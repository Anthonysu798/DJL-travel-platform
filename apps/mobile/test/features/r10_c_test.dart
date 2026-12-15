// Round R10, lane C: cars and the results headers (PM decision 134 (1) and
// (2)), on the golden devices' screens (iPhone 17 Pro 402 x 874 pt with its
// 62 / 34 pt insets, the Android phones 411 x 914 dp with 36 / 24 dp and
// 360 x 800 dp) with Geist loaded, on both platforms.
//
// * FB-IOS-3: each car date-time stamp in the results' search stub wraps
//   whole ("Wed, Jan 13, 10:00"), with an ordinary space on both sides of
//   the arrow: at 100% the stub never leaves a time alone on a line.
// * FB-IOS-1: the car dates and times sheet's summary line puts each joiner
//   ("–", "·") inline right after its value, as the hotel and flight
//   summaries do: at 200% and AX5 no line holds a joiner alone, none
//   starts with one, and none is set apart at the far edge.
// * FAB-1: from 150% the car dates and times sheet opens at its top, so its
//   header and the pick-up rail show, and below 175% the drop-off rail and
//   the counter-hours sentence too (narrowed by 135 (1)); below 150%
//   it still opens on the month being set (130 (3)); a day tap never moves
//   the sheet's scroll.
// * Decision 134 (2): the first-search skeletons on the hotel, flight and
//   car results keep the count line's room, so the first card lands where
//   the first skeleton was, at 100% and 200%, with animations on and off.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart' show AppServices;
import 'package:djl_travel/core/travel_format.dart' show shortDay, spokenDay;
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart'
    show CarResult;
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart'
    show FlightResult;
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart'
    show HotelResult;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import '../support/fixtures.dart';
import 'cars/car_catalog.dart';
import 'flights/flight_fixtures.dart';

/// A device's screen, insets and platform.
class _Device {
  const _Device(this.name, this.size, this.top, this.bottom, this.platform);

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;
}

const _iPhone = _Device(
  'iPhone 402 pt',
  Size(402, 874),
  62,
  34,
  TargetPlatform.iOS,
);
const _android = _Device(
  'Android 411 dp',
  Size(411, 914),
  36,
  24,
  TargetPlatform.android,
);
const _android412 = _Device(
  'Android 412 dp',
  Size(412, 915),
  36,
  24,
  TargetPlatform.android,
);
const _android360 = _Device(
  'Android 360 dp',
  Size(360, 800),
  24,
  24,
  TargetPlatform.android,
);
const _devices = [_iPhone, _android];

/// iOS AX5 as the device reports it.
const _ax5 = 3.12;

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => reduced ? 'disableAnimations' : 'animations on';

/// [device]'s screen at [scale], with its safe-area insets.
void _view(WidgetTester tester, _Device device, double scale) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = device.size;
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// [offers] repeated with fresh ids until there are [count] of them.
List<Offer> _many(List<Offer> offers, int count) => [
  for (var i = 0; i < count; i++)
    Offer.fromJson({
      ...offers[i % offers.length].toJson(),
      'id': '${offers[i % offers.length].id}-$i',
    }),
];

/// A page with one button that opens [open] (a sheet).
Widget _opener(
  TargetPlatform platform,
  bool reduced,
  void Function(BuildContext context) open,
) => MaterialApp(
  theme: travelAppTheme(platform: platform),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
    child: page!,
  ),
  home: Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => open(context),
          child: const Text('Open'),
        ),
      ),
    ),
  ),
);

/// Opens the car dates and times sheet (the pick-up being set) on
/// [device] at [scale].
Future<CarSearchController> _openCarDates(
  WidgetTester tester,
  _Device device,
  double scale, {
  bool reduced = false,
  bool times = false,
}) async {
  _view(tester, device, scale);
  final search = CarSearchController(
    repository: FakeCarsRepository(),
    clock: () => carsNow,
  );
  addTearDown(search.dispose);
  await tester.pumpWidget(
    _opener(device.platform, reduced, (context) {
      showRentalDatesSheet(context, search, pickup: true, times: times);
    }),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return search;
}

/// The lines [paragraph] sets, each character on the line its caret
/// stands on (an inline glyph stays on the line of the text before it).
List<String> _caretLines(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText();
  final lines = <StringBuffer>[];
  double? top;
  for (var i = 0; i < text.length; i++) {
    // An inline glyph sits on the line of the text before it.
    if (text[i] == '\uFFFC' && lines.isNotEmpty) {
      lines.last.write(text[i]);
      continue;
    }
    final y = paragraph
        .getOffsetForCaret(TextPosition(offset: i), Rect.zero)
        .dy;
    if (top == null || y > top + .5) {
      lines.add(StringBuffer());
      top = y;
    }
    lines.last.write(text[i]);
  }
  return [for (final line in lines) line.toString()];
}

/// Pushes [route] over a page in the app, as Explore pushes the results:
/// the page's first frame, with Back in its bar.
Future<void> _push(
  WidgetTester tester,
  AppServices services,
  _Device device,
  AppRoute<void> route, {
  bool reduced = false,
}) async {
  await tester.pumpWidget(
    TestApp(
      services: services,
      platform: device.platform,
      disableAnimations: reduced,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => AppNavigator.push(context, route),
              child: const Text('Go'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Go'));
  await tester.pump();
}

/// The sheet's scroll: the one holding the months.
Finder _sheetScroll() => find
    .ancestor(
      of: find.byType(RangeCalendar, skipOffstage: false).first,
      matching: find.byType(Scrollable),
    )
    .first;

/// The calendar day labelled from [day] (its spoken date first).
Finder _day(DateTime day) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.button == true &&
      (widget.properties.label?.startsWith(spokenDay(day)) ?? false),
);

/// One glyph as drawn on screen: its character and its global box.
typedef _Glyph = ({String char, Rect box});

/// Every visible glyph of every paragraph under [root], in global
/// coordinates (spaces, no-break spaces and joiners left out).
List<_Glyph> _glyphs(WidgetTester tester, Finder root) {
  final out = <_Glyph>[];
  for (final element
      in find
          .descendant(of: root, matching: find.byType(RichText))
          .evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      if (RegExp('[\\s ⁠​]').hasMatch(char)) continue;
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
        boxHeightStyle: ui.BoxHeightStyle.max,
      );
      if (boxes.isEmpty || boxes.first.right - boxes.first.left <= 0) continue;
      final box = boxes.first.toRect();
      out.add((
        char: char,
        box: Rect.fromPoints(
          paragraph.localToGlobal(box.topLeft),
          paragraph.localToGlobal(box.bottomRight),
        ),
      ));
    }
  }
  return out;
}

/// [glyphs] grouped into the lines the eye reads (glyphs whose boxes share
/// most of their height), each sorted from left to right; lines top first.
List<List<_Glyph>> _visualLines(List<_Glyph> glyphs) {
  final lines = <List<_Glyph>>[];
  for (final glyph in [
    ...glyphs,
  ]..sort((a, b) => a.box.top.compareTo(b.box.top))) {
    final line = lines.where((line) {
      final first = line.first.box;
      final overlap =
          (first.bottom < glyph.box.bottom ? first.bottom : glyph.box.bottom) -
          (first.top > glyph.box.top ? first.top : glyph.box.top);
      return overlap > .5 * glyph.box.height;
    }).firstOrNull;
    if (line == null) {
      lines.add([glyph]);
    } else {
      line.add(glyph);
    }
  }
  for (final line in lines) {
    line.sort((a, b) => a.box.left.compareTo(b.box.left));
  }
  return lines;
}

String _lineText(List<_Glyph> line) => line.map((g) => g.char).join();

/// The top of the first skeleton card under [page]: the document nearest
/// around its first [Skeleton].
double _firstSkeletonTop(WidgetTester tester, Finder page) {
  final skeleton = find
      .descendant(of: page, matching: find.byType(Skeleton))
      .first;
  final card = find
      .ancestor(
        of: skeleton,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DjlDocument ||
              (widget is Container && widget.decoration is BoxDecoration),
        ),
      )
      .first;
  return tester.getTopLeft(card).dy;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('decision 134 (1) FB-IOS-3: each car stamp in the search stub wraps '
      'whole', () {
    for (final device in [_iPhone, _android360, _android412]) {
      testWidgets('${device.name} at 100%: the stub sets "pick-up →" and '
          '"drop-off" whole, never a time alone on a line', (tester) async {
        _view(tester, device, 1);
        final cars = FakeCarsRepository((_) async => carCatalog);
        final search = CarSearchController(
          repository: cars,
          clock: () => carsNow,
        );
        addTearDown(search.dispose);
        // The rental the review saw: "Sun, Jan 10, 10:00 → Wed, Jan 13,
        // 10:00".
        search
          ..pickupDate = DateTime(2027, 1, 10)
          ..dropoffDate = DateTime(2027, 1, 13);
        await search.search();
        // Pushed, as Explore pushes it: Back beside the capsule.
        await _push(
          tester,
          testServices(await testSession(), cars: cars),
          device,
          CarResultsRoute(search),
        );
        await tester.pumpAndSettle();
        final request = search.sent!;
        final from = '${shortDay(request.pickupDate)}, ${request.pickupTime}';
        final to = '${shortDay(request.dropoffDate)}, ${request.dropoffTime}';

        // The drawn line: the pick-up with its arrow as one unit, then the
        // drop-off whole, on one line or the next.
        final route = find.descendant(
          of: find.byType(SearchStub),
          matching: find.byType(RouteText),
        );
        expect(route, findsOneWidget);
        final paragraphs = find
            .descendant(of: route, matching: find.byType(RichText))
            .evaluate()
            .map((element) => element.renderObject! as RenderParagraph)
            .toList();
        final outer = paragraphs.first;
        // Each route unit's own paragraph, its arrow glyph read as "→".
        final units = [
          for (final inner in paragraphs.skip(1))
            plainText(inner.text.toPlainText()).replaceAll('\uFFFC', ' →'),
        ];
        var unit = 0;
        final lines = [
          for (final line in _caretLines(outer))
            plainText(
                  line.replaceAllMapped(RegExp('\uFFFC'), (_) => units[unit++]),
                )
                .replaceAll('\u200B', '')
                .replaceAll('→', '→ ')
                .replaceAll(RegExp(' +'), ' ')
                .trim(),
        ];
        expect(
          lines,
          anyOf(equals(['$from → $to']), equals(['$from →', to])),
          reason: 'lines: $lines',
        );
        for (final line in lines) {
          expect(
            RegExp(r'^\d{1,2}:\d{2}$').hasMatch(line),
            isFalse,
            reason: 'a time alone on a line: $lines',
          );
        }
        // The capsule's subtitle: each stamp bound, a plain space on both
        // sides of the arrow.
        final stub = tester.widget<SearchStub>(find.byType(SearchStub));
        expect(
          stub.subtitle,
          '${from.replaceAll(' ', ' ')} → ${to.replaceAll(' ', ' ')}',
        );
        // It reads as the plain words.
        expect(stub.semanticLabel, 'Edit search: YYZ, $from to $to');

        // The route unit itself is one line: the pick-up never splits.
        for (final inner in paragraphs.skip(1)) {
          expect(_caretLines(inner), hasLength(1));
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('decision 134 (1) FB-IOS-1: the car summary line keeps each joiner '
      'inline after its value', () {
    for (final (device, scale) in const [
      (_iPhone, 2.0),
      (_android, 2.0),
      (_iPhone, _ax5),
    ]) {
      for (final pickup in const [true, false]) {
        testWidgets('${device.name} at ${_pct(scale)}, the '
            '${pickup ? 'pick-up' : 'drop-off'} being set: no line holds a '
            'joiner alone or starts with one, and no joiner stands apart', (
          tester,
        ) async {
          final search = await _openCarDates(tester, device, scale);
          // The summary at the top of the sheet's scroll, wherever the
          // sheet opened.
          await tester.drag(_sheetScroll(), const Offset(0, 5000));
          await tester.pumpAndSettle();
          if (!pickup) {
            await tester.tap(find.bySemanticsLabel(RegExp('^Drop-off · ')));
            await tester.pumpAndSettle();
          }
          final summary = find.byType(RangeSummaryLine);
          expect(summary, findsOneWidget);
          final lines = _visualLines(_glyphs(tester, summary));
          final texts = [for (final line in lines) _lineText(line)];
          final em = 18 * scale;
          for (final line in lines) {
            final text = _lineText(line);
            // No line is a joiner alone, and none starts with one.
            expect(
              RegExp('^[\u2013\u00B7]+\$').hasMatch(text),
              isFalse,
              reason: 'a joiner alone: $texts',
            );
            expect(
              text.startsWith('\u00B7') || text.startsWith('\u2013'),
              isFalse,
              reason: 'a line starts with a joiner: $texts',
            );
            // Inline: each glyph follows the one before it by at most a
            // space and the parts' gap, never across the line.
            for (var i = 1; i < line.length; i++) {
              final gap = line[i].box.left - line[i - 1].box.right;
              expect(
                gap,
                lessThanOrEqualTo(6 + em * .5),
                reason:
                    '"${line[i].char}" stands ${gap.round()} apart from '
                    '"${line[i - 1].char}": $texts',
              );
            }
          }
          // The joiners each sit right after a time: "10:00 –", "10:00 ·".
          final joined = texts.join('\n');
          expect(
            RegExp('\\d\\d:\\d\\d\u2013').hasMatch(joined),
            isTrue,
            reason: texts.toString(),
          );
          expect(
            RegExp('\\d\\d:\\d\\d\u00B7').hasMatch(joined),
            isTrue,
            reason: texts.toString(),
          );
          // The ends still read as the fields they replace, the one set
          // selected.
          final pickupEnd = tester.getSemantics(
            find.bySemanticsLabel(RegExp('^Pick-up · ')),
          );
          final dropoffEnd = tester.getSemantics(
            find.bySemanticsLabel(RegExp('^Drop-off · ')),
          );
          expect(
            pickupEnd.flagsCollection.isSelected == ui.Tristate.isTrue,
            pickup,
          );
          expect(
            dropoffEnd.flagsCollection.isSelected == ui.Tristate.isTrue,
            !pickup,
          );
          expect(search.searching, isFalse);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('decision 134 (1) FAB-1: from 150% the car dates and times sheet '
      'opens at its top', () {
    for (final device in _devices) {
      for (final scale in const [1.5, 2.0]) {
        for (final reduced in const [false, true]) {
          testWidgets('${device.name} at ${_pct(scale)}, ${_motion(reduced)}: '
              'the header and the pick-up rail show at open (below 175% '
              'both time rails and the counter hours), and a day tap '
              'leaves the scroll where it was', (tester) async {
            final search = await _openCarDates(
              tester,
              device,
              scale,
              reduced: reduced,
            );
            final scroll = find.byType(Scrollable).evaluate().isEmpty
                ? null
                : _sheetScroll();
            expect(scroll, isNotNull);
            final position = tester.state<ScrollableState>(scroll!).position;
            expect(position.pixels, 0, reason: 'opens at its top');
            final view = tester.getRect(scroll);
            final footer = tester.getRect(find.byKey(sheetFooterKey));
            final bottom = footer.top < view.bottom ? footer.top : view.bottom;
            bool shows(Finder finder) {
              final rect = tester.getRect(finder);
              return rect.top >= view.top - .5 && rect.bottom <= bottom + .5;
            }

            final header = scale >= 1.75
                ? find.byType(RangeSummaryLine)
                : find.byWidgetPredicate(
                    (widget) =>
                        widget is Semantics &&
                        (widget.properties.label?.startsWith('Pick-up') ??
                            false),
                  );
            expect(shows(header.first), isTrue, reason: 'the header');
            final rails = find.byType(SlotRail);
            expect(rails, findsNWidgets(2));
            expect(shows(rails.first), isTrue, reason: 'the pick-up rail');
            final sentence = find.byWidgetPredicate(
              (widget) =>
                  widget is KeptText &&
                  widget.semanticsLabel == counterHoursSentence(search.pickup),
            );
            expect(sentence, findsOneWidget);
            // From 175% the summary line keeps its widest room, and the
            // drop-off rail and the counter hours may start below the fold
            // (PM decision 135 (1), which narrows 134 (1) FAB-1).
            if (scale < 1.75) {
              expect(shows(rails.last), isTrue, reason: 'the drop-off rail');
              expect(shows(sentence), isTrue, reason: 'the counter hours');
            }

            // A day tap (a pick-up, then a drop-off) never moves the
            // sheet's scroll: the tapped day stays where it was.
            for (final day in [DateTime(2027, 2, 8), DateTime(2027, 2, 12)]) {
              final target = _day(day);
              await Scrollable.ensureVisible(
                tester.element(target),
                alignment: .5,
              );
              await tester.pumpAndSettle();
              expect(target.hitTestable(), findsOneWidget, reason: '$day');
              final before = position.pixels;
              final rect = tester.getRect(target);
              await tester.tap(target);
              await tester.pumpAndSettle();
              expect(position.pixels, before, reason: 'tap on $day');
              expect(tester.getRect(target), rect, reason: '$day stays');
            }
            expect(
              search.pickupDate,
              DateTime(2027, 1, 7).add(const Duration(days: 30)),
            );
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    for (final device in _devices) {
      testWidgets('${device.name} at 100%: denied: below 150% the sheet '
          'still opens on the month being set (130 (3)), and a day tap '
          'leaves the scroll where it was', (tester) async {
        await _openCarDates(tester, device, 1);
        final scroll = _sheetScroll();
        final position = tester.state<ScrollableState>(scroll).position;
        expect(position.pixels, greaterThan(0));
        expect(find.text('February 2027').hitTestable(), findsOneWidget);
        for (final day in [DateTime(2027, 2, 9), DateTime(2027, 2, 13)]) {
          final before = position.pixels;
          await tester.tap(_day(day));
          await tester.pumpAndSettle();
          expect(position.pixels, before, reason: 'tap on $day');
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('decision 134 (2): the first-search skeletons keep the count line\'s '
      'room, so the first card lands where the first skeleton was', () {
    // Each kind: its page and card, a new search held, and the answer the
    // review saw ("2 stays", "7 fares", "13 cars").
    final kinds =
        <
          String,
          ({
            Type card,
            String count,
            (AppRoute<void>, Completer<List<Offer>>, ChangeNotifier) Function(
              AppServices services,
            )
            start,
            List<Offer> answer,
          })
        >{
          'hotel': (
            card: HotelResult,
            count: '2 stays',
            answer: _many([hotelOffer], 2),
            start: (services) {
              final answer = Completer<List<Offer>>();
              final search = HotelSearchController(
                repository: FakeHotelsRepository((_) => answer.future),
                clock: services.clock,
              )..destination.text = 'Toronto';
              search.search();
              return (HotelResultsRoute(search), answer, search);
            },
          ),
          'flight': (
            card: FlightResult,
            count: '7 fares',
            answer: _many(oneWayFares, 7),
            start: (services) {
              final answer = Completer<List<Offer>>();
              final search = FlightSearchController(
                repository: FakeFlightsRepository((_) => answer.future),
                clock: services.clock,
              );
              search.search();
              return (FlightResultsRoute(search), answer, search);
            },
          ),
          'car': (
            card: CarResult,
            count: '13 cars',
            answer: _many(carCatalog, 13),
            start: (services) {
              final answer = Completer<List<Offer>>();
              final search = CarSearchController(
                repository: FakeCarsRepository((_) => answer.future),
                clock: () => carsNow,
              );
              search.search();
              return (CarResultsRoute(search), answer, search);
            },
          ),
        };

    for (final MapEntry(key: kind, value: spec) in kinds.entries) {
      for (final device in _devices) {
        for (final scale in const [1.0, 2.0]) {
          for (final reduced in const [false, true]) {
            testWidgets('${device.name} $kind results at ${_pct(scale)}, '
                '${_motion(reduced)}: the first card\'s top is the first '
                'skeleton\'s', (tester) async {
              _view(tester, device, scale);
              final services = testServices(await testSession());
              final (route, answer, search) = spec.start(services);
              addTearDown(search.dispose);
              await _push(tester, services, device, route, reduced: reduced);
              // The skeletons are in the pushed page's first frame (PM
              // decisions 121 and 132 (15)), laid out while the route
              // measures its heroes.
              bool isPage(Widget widget) =>
                  widget is HotelResultsPage ||
                  widget is FlightResultsPage ||
                  widget is CarResultsPage;
              expect(
                find.descendant(
                  of: find.byWidgetPredicate(isPage, skipOffstage: false),
                  matching: find.byType(Skeleton, skipOffstage: false),
                ),
                findsWidgets,
              );
              final page = find.byWidgetPredicate(isPage);
              await tester.pump(const Duration(seconds: 1));
              final skeleton = _firstSkeletonTop(tester, page);
              // Nothing in the count line's room is drawn or read.
              expect(find.text(spec.count), findsNothing);

              answer.complete(spec.answer);
              for (
                var frame = 0;
                frame < 60 && find.byType(spec.card).evaluate().isEmpty;
                frame++
              ) {
                await tester.pump(const Duration(milliseconds: 16));
              }
              // The answer's first frame: the skeletons hand over in place
              // (HandOffFade) over the cards rising in under them.
              expect(find.byType(spec.card), findsWidgets);
              expect(find.byType(HandOffFade), findsOneWidget);
              expect(_firstSkeletonTop(tester, page), closeTo(skeleton, 1));
              await tester.pump(const Duration(seconds: 2));
              await tester.pump(const Duration(seconds: 1));
              expect(find.byType(HandOffFade), findsNothing);
              expect(find.text(spec.count), findsOneWidget);
              final card = tester.getTopLeft(find.byType(spec.card).first).dy;
              expect(
                card,
                closeTo(skeleton, 1),
                reason: 'first card at $card, first skeleton at $skeleton',
              );
              expect(tester.takeException(), isNull);
            });
          }
        }
      }
    }
  });
}
