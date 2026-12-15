// Round R8b merge, PM decision 130 (rulings on the R8b lane reports):
//
// (1) a cancelled or cancellation-pending receipt's Cancellation document
//     keeps its slot and holds one sentence instead of the terms;
// (2) on a narrow phone the date sheets narrow their months' side padding
//     (down to 12 pt/dp) so seven day targets of 44 pt / 48 dp fit side by
//     side; day targets never overlap;
// (3) from 150% text the hotel dates sheet behaves like the flight one:
//     scrolling down takes the fields away, scrolling up brings them back;
// (5) the doc of DjlPill.dropRingSlot describes its real use;
// (6) the orphaned receipt_refund_* component screen goldens are gone;
// (8) the checkout consent row's spoken label is the drawn words' exact
//     characters: no no-break space inside "USD 486.00" or any amount.
//
// (4) is in r8c_stay_panel_test.dart (read with the test font, as lane N
// found it); (7) is in apps/staff (src/lib/rate-limited.test.ts); (9) is
// in test/goldens/r7_goldens_test.dart. Synthetic data only.
import 'dart:io';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_format.dart' show spokenDay;
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/fakes.dart';
import 'checkout/checkout_fixtures.dart';
import 'trips/trip_fixtures.dart';

DateTime _now() => DateTime(2027, 1, 7, 9);

const _platforms = [TargetPlatform.iOS, TargetPlatform.android];

String _name(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? 'iOS' : 'Android';

String _pct(double scale) => '${(scale * 100).round()}%';

double _target(TargetPlatform platform) => platform == TargetPlatform.iOS
    ? DjlSpace.targetIos
    : DjlSpace.targetAndroid;

void _view(
  WidgetTester tester,
  Size size, {
  double top = 0,
  double bottom = 0,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  final padding = FakeViewPadding(top: top, bottom: bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
}

Widget _app(
  Widget home, {
  double scale = 1,
  TargetPlatform platform = TargetPlatform.iOS,
  AppServices? services,
}) {
  final app = MaterialApp(
    theme: travelAppTheme(platform: platform),
    onGenerateRoute: AppRouter.onGenerateRoute,
    onUnknownRoute: AppRouter.onUnknownRoute,
    builder: (context, page) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale), supportsAnnounce: true),
      child: page!,
    ),
    home: home,
  );
  return services == null ? app : AppScope(services: services, child: app);
}

Widget _opener(void Function(BuildContext context) open) => Scaffold(
  body: Center(
    child: Builder(
      builder: (context) =>
          TextButton(onPressed: () => open(context), child: const Text('Open')),
    ),
  ),
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

/// Every calendar day laid out: the day's own node (its full date and
/// role), sized as its target.
Finder _days() => find.descendant(
  of: find.byType(RangeCalendar),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.button == true &&
        RegExp(r', 20\d\d').hasMatch(widget.properties.label ?? ''),
    description: 'calendar day',
  ),
);

/// Opens the dates sheet [sheet] ("hotel", "flight", "car") on a phone
/// [width] wide.
Future<void> _openDates(
  WidgetTester tester,
  String sheet, {
  required TargetPlatform platform,
  required double width,
}) async {
  _view(tester, Size(width, 860));
  final Widget opener;
  switch (sheet) {
    case 'hotel':
      final search = HotelSearchController(
        repository: FakeHotelsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      opener = _opener(
        (context) => showStayDatesPicker(context, search, checkOut: false),
      );
    case 'flight':
      final search =
          FlightSearchController(
            repository: FakeFlightsRepository(),
            clock: _now,
          )..chooseDates(
            depart: DateTime(2027, 2, 7),
            returnDate: DateTime(2027, 2, 14),
          );
      addTearDown(search.dispose);
      opener = _opener(
        (context) =>
            showFlightDatesSheet(context, search, end: FlightDateEnd.ret),
      );
    default:
      final search = CarSearchController(
        repository: FakeCarsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      opener = _opener(
        (context) => showRentalDatesSheet(context, search, pickup: true),
      );
  }
  await tester.pumpWidget(_app(opener, platform: platform));
  await _open(tester);
}

const _cancelledSentence =
    'This booking is cancelled. No further changes can be made.';
const _pendingSentence =
    'Cancellation requested. This receipt updates when the supplier '
    'confirms.';
const _terms = 'Cancel before the deadline for a refund less a USD 25.00 fee.';

/// Opens the receipt for [trip] on [platform] over a plain page.
Future<void> _receipt(
  WidgetTester tester,
  TargetPlatform platform,
  Trip trip, {
  double scale = 1,
}) async {
  await tester.runAsync(loadBrandFonts);
  _view(tester, const Size(402, 3000), top: 62, bottom: 34);
  final session = await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    _app(
      const Scaffold(body: Center(child: Text('Under the page'))),
      platform: platform,
      scale: scale,
      services: testServices(
        session,
        trips: FakeTripsRepository(onGet: (_) async => trip),
      ),
    ),
  );
  AppNavigator.push(
    tester.element(find.text('Under the page')),
    ReceiptRoute(trip),
  );
  await tester.pumpAndSettle();
}

/// Every label, value and hint in the semantics tree.
List<String> _spoken(WidgetTester tester) {
  final words = <String>[];
  void visit(SemanticsNode node) {
    words.addAll([node.label, node.value, node.hint, node.tooltip]);
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  final root =
      tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode;
  if (root != null) visit(root);
  return words.where((w) => w.isNotEmpty).toList();
}

/// [text] as drawn, its units bound or not, built offstage too.
Finder _drawn(String text) => find.byWidgetPredicate((widget) {
  final drawn = switch (widget) {
    Text(:final data?) => data,
    Text(:final textSpan?) => textSpan.toPlainText(),
    _ => null,
  };
  return drawn != null &&
      drawn.replaceAll('\u00A0', ' ').replaceAll('\u2060', '') == text;
}, skipOffstage: false);

/// The characters a line binder draws that are never spoken: the no-break
/// space and the word joiner.
final _binders = RegExp('[ ⁠ ]');

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });

  // -------------------------------------------------------------------------
  group('130 (1): a cancelled or cancellation-pending receipt\'s '
      'Cancellation document holds one sentence', () {
    for (final platform in _platforms) {
      for (final scale in const [1.0, 2.0]) {
        for (final (status, sentence, other) in const [
          ('cancelled', _cancelledSentence, _pendingSentence),
          ('cancellation_pending', _pendingSentence, _cancelledSentence),
        ]) {
          testWidgets('${_name(platform)} at ${_pct(scale)}: a $status '
              'receipt reads "$sentence" under the Cancellation heading, in '
              'the document\'s slot', (tester) async {
            await _receipt(
              tester,
              platform,
              stayTrip(status: status, cancellation: null),
              scale: scale,
            );
            final heading = find.text('Cancellation');
            expect(heading, findsOneWidget);
            final words = find.text(sentence);
            expect(words, findsOneWidget);
            expect(find.text(other), findsNothing);
            expect(find.textContaining(_terms), findsNothing);
            // In the same document, under its heading.
            final document = find.ancestor(
              of: heading,
              matching: find.byType(DjlDocument),
            );
            expect(
              find.descendant(of: document.first, matching: words),
              findsOneWidget,
            );
            expect(
              tester.getTopLeft(words).dy,
              greaterThan(tester.getBottomLeft(heading).dy),
            );
            expect(tester.takeException(), isNull);
          });
        }
      }

      for (final status in const ['confirmed', 'pending', 'held', 'declined']) {
        testWidgets('${_name(platform)}: denied, a $status receipt holds '
            'neither sentence', (tester) async {
          await _receipt(tester, platform, stayTrip(status: status));
          expect(find.text(_cancelledSentence), findsNothing);
          expect(find.text(_pendingSentence), findsNothing);
        });
      }
    }
  });

  // -------------------------------------------------------------------------
  group('130 (2): on a narrow phone seven day targets fit side by side; '
      'they never overlap', () {
    for (final sheet in const ['hotel', 'flight', 'car']) {
      for (final platform in _platforms) {
        final widths = platform == TargetPlatform.android
            ? const [360.0, 411.0]
            : const [375.0, 402.0];
        for (final width in widths) {
          testWidgets('${_name(platform)} $sheet dates, ${width.round()} '
              'wide: every day is a ${_target(platform).round()} target, '
              'none overlaps its neighbour, the months keep at least 12 of '
              'side padding', (tester) async {
            await _openDates(tester, sheet, platform: platform, width: width);
            expect(tester.takeException(), isNull);
            final target = _target(platform);
            final rows = <double, List<Rect>>{};
            for (final day in _days().evaluate()) {
              final box = day.renderObject! as RenderBox;
              final rect = box.localToGlobal(Offset.zero) & box.size;
              expect(rect.width, greaterThanOrEqualTo(target - .01));
              expect(rect.height, greaterThanOrEqualTo(target - .01));
              expect(rect.left, greaterThanOrEqualTo(DjlSpace.sm - .01));
              expect(rect.right, lessThanOrEqualTo(width - DjlSpace.sm + .01));
              rows.putIfAbsent(rect.top.roundToDouble(), () => []).add(rect);
            }
            expect(rows, isNotEmpty);
            for (final row in rows.values) {
              row.sort((a, b) => a.left.compareTo(b.left));
              for (var i = 1; i < row.length; i++) {
                expect(
                  row[i].left,
                  greaterThanOrEqualTo(row[i - 1].right - .01),
                  reason: 'day targets ${row[i - 1]} and ${row[i]} overlap',
                );
              }
            }
          });
        }
      }
    }

    // Round R8 review: below the narrowest width the 12 pt floor serves
    // (332 pt on iOS, 360 dp on Android) a day row keeps the platform's
    // minimum height, and its 64 pt cap above.
    for (final platform in _platforms) {
      testWidgets('${_name(platform)}: a day is never shorter than the '
          'platform target', (tester) async {
        late double narrow;
        late double wide;
        late double target;
        await tester.pumpWidget(
          _app(
            Builder(
              builder: (context) {
                narrow = RangeCalendar.dayHeight(context, 280);
                wide = RangeCalendar.dayHeight(context, 700);
                target = DjlSpace.target(context);
                return const SizedBox();
              },
            ),
            platform: platform,
          ),
        );
        expect(target, _target(platform));
        expect(narrow, target);
        expect(wide, 64);
      });
    }

    testWidgets('a 360 dp Android phone: the months narrow their padding to '
        'exactly 12 dp, and a golden phone keeps the sheets\' own', (
      tester,
    ) async {
      Future<double> left(String sheet, double width) async {
        await tester.pumpWidget(const SizedBox());
        await _openDates(
          tester,
          sheet,
          platform: TargetPlatform.android,
          width: width,
        );
        final lefts = [
          for (final day in _days().evaluate())
            (day.renderObject! as RenderBox).localToGlobal(Offset.zero).dx,
        ]..sort();
        // A week's first column (any month whose first starts on a Sunday,
        // or any full week).
        return lefts.first;
      }

      expect(await left('hotel', 360), closeTo(12, .01));
      expect(await left('flight', 360), closeTo(12, .01));
      expect(await left('car', 360), closeTo(12, .01));
      expect(await left('hotel', 411), closeTo(DjlSpace.gutter, .01));
      expect(await left('flight', 411), closeTo(DjlSpace.md, .01));
      expect(await left('car', 411), closeTo(14, .01));
    });
  });

  // -------------------------------------------------------------------------
  group('130 (3): from 150% text the hotel dates fields leave on a scroll '
      'down and come back on a scroll up', () {
    for (final platform in _platforms) {
      for (final scale in const [1.5, 2.0]) {
        testWidgets('${_name(platform)} at ${_pct(scale)}: the sheet opens '
            'on the check-in\'s month with the fields over it; down takes '
            'them away, up brings them back', (tester) async {
          _view(tester, Size(platform == TargetPlatform.iOS ? 402 : 411, 874));
          final search =
              HotelSearchController(
                repository: FakeHotelsRepository(),
                clock: _now,
              )..chooseRange(
                checkIn: DateTime(2027, 6, 10),
                checkOut: DateTime(2027, 6, 12),
              );
          addTearDown(search.dispose);
          await tester.pumpWidget(
            _app(
              _opener(
                (context) =>
                    showStayDatesPicker(context, search, checkOut: false),
              ),
              platform: platform,
              scale: scale,
            ),
          );
          await _open(tester);
          // Below 175% the two fields; from 175% the one summary line.
          final field =
              djlCondenses(tester.element(find.byType(RangeCalendar).first))
              ? find.byType(RangeSummaryLine, skipOffstage: false)
              : _drawn('Check-in');
          final months = find
              .ancestor(
                of: find.byType(RangeCalendar).first,
                matching: find.byType(Scrollable),
              )
              .first;
          Rect view() => tester.getRect(months);
          bool shown() {
            if (field.evaluate().isEmpty) return false;
            final rect = tester.getRect(field.first);
            return rect.top >= view().top - .5 && rect.bottom <= view().bottom;
          }

          // At open: the fields at the top, June's heading right under them.
          expect(shown(), isTrue, reason: 'the fields show at open');
          final june = find.text('June 2027');
          expect(june, findsOneWidget);
          expect(
            tester.getTopLeft(june).dy,
            greaterThan(tester.getBottomLeft(field.first).dy),
          );
          expect(tester.getTopLeft(june).dy, lessThan(view().center.dy));
          // Down: the fields leave with the months.
          await tester.drag(months, const Offset(0, -500));
          await tester.pumpAndSettle();
          expect(shown(), isFalse, reason: 'a scroll down takes them away');
          // Up, still far from the top: they come back in over the months.
          await tester.drag(months, const Offset(0, 260));
          await tester.pumpAndSettle();
          expect(
            tester.state<ScrollableState>(months).position.pixels,
            greaterThan(200),
          );
          expect(shown(), isTrue, reason: 'a scroll up brings them back');
          expect(tester.getTopLeft(field.first).dy, lessThan(view().top + 40));
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final platform in _platforms) {
      testWidgets('${_name(platform)} at 150%: the flight dates fields, '
          'which float the same way, also come back on a scroll up', (
        tester,
      ) async {
        _view(tester, Size(platform == TargetPlatform.iOS ? 402 : 411, 874));
        final search =
            FlightSearchController(
              repository: FakeFlightsRepository(),
              clock: _now,
            )..chooseDates(
              depart: DateTime(2027, 6, 7),
              returnDate: DateTime(2027, 6, 14),
            );
        addTearDown(search.dispose);
        await tester.pumpWidget(
          _app(
            _opener(
              (context) =>
                  showFlightDatesSheet(context, search, end: FlightDateEnd.ret),
            ),
            platform: platform,
            scale: 1.5,
          ),
        );
        await _open(tester);
        final field = _drawn('Depart');
        final months = find
            .ancestor(
              of: find.byType(RangeCalendar).first,
              matching: find.byType(Scrollable),
            )
            .first;
        bool shown() {
          if (field.evaluate().isEmpty) return false;
          final rect = tester.getRect(field.first);
          final view = tester.getRect(months);
          return rect.top >= view.top - .5 && rect.bottom <= view.bottom;
        }

        expect(shown(), isTrue);
        await tester.drag(months, const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(shown(), isFalse);
        await tester.drag(months, const Offset(0, 260));
        await tester.pumpAndSettle();
        expect(shown(), isTrue);
      });
    }

    // Round R8 review: a day late in its month opens in view, under the
    // fields, at every size the fields float (the R8a build showed it).
    for (final (platform, size, scale) in const [
      (TargetPlatform.iOS, Size(402, 874), 3.1),
      (TargetPlatform.iOS, Size(402, 874), 2.0),
      (TargetPlatform.iOS, Size(375, 667), 2.0),
      (TargetPlatform.android, Size(411, 914), 2.0),
      (TargetPlatform.android, Size(360, 800), 2.0),
    ]) {
      for (final checkOut in const [false, true]) {
        final end = checkOut ? 'check-out' : 'check-in';
        testWidgets('${_name(platform)} ${size.width.round()} at '
            '${_pct(scale)}: a $end late in its month opens in view, under '
            'the fields', (tester) async {
          _view(tester, size);
          final checkIn = DateTime(2027, 6, checkOut ? 26 : 28);
          final checkOutDay = DateTime(2027, 6, 30);
          final search = HotelSearchController(
            repository: FakeHotelsRepository(),
            clock: _now,
          )..chooseRange(checkIn: checkIn, checkOut: checkOutDay);
          addTearDown(search.dispose);
          await tester.pumpWidget(
            _app(
              _opener(
                (context) =>
                    showStayDatesPicker(context, search, checkOut: checkOut),
              ),
              platform: platform,
              scale: scale,
            ),
          );
          await _open(tester);
          final spoken = spokenDay(checkOut ? checkOutDay : checkIn);
          final day = find.descendant(
            of: find.byType(RangeCalendar),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics &&
                  (widget.properties.label?.startsWith(spoken) ?? false),
            ),
          );
          expect(day, findsOneWidget);
          final months = find
              .ancestor(
                of: find.byType(RangeCalendar).first,
                matching: find.byType(Scrollable),
              )
              .first;
          final view = tester.getRect(months);
          final rect = tester.getRect(day);
          final fields = find.byKey(hotelDatesFieldsKey);
          expect(fields, findsOneWidget);
          final header = tester.getRect(
            find
                .descendant(of: fields, matching: find.byType(ColoredBox))
                .first,
          );
          // The fields show whole at the top, over the months.
          expect(header.top, greaterThanOrEqualTo(view.top - .5));
          // The day sits whole between them and the end of the scroll.
          expect(rect.bottom, lessThanOrEqualTo(view.bottom + .5));
          expect(rect.top, greaterThanOrEqualTo(header.bottom - .5));
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('below 150% the fields stay pinned as before', (tester) async {
      _view(tester, const Size(402, 874));
      final search = HotelSearchController(
        repository: FakeHotelsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      await tester.pumpWidget(
        _app(
          _opener(
            (context) => showStayDatesPicker(context, search, checkOut: false),
          ),
        ),
      );
      await _open(tester);
      final field = _drawn('Check-in');
      final before = tester.getTopLeft(field);
      final months = find
          .ancestor(
            of: find.byType(RangeCalendar).first,
            matching: find.byType(Scrollable),
          )
          .first;
      final position = tester.state<ScrollableState>(months).position;
      final initial = position.pixels;
      await tester.dragFrom(
        tester.getRect(months).center,
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(initial));
      expect(tester.getTopLeft(field), before);
    });
  });

  // -------------------------------------------------------------------------
  test('130 (5): DjlPill.dropRingSlot\'s doc names both platforms\' checkout '
      'docks', () {
    final source = File('lib/ui/actions.dart').readAsStringSync();
    final doc = source
        .substring(0, source.indexOf('class DjlPill extends'))
        .trimRight()
        .split('\n')
        .reversed
        .takeWhile((line) => line.startsWith('///'))
        .toList()
        .reversed
        .map((line) => line.replaceFirst(RegExp(r'^/// ?'), ''))
        .join(' ');
    expect(doc, contains('[dropRingSlot]'));
    expect(doc, isNot(contains('the iOS checkout dock')));
    expect(doc, contains('iOS and Android'));
  });

  // -------------------------------------------------------------------------
  test('130 (6): the orphaned receipt_refund_* screen goldens are deleted, '
      'and no golden test names them', () {
    for (final device in const ['ios', 'android']) {
      for (final name in const [
        'receipt_refund_pending_100',
        'receipt_refund_pending_200',
        'receipt_refund_settled_100',
      ]) {
        expect(
          File(
            'test/goldens/components/screens/$device/$name.png',
          ).existsSync(),
          isFalse,
          reason: '$device/$name.png',
        );
      }
    }
    expect(
      File('test/goldens/components/screens.dart').readAsStringSync(),
      isNot(contains('receipt_refund')),
    );
  });

  // -------------------------------------------------------------------------
  group('130 (8): the consent row is read with the drawn words\' exact '
      'characters', () {
    const sentence = 'I accept the total of USD 486.00 and the booking terms.';
    for (final platform in _platforms) {
      testWidgets('${_name(platform)}: at every width and size where the '
          'row binds "USD 486.00", its label has no no-break space', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        var bound = 0;
        for (final scale in const [1.0, 1.5, 2.0, 3.1]) {
          for (var width = 150.0; width <= 420; width += 6) {
            _view(tester, Size(width + 40, 900));
            await tester.pumpWidget(
              _app(
                Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(20),
                    child: ConsentRow(
                      tileKey: const ValueKey('consent'),
                      text: sentence,
                      emphasis: 'USD 486.00',
                      value: false,
                      onChanged: (_) {},
                    ),
                  ),
                ),
                platform: platform,
                scale: scale,
              ),
            );
            final drawn = tester
                .renderObject<RenderParagraph>(
                  find.descendant(
                    of: find.byType(ConsentRow),
                    matching: find.byType(RichText),
                  ),
                )
                .text
                .toPlainText();
            if (_binders.hasMatch(drawn)) bound++;
            for (final words in _spoken(tester)) {
              expect(
                _binders.hasMatch(words),
                isFalse,
                reason: '"$words" at ${width.round()} wide, ${_pct(scale)}',
              );
            }
            expect(
              _spoken(tester).where((words) => words.contains('I accept')),
              isNotEmpty,
            );
            expect(
              _spoken(tester).firstWhere((w) => w.contains('I accept')),
              contains(sentence),
            );
          }
        }
        // The check is real: the row did bind the amount somewhere.
        expect(bound, greaterThan(0));
        handle.dispose();
      });
    }

    for (final device in devices) {
      for (final scale in [1.0, 2.0, if (device.ios) 3.1]) {
        testWidgets('${device.name} at ${_pct(scale)}: no label, value or '
            'hint on the checkout page carries a no-break space', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await tester.runAsync(loadBrandFonts);
          applyDevice(tester, device, Reader(textScale: scale));
          tester.view.physicalSize = device.physical;
          final session = await testSession(signedInAs: 'traveler_A');
          final checkout = FakeCheckoutRepository(
            onQuote: (_) async => compStayQuote(),
            cancellation: CancellationStatus.fromJson(compFeeTier),
          );
          await tester.pumpWidget(
            AppScope(
              services: testServices(
                session,
                checkout: checkout,
                today: compNow,
              ),
              child: themed(
                device,
                CheckoutPage(
                  session: session,
                  repository: checkout,
                  offer: compStay(),
                ),
              ),
            ),
          );
          await settle(tester);
          final consent = find.byKey(const ValueKey('checkout-consent'));
          await tester.ensureVisible(consent);
          await settle(tester);
          for (final words in _spoken(tester)) {
            expect(_binders.hasMatch(words), isFalse, reason: '"$words"');
          }
          handle.dispose();
        });
      }
    }
  });
}
