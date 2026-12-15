// R6 text step: PM decision 124 (and the 200% rules it restates: 93, 95,
// 97, 108, 112, 117, 118 and 119) on the golden devices' screens, the
// iPhone 17 Pro at AX5 (a 3.1 text scale) and AX2 (1.94) and the Android
// phone at 200%, with Geist loaded. Each fix has its allowed and denied
// path, on both platforms where the surface exists on both.
//
// 1. Kept text: a " · " separator binds to the word before it, units stay
//    together, and the ordinary word spaces of a name stay places to break,
//    so a long name wraps between its words; it reads as the exact words.
// 2. The results search capsule: its route line never clips a code and its
//    dates and party break only at separators; from the unpin size it
//    scrolls with the list (Back stays in the bar) instead of floating over
//    the first card.
// 3. The car dates and times sheet at AX5: the one rule notice grows to its
//    whole sentence and the months scroll; Done stays pinned. The 25% cap
//    with its hairline is the fallback for phones narrower than the golden
//    devices.
// 4. Chips keep one line in their sideways row at every size.
// 5. "(Toronto time)" stays whole at every size.
// 6. Section titles keep the 1.5x title cap.
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/cars/domain/rental_rules.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart'
    show Heading, TravelScroll;
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/text_scan.dart';
import 'checkout/checkout_fixtures.dart';
import 'r6_text_scan_test.dart'
    show ScanDevice, launchScan, scanAndroid, scanIPhone, scanServices;
import 'trips/trip_fixtures.dart';

DateTime _now() => DateTime(2027, 1, 7, 9);

String _pct(double scale) => '${(scale * 100).round()}%';

/// The settings beyond the comfortable sizes each surface is checked at.
const _large = <(ScanDevice, double)>[(scanIPhone, 3.1), (scanAndroid, 2.0)];

/// The paragraph drawing [finder]'s text.
RenderParagraph _paragraph(WidgetTester tester, Finder finder) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: finder, matching: find.byType(RichText)).first,
    );

/// How many lines [paragraph] draws (each line as tall as its tallest
/// run, [drawnLineOf]).
int _lineCount(RenderParagraph paragraph) =>
    drawnLineOf(paragraph).fold<int>(-1, (a, b) => b > a ? b : a) + 1;

/// The paragraphs [finder] draws.
Iterable<RenderParagraph> _paragraphs(Finder finder) => find
    .descendant(of: finder, matching: find.byType(RichText))
    .evaluate()
    .map((element) => element.renderObject! as RenderParagraph);

/// The context that opens a booking from Home.
BuildContext _home(WidgetTester tester) =>
    tester.element(find.byType(TravelHome));

AppServices _services(WidgetTester tester) =>
    AppScope.of(tester.element(find.byType(TravelHome)));

/// Scrolls the page until [finder] is built and in view.
Future<void> _reveal(WidgetTester tester, Finder finder) async {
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
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}

/// The line each character of [text] is drawn on in [paragraph].
List<int> _linesOf(RenderParagraph paragraph, String text) {
  final plain = paragraph.text.toPlainText();
  final drawn = plain.replaceAll('\u00A0', ' ').replaceAll('\u2060', '');
  final at = drawn.indexOf(text);
  expect(at, isNonNegative, reason: '"$text" in "$drawn"');
  // Map the drawn index back to the paragraph's own (joiners removed).
  var index = -1;
  var seen = -1;
  for (var i = 0; i < plain.length; i++) {
    if (plain[i] == '\u2060') continue;
    seen++;
    if (seen == at) {
      index = i;
      break;
    }
  }
  final lineOf = drawnLineOf(paragraph);
  final lines = <int>[];
  var taken = 0;
  for (var i = index; i < plain.length && taken < text.length; i++) {
    if (plain[i] == '\u2060') continue;
    if (lineOf[i] >= 0) lines.add(lineOf[i]);
    taken++;
  }
  return lines;
}

void main() {
  _keptTextTests();
  _capsuleTests();
  _carRuleTests();
  _chipTests();
  _placeTests();
  _titleCapTests();
}

// ---------------------------------------------------------------------------
// 1. Kept text (decisions 93, 112 and 124).
// ---------------------------------------------------------------------------

void _keptTextTests() {
  group('decision 124 (1): kept text', () {
    for (final (device, scale) in _large) {
      final label = '${device.name} ${_pct(scale)}';
      testWidgets(
        '$label allowed: "Continue planning" rows break after a " · ", '
        'never before it, and never inside a unit; they read as the exact '
        'words',
        (tester) async {
          final semantics = tester.ensureSemantics();
          await launchScan(tester, device, scale, await scanServices());
          for (final detail in const [
            'Feb 6 · One way',
            'Jan 10 – 17 · Round trip',
          ]) {
            final row = keptText(detail);
            await _reveal(tester, row);
            final paragraph = _paragraph(tester, row);
            expect(paragraphDefects(paragraph), isEmpty, reason: detail);
            // Adjacent Geist glyph boxes overlap vertically at this
            // leading. Compare the actual baselines of the two units,
            // rather than assuming one glyph starts below the other.
            if (detail.contains('Round trip')) {
              final last = paragraph.text.toPlainText().length;
              final boxes = paragraph.getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: last),
              );
              expect(boxes.last.top - boxes.first.top, greaterThan(10));
            }
            expect(plainText(paragraph.text.toPlainText()), detail);
          }
          // The row reads its words as written, without invisible joiners.
          expect(
            find.bySemanticsLabel('YYZ → BZE, Feb 6 · One way'),
            findsOneWidget,
          );
          expect(find.bySemanticsLabel(RegExp('\u00A0')), findsNothing);
          expect(tester.takeException(), isNull);
          semantics.dispose();
        },
        variant: TargetPlatformVariant.only(device.platform),
      );
    }

    for (final device in [scanIPhone, scanAndroid]) {
      testWidgets(
        '${device.name} 100% denied: a row that fits one line is drawn '
        'exactly as written, nothing bound',
        (tester) async {
          await launchScan(tester, device, 1, await scanServices());
          const detail = 'Feb 6 · One way';
          await _reveal(tester, find.text(detail));
          expect(drawnLines(_paragraph(tester, find.text(detail))), [detail]);
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(device.platform),
      );
    }

    for (final (device, scale) in _large) {
      testWidgets(
        '${device.name} ${_pct(scale)} allowed: checkout\'s "Lake View King · '
        '1 guest" wraps between the room\'s words; no word is broken and no '
        'line starts with " · "',
        (tester) async {
          await launchScan(
            tester,
            device,
            scale,
            await scanServices(today: compNow),
          );
          AppNavigator.push(_home(tester), CheckoutRoute(compStay()));
          await tester.pumpAndSettle();
          final line = keptText('Lake View King · 1 guest');
          await _reveal(tester, line);
          final paragraph = _paragraph(tester, line);
          expect(paragraphDefects(paragraph), isEmpty);
          expect(splitWords(paragraph), isEmpty);
          expect(
            find.bySemanticsLabel(RegExp('Lake View King · 1 guest')),
            findsWidgets,
          );
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(device.platform),
      );
    }

    testWidgets('iOS 310% allowed: a hotel card\'s room line and nightly '
        'price keep their units and break inside no word', (tester) async {
      await launchScan(tester, scanIPhone, 3.1, await scanServices());
      final search =
          HotelSearchController(
              repository: _services(tester).hotels,
              clock: _now,
            )
            ..setDestination('Toronto')
            ..chooseRange(
              checkIn: DateTime(2027, 1, 9),
              checkOut: DateTime(2027, 1, 11),
            );
      addTearDown(search.dispose);
      await search.search();
      AppNavigator.push(_home(tester), HotelResultsRoute(search));
      await tester.pumpAndSettle();
      for (final line in const [
        'Synthetic room · Sat, Feb 6 – Mon, Feb 8',
        'USD 243.00 a night',
      ]) {
        final finder = keptText(line);
        await _reveal(tester, finder);
        expect(
          paragraphDefects(_paragraph(tester, finder)),
          isEmpty,
          reason: line,
        );
      }
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    test('allowed: a bound phrase that fits stays bound; one wider than the '
        'line frees its word spaces, the dot still held; a unit wider than '
        'the line is set smaller, never split', () {
      const style = TextStyle(fontSize: 10);
      const line = 'Lake View King · Toronto';
      final wide = KeptText.fit(line, style, 1000);
      expect(wide.text, keepUnitsTogether(line));
      expect(wide.scaler, TextScaler.noScaling);
      final head = WordFit.widestWord('Lake\u00A0View\u00A0King\u00A0·', style);
      final narrow = KeptText.fit(line, style, head - 1);
      expect(narrow.text, 'Lake View King\u00A0· Toronto');
      expect(narrow.scaler, TextScaler.noScaling);
      expect(plainText(narrow.text), line);
      // "1 passenger" never parts: wider than the line, it is set smaller
      // (never below the body size at 100%).
      const large = TextStyle(fontSize: 30);
      final unit = WordFit.widestWord('1\u00A0passenger', large);
      final small = KeptText.fit('1 passenger', large, unit * .7);
      expect(small.text, '1\u00A0passenger');
      expect(small.scaler.scale(30), lessThan(30));
      expect(
        WordFit.widestWord(small.text, large, scaler: small.scaler),
        lessThanOrEqualTo(unit * .7),
      );
    });

    test('denied: drawn as written only where that keeps the rules', () {
      const style = TextStyle(fontSize: 10);
      const detail = 'Sat, Jan 9 – Mon, Jan 11 · 1 guest';
      final one = KeptText.fit(detail, style, 1000, plainWhenSafe: true);
      expect(one.text, detail);
      final width = WordFit.widestWord('Sat,\u00A0Jan\u00A09\u00A0–', style);
      final wrapped = KeptText.fit(detail, style, width, plainWhenSafe: true);
      expect(wrapped.text, isNot(detail));
      expect(plainText(wrapped.text), detail);
    });
  });
}

// ---------------------------------------------------------------------------
// 2. The results search capsule (decision 124).
// ---------------------------------------------------------------------------

/// Opens [vertical]'s results over Explore on [device] at [scale].
Future<void> _openResults(
  WidgetTester tester,
  ScanDevice device,
  double scale,
  String vertical,
) async {
  await launchScan(tester, device, scale, await scanServices());
  final services = _services(tester);
  final AppRoute<void> route;
  switch (vertical) {
    case 'hotels':
      final search =
          HotelSearchController(repository: services.hotels, clock: _now)
            ..setDestination('Toronto')
            ..chooseRange(
              checkIn: DateTime(2027, 1, 9),
              checkOut: DateTime(2027, 1, 11),
            );
      addTearDown(search.dispose);
      await search.search();
      route = HotelResultsRoute(search);
    case 'flights':
      final search = FlightSearchController(
        repository: services.flights,
        clock: _now,
      )..chooseDates(depart: DateTime(2027, 1, 10));
      addTearDown(search.dispose);
      await search.search();
      route = FlightResultsRoute(search);
    default:
      final search = CarSearchController(repository: services.cars, clock: _now)
        ..chooseDate(pickup: true, selection: DateTime(2027, 1, 9))
        ..chooseDate(pickup: false, selection: DateTime(2027, 1, 12));
      addTearDown(search.dispose);
      await search.search();
      route = CarResultsRoute(search);
  }
  AppNavigator.push(_home(tester), route);
  await tester.pumpAndSettle();
}

/// The results list's scroll.
Finder _resultsScroll() => find
    .descendant(
      of: find.byType(TravelScroll),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    )
    .first;

void _capsuleTests() {
  group('decision 124 (2): the results search capsule', () {
    testWidgets('iOS 310% allowed: the flight capsule draws "YYZ → BZE" '
        'whole (no code clipped) and "Sun, Jan 10 · 1 passenger" broken only '
        'at its dot', (tester) async {
      await _openResults(tester, scanIPhone, 3.1, 'flights');
      final stub = find.byType(SearchStub);
      final route = routeText('YYZ → BZE');
      expect(route, findsOneWidget);
      for (final paragraph in _paragraphs(stub)) {
        expect(paragraphDefects(paragraph), isEmpty);
        // No line is wider than the box it is drawn in (the route unit
        // holding the codes is one line).
        if (_lineCount(paragraph) == 1 &&
            !paragraph.text.toPlainText().contains('\uFFFC')) {
          expect(
            paragraph.getMaxIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(paragraph.size.width + .5),
            reason: paragraph.text.toPlainText(),
          );
        }
      }
      final subtitle = _paragraph(
        tester,
        keptText('Sun, Jan 10 · 1 passenger'),
      );
      // Two lines, broken after the dot ("Sun, Jan 10 ·" / "1 passenger").
      final lineOf = drawnLineOf(subtitle);
      final text = subtitle.text.toPlainText();
      final first = [
        for (var i = 0; i < text.length; i++)
          if (lineOf[i] == 0) text[i],
      ].join();
      expect(_lineCount(subtitle), 2);
      expect(first.trimRight(), endsWith('·'));
      expect(
        find.bySemanticsLabel(RegExp(r'^Edit search: YYZ to BZE')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets(
      'iOS 310% allowed: the car capsule keeps "Tue, Jan 12," whole',
      (tester) async {
        await _openResults(tester, scanIPhone, 3.1, 'cars');
        for (final paragraph in _paragraphs(find.byType(SearchStub))) {
          expect(paragraphDefects(paragraph), isEmpty);
          if (_lineCount(paragraph) == 1 &&
              !paragraph.text.toPlainText().contains('\uFFFC')) {
            expect(
              paragraph.getMaxIntrinsicWidth(double.infinity),
              lessThanOrEqualTo(paragraph.size.width + .5),
            );
          }
        }
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets('iOS 100% denied: the capsule\'s lines are set at the '
        'reader\'s size; nothing is shrunk', (tester) async {
      await _openResults(tester, scanIPhone, 1, 'flights');
      for (final paragraph in _paragraphs(find.byType(SearchStub))) {
        expect(paragraph.textScaler.scale(10), 10);
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    for (final device in [scanIPhone, scanAndroid]) {
      for (final scale in const [1.0, 1.3, 1.5, 2.0, 3.1]) {
        final scrolls = scale >= 1.45;
        for (final vertical in const ['hotels', 'flights', 'cars']) {
          testWidgets(
            '${device.name} ${_pct(scale)} $vertical: '
            '${scrolls ? 'allowed: the capsule scrolls with the list, Back stays in the bar' : 'denied: the capsule stays in the bar beside Back'}',
            (tester) async {
              await _openResults(tester, device, scale, vertical);
              // Scrolled out of view, it is still built (offstage).
              final stub = find.byType(SearchStub, skipOffstage: false);
              expect(stub, findsOneWidget);
              final inBar = find.descendant(
                of: find.byType(DjlNavBar),
                matching: stub,
              );
              final inList = find.descendant(
                of: _resultsScroll(),
                matching: stub,
              );
              expect(inBar, scrolls ? findsNothing : findsOneWidget);
              expect(inList, scrolls ? findsOneWidget : findsNothing);
              // Back is in the bar either way.
              expect(
                find.descendant(
                  of: find.byType(DjlNavBar),
                  matching: backControl(),
                ),
                findsOneWidget,
              );
              final bar = tester.getRect(find.byType(DjlNavBar));
              final top = tester.getRect(stub).top;
              final position = tester
                  .state<ScrollableState>(_resultsScroll())
                  .position;
              final step = position.maxScrollExtent.clamp(0, 120).toDouble();
              position.jumpTo(step);
              await tester.pump();
              if (scrolls) {
                // It moved with the list and never sits over it.
                expect(tester.getRect(stub).top, moreOrLessEquals(top - step));
                expect(tester.getRect(stub).top, lessThan(bar.bottom + 1));
              } else {
                expect(tester.getRect(stub).top, top);
              }
              expect(tester.getRect(find.byType(DjlNavBar)), bar);
              // At rest, the capsule ends above the first result.
              position.jumpTo(0);
              await tester.pump();
              final list = tester.getRect(_resultsScroll());
              expect(
                tester.getRect(stub).bottom,
                lessThanOrEqualTo(scrolls ? list.bottom : list.top + .5),
              );
              expect(tester.takeException(), isNull);
            },
            variant: TargetPlatformVariant.only(device.platform),
          );
        }
      }
    }
  });
}

// ---------------------------------------------------------------------------
// 3. The car dates and times sheet's rule at AX5 (decisions 113, 118, 124).
// ---------------------------------------------------------------------------

Finder _footer() => find.byKey(sheetFooterKey);
Finder _done() =>
    find.descendant(of: _footer(), matching: find.byType(FilledButton));
Finder _inPlace() =>
    find.descendant(of: _footer(), matching: find.byType(Scrollable));
Finder _monthsScroll() => find
    .ancestor(
      of: find.byType(RangeCalendar, skipOffstage: false).first,
      matching: find.byType(Scrollable),
    )
    .first;
Finder _noticeEdge() => find.ancestor(
  of: _inPlace(),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is DecoratedBox &&
        widget.decoration is BoxDecoration &&
        ((widget.decoration as BoxDecoration).border?.bottom.width ?? 0) > 0 &&
        (widget.decoration as BoxDecoration).border?.top == BorderSide.none,
  ),
);

/// Opens the car dates and times sheet on [device] at [scale] with a
/// pick-up in the past, so its one rule shows.
Future<void> _openCarRule(
  WidgetTester tester,
  ScanDevice device,
  double scale,
) async {
  await launchScan(tester, device, scale, await scanServices());
  final search =
      CarSearchController(repository: _services(tester).cars, clock: _now)
        ..chooseDate(pickup: true, selection: DateTime(2027, 1, 7))
        ..chooseDate(pickup: false, selection: DateTime(2027, 1, 7))
        ..setTime(pickup: true, value: '07:30')
        ..setTime(pickup: false, value: '07:00');
  addTearDown(search.dispose);
  showRentalDatesSheet(_home(tester), search, pickup: true);
  await tester.pumpAndSettle();
}

void _carRuleTests() {
  group('decision 124 (3): the car rule notice at AX5', () {
    for (final (device, scale) in [
      (scanIPhone, 3.1),
      (scanAndroid, 3.1),
      (scanAndroid, 2.0),
    ]) {
      testWidgets(
        '${device.name} ${_pct(scale)} allowed: the rule shows whole, nothing '
        'to scroll in place and no scroll edge; the months scroll in the '
        'rest; Done stays pinned',
        (tester) async {
          await _openCarRule(tester, device, scale);
          expect(tester.takeException(), isNull, reason: 'no overflow');
          final rule = find.descendant(
            of: _footer(),
            matching: find.text(RentalRules.futurePickup),
          );
          expect(rule, findsOneWidget);
          final room = tester.getRect(_inPlace());
          final text = tester.getRect(rule);
          expect(text.top, greaterThanOrEqualTo(room.top - .5));
          expect(text.bottom, lessThanOrEqualTo(room.bottom + .5));
          expect(
            tester.state<ScrollableState>(_inPlace()).position.maxScrollExtent,
            0,
          );
          expect(_noticeEdge(), findsNothing);
          // No rule line is cut through.
          expect(paragraphDefects(_paragraph(tester, rule)), isEmpty);
          // Done: pinned, on screen and hittable, under the rule.
          final done = tester.getRect(_done());
          expect(_done().hitTestable(), findsOneWidget);
          expect(
            find.ancestor(of: _done(), matching: find.byType(Scrollable)),
            findsNothing,
          );
          expect(text.bottom, lessThanOrEqualTo(done.top + .5));
          expect(
            done.bottom,
            lessThanOrEqualTo(device.size.height - device.bottom + .5),
          );
          // The months keep a usable scrolling area: more than a fifth of
          // the sheet, and they scroll.
          final sheet = tester.getRect(find.byType(BottomSheet));
          final months = tester.getRect(_monthsScroll());
          expect(months.height / sheet.height, greaterThan(.2));
          expect(
            tester
                .state<ScrollableState>(_monthsScroll())
                .position
                .maxScrollExtent,
            greaterThan(0),
          );
          debugPrint(
            '${device.name} ${_pct(scale)} months share '
            '${(months.height / sheet.height * 100).toStringAsFixed(1)}%, '
            'rule ${text.height.toStringAsFixed(0)} pt',
          );
        },
        variant: TargetPlatformVariant.only(device.platform),
      );
    }

    testWidgets('320 pt phone at 310% denied: the 25% cap stays the '
        'fallback, with its scroll edge', (tester) async {
      const small = ScanDevice(
        'iOS 320x568',
        Size(320, 568),
        20,
        0,
        TargetPlatform.iOS,
      );
      await _openCarRule(tester, small, 3.1);
      final body = tester.getRect(find.byType(SheetScrollBody));
      expect(
        tester.getRect(_inPlace()).height,
        lessThanOrEqualTo(body.height * SheetScrollBody.noticeShare + .5),
      );
      expect(
        tester.state<ScrollableState>(_inPlace()).position.maxScrollExtent,
        greaterThan(0),
      );
      expect(_noticeEdge(), findsOneWidget);
      expect(_done().hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}

// ---------------------------------------------------------------------------
// 4. Chips keep one line in their sideways row (decisions 108 and 124).
// ---------------------------------------------------------------------------

void _chipTests() {
  group('decision 124 (4): chips keep one line', () {
    final settings = <(ScanDevice, double)>[
      ..._large,
      (scanIPhone, 1.94),
      (
        const ScanDevice('iOS 320', Size(320, 900), 20, 0, TargetPlatform.iOS),
        3.1,
      ),
    ];
    for (final (device, scale) in settings) {
      for (final vertical in const ['hotels', 'flights', 'cars']) {
        testWidgets(
          '${device.name} ${_pct(scale)} $vertical allowed: every chip label '
          'is one line, whole, inside the row; the chips share one height',
          (tester) async {
            await _openResults(tester, device, scale, vertical);
            final row = find.byType(ChipRow).last;
            final rowRect = tester.getRect(row);
            final chips = find.descendant(
              of: row,
              matching: find.byType(FilterChip),
            );
            expect(chips, findsWidgets);
            final heights = <double>{};
            for (final element in chips.evaluate()) {
              final chip = find.byElementPredicate((e) => e == element);
              final rect = tester.getRect(chip);
              heights.add(rect.height);
              expect(
                rect.width,
                lessThanOrEqualTo(rowRect.width - 2 * DjlSpace.gutter + .5),
              );
              expect(tester.widget<FilterChip>(chip).shape, isNull);
              final paragraph = _paragraph(tester, chip);
              expect(
                drawnLines(paragraph),
                hasLength(1),
                reason: paragraph.text.toPlainText(),
              );
              expect(paragraph.didExceedMaxLines, isFalse);
              expect(
                paragraph.getMaxIntrinsicWidth(double.infinity),
                lessThanOrEqualTo(paragraph.size.width + .5),
              );
            }
            // One line of the reader's size: the row's height does not
            // depend on a label's length.
            expect(
              heights.reduce((a, b) => a > b ? a : b) -
                  heights.reduce((a, b) => a < b ? a : b),
              lessThan(1),
            );
            expect(tester.takeException(), isNull);
          },
          variant: TargetPlatformVariant.only(device.platform),
        );
      }
    }

    testWidgets('iOS 100% denied: a label that fits is set at the reader\'s '
        'size', (tester) async {
      await _openResults(tester, scanIPhone, 1, 'cars');
      final chips = find.descendant(
        of: find.byType(ChipRow).last,
        matching: find.byType(FilterChip),
      );
      for (final element in chips.evaluate()) {
        final chip = find.byElementPredicate((e) => e == element);
        expect(_paragraph(tester, chip).textScaler.scale(10), 10);
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}

// ---------------------------------------------------------------------------
// 5. "(Toronto time)" whole at every size (decisions 95, 112 and 124).
// ---------------------------------------------------------------------------

void _placeTests() {
  group('decision 124 (5): "(Toronto time)" stays whole', () {
    const sentence =
        'USD 25.00 fee until Thu, Jan 7, 2027 · 15:00 (Toronto time)';

    for (final (device, scale) in _large) {
      testWidgets(
        '${device.name} ${_pct(scale)} allowed: the price details sheet\'s '
        'tier line keeps "(Toronto time)" and "Thu, Jan 7" on one line each, '
        'read as the exact sentence',
        (tester) async {
          final semantics = tester.ensureSemantics();
          await launchScan(tester, device, scale, await scanServices());
          AppNavigator.push(_home(tester), OfferDetailsRoute(compStay()));
          await tester.pumpAndSettle();
          final amount = find.descendant(
            of: find.byType(PriceStub),
            matching: find.byType(Amount),
          );
          await _reveal(tester, amount);
          await tester.tap(amount.first, warnIfMissed: false);
          await tester.pumpAndSettle();
          final line = keptText(sentence);
          await _reveal(tester, line.last);
          final paragraph = _paragraph(tester, line.last);
          for (final part in const ['(Toronto time)', 'Thu, Jan 7']) {
            expect(
              _linesOf(paragraph, part).toSet(),
              hasLength(1),
              reason: part,
            );
          }
          expect(paragraphDefects(paragraph), isEmpty);
          expect(
            find.bySemanticsLabel(RegExp(RegExp.escape(sentence))),
            findsWidgets,
          );
          expect(find.bySemanticsLabel(RegExp('\u00A0')), findsNothing);
          semantics.dispose();
        },
        variant: TargetPlatformVariant.only(device.platform),
      );
    }

    for (final (device, scale) in _large) {
      testWidgets(
        '${device.name} ${_pct(scale)} allowed: the cancellation quote '
        'sheet\'s tier sentence keeps its place and its date whole',
        (tester) async {
          await launchScan(
            tester,
            device,
            scale,
            await scanServices(
              trips: FakeTripsRepository(onGet: (_) async => stayTrip()),
            ),
          );
          AppNavigator.push(_home(tester), ReceiptRoute(stayTrip()));
          await tester.pumpAndSettle();
          await _reveal(tester, find.text('Review cancellation'));
          await tester.tap(find.text('Review cancellation'));
          await tester.pumpAndSettle();
          final defects = <String>[];
          for (final paragraph in paragraphsOnScreen()) {
            final text = plainText(paragraph.text.toPlainText());
            if (!text.contains('fee until')) continue;
            defects.addAll(paragraphDefects(paragraph));
            if (text.contains('(Toronto time)')) {
              expect(
                _linesOf(paragraph, '(Toronto time)').toSet(),
                hasLength(1),
              );
            }
          }
          expect(defects, isEmpty);
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(device.platform),
      );
    }

    testWidgets('allowed: a tier line at 310% across 300 to 430 pt never '
        'parts "(Toronto time)" or "Thu, Jan 7"; denied at 100%: it is drawn '
        'as before, the place bound', (tester) async {
      for (final scale in const [1.0, 3.1]) {
        for (var width = 300.0; width <= 430; width += 10) {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width + 40, 2000);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(20),
                  child: const TierLine(sentence, tier: TierTone.fee),
                ),
              ),
            ),
          );
          final paragraph = _paragraph(tester, keptText(sentence));
          for (final part in const ['(Toronto time)', 'Thu, Jan 7']) {
            expect(
              _linesOf(paragraph, part).toSet(),
              hasLength(1),
              reason: '$part at ${width.round()} pt, ${_pct(scale)}',
            );
          }
          if (scale == 1) {
            expect(
              tester.widget<Text>(keptText(sentence)).data,
              contains('(Toronto\u00A0time)'),
            );
          }
        }
      }
    });
  });
}

// ---------------------------------------------------------------------------
// 6. Section titles keep the 1.5x title cap (decision 124).
// ---------------------------------------------------------------------------

void _titleCapTests() {
  group('decision 124 (6): section titles keep the 1.5x title cap', () {
    /// Every header on screen: its paragraphs' scale and words.
    void expectCapped(WidgetTester tester, String where) {
      final headers = find.byWidgetPredicate(
        (widget) => widget is Semantics && (widget.properties.header ?? false),
      );
      var seen = 0;
      for (final element in headers.evaluate()) {
        final header = find.byElementPredicate((e) => e == element);
        for (final paragraph in _paragraphs(header)) {
          final text = paragraph.text.toPlainText();
          final size = (paragraph.text.style?.fontSize ?? 14);
          // Titles only: a header's own words, at a title size.
          if (size < DjlType.compactSize(17) - .01 || text.trim().isEmpty) {
            continue;
          }
          seen++;
          // A section heading followed by scaled labels grows with them
          // past the cap so it never renders smaller than them, and no
          // further (PM decision 134 (1)); every other title keeps the cap.
          final t = DjlType.of(element);
          // The labels the heading introduces: a SectionHead's own, a
          // section Heading's 13 pt captions; none for any other title.
          TextStyle? labels;
          element.visitAncestorElements((ancestor) {
            final widget = ancestor.widget;
            if (widget is SectionHead) labels = widget.labels;
            if (widget is Heading && !widget.large) labels = t.caption;
            return widget is! SectionHead && widget is! Heading;
          });
          final introduced = labels;
          final cap = size == t.section.fontSize && introduced != null
              ? SectionHead.capFor(
                  MediaQuery.textScalerOf(element),
                  t.section,
                  introduced,
                )
              : DjlType.titleScaleCap;
          expect(
            paragraph.textScaler.scale(10) / 10,
            lessThanOrEqualTo(cap + .001),
            reason: '"$text" on $where',
          );
          expect(splitWords(paragraph), isEmpty, reason: '"$text" on $where');
        }
      }
      expect(seen, greaterThan(0), reason: where);
    }

    for (final (device, scale) in [(scanIPhone, 3.1), (scanAndroid, 2.0)]) {
      final label = '${device.name} ${_pct(scale)}';
      testWidgets('$label allowed: Home\'s section headers, board titles '
          'and "Continue planning"', (tester) async {
        await launchScan(tester, device, scale, await scanServices());
        final scroll = tester
            .state<ScrollableState>(
              find
                  .byWidgetPredicate(
                    (widget) =>
                        widget is Scrollable &&
                        widget.axisDirection == AxisDirection.down,
                  )
                  .first,
            )
            .position;
        for (
          var offset = 0.0;
          offset <= scroll.maxScrollExtent;
          offset += scroll.viewportDimension / 2
        ) {
          scroll.jumpTo(offset);
          await tester.pump();
          expectCapped(tester, 'Explore at $offset');
        }
        expect(tester.takeException(), isNull);
      }, variant: TargetPlatformVariant.only(device.platform));

      testWidgets(
        '$label allowed: the hotel detail\'s section titles',
        (tester) async {
          await launchScan(tester, device, scale, await scanServices());
          AppNavigator.push(_home(tester), OfferDetailsRoute(compStay()));
          await tester.pumpAndSettle();
          final scroll = tester
              .state<ScrollableState>(
                find
                    .byWidgetPredicate(
                      (widget) =>
                          widget is Scrollable &&
                          widget.axisDirection == AxisDirection.down,
                    )
                    .last,
              )
              .position;
          for (
            var offset = 0.0;
            offset <= scroll.maxScrollExtent;
            offset += scroll.viewportDimension / 2
          ) {
            scroll.jumpTo(offset);
            await tester.pump();
            expectCapped(tester, 'hotel detail at $offset');
          }
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(device.platform),
      );

      testWidgets(
        '$label allowed: the destination picker\'s list heads',
        (tester) async {
          await launchScan(tester, device, scale, await scanServices());
          final search = HotelSearchController(
            repository: _services(tester).hotels,
            clock: _now,
          );
          addTearDown(search.dispose);
          showDestinationPicker(_home(tester), search);
          await tester.pumpAndSettle();
          expectCapped(tester, 'the destination picker');
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(device.platform),
      );
    }

    testWidgets('iOS 100% denied: a title at 100% is set at the reader\'s '
        'size', (tester) async {
      await launchScan(tester, scanIPhone, 1, await scanServices());
      final landmark = find.text('Continue planning');
      expect(_paragraph(tester, landmark).textScaler.scale(10), 10);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}
