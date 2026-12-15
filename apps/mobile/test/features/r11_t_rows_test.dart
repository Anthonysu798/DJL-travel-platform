// Round R11, lane T (PM decision 135 (7)): the B-5 and B-6 row alignment and
// fitting checks at the device pixel ratios of the shipped phones, 2.625
// and 3 (tester.view.devicePixelRatio), on 360 dp and 411 dp phones at 100%
// to 200%, with animations on and with disableAnimations true.
//
// * B-6 (pins M12): the flight dates sheet opens on a row boundary under its
//   header or its floating fields, also on the shorter 360 x 640 dp and
//   411 x 731 dp phones, where the departure's month cannot open at the top
//   and the sheet moves only as far as shows the day: no week, weekday or
//   heading row is cut there (none is left out as an empty band).
// * B-6 (M11): the hotel dates sheet opens on a row boundary in the same
//   matrix. Its pinned branch's alignment never moves the scroll on this
//   build (the open offset is the months' exact height), so M11 is
//   equivalent here; the one configuration that opened cut (a check-in in
//   the last bookable month) was defect R11-T-1, fixed at the R11 merge:
//   the tests below pin the fix.
// * B-5 (pins M05): choosing a day in another month on the car dates and
//   times sheet keeps the months where they are for assistive technology:
//   the day just chosen keeps its semantics node, so VoiceOver and TalkBack
//   stay on it.
// * B-5 (pins M22): the car sheet's summary line from 175% keeps each of its
//   units whole on one line ("Wed, May 12 ·", "10:30 –"), and inside the
//   sheet, at every text size including iOS AX5 on the 402 pt iPhone, where
//   the widest unit is set just small enough to fit.
//
// M03 (the no-break space in the string WordFit measures) is equivalent on
// every date and slot: see the r11 lane T report.
import 'dart:ui' as ui;

import 'package:djl_travel/core/travel_format.dart' show spokenDay;
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/fakes.dart';
import 'cars/car_catalog.dart';

/// The app's clock for the hotel and flight sheets: Dec 10, 2026, so the
/// months start at December 2026 and the hotel's last bookable month is
/// June 2028 (550 days).
DateTime _now() => DateTime(2026, 12, 10, 9);

/// Defect R11-T-1, found by this file and fixed at the R11 merge: with the
/// check-in in the last bookable month, below 150% text, the hotel dates
/// sheet opened with a row cut by its pinned header and left out (an empty
/// band up to a row tall). hotel_pickers.dart `_revealDay` aligned the
/// months in the first frame, while the scroll still sat past its end; the
/// scroll then sprang back to its end over some 40 frames, off the row
/// boundary, with animations off too. It now settles at the end at once
/// and aligns there.

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => 'animations ${reduced ? 'off' : 'on'}';

/// A phone [width] x [height] logical pixels at [ratio] device pixels to
/// the logical pixel.
Device _phone(
  double width,
  double height,
  double ratio, {
  TargetPlatform platform = TargetPlatform.android,
}) => Device(
  '${width.round()} x ${height.round()} @${ratio}x',
  Size(width * ratio, height * ratio),
  ratio,
  platform == TargetPlatform.iOS ? 62 : 24,
  platform == TargetPlatform.iOS ? 34 : 24,
  platform,
);

/// The 360 dp and 411 dp phones: the ones the golden devices use and the
/// shorter ones of the same widths, where a month late in the list cannot
/// open at the top.
const _sizes = [(360.0, 640.0), (360.0, 800.0), (411.0, 731.0), (411.0, 914.0)];
const _ratios = [2.625, 3.0];
const _textScales = [1.0, 1.5, 1.75, 2.0];

/// Pumps a screen with an Open button that runs [open], and opens it.
Future<void> _open(
  WidgetTester tester,
  Device device,
  double scale,
  bool reduced,
  void Function(BuildContext) open,
) async {
  applyDevice(tester, device, Reader(textScale: scale, reduceMotion: reduced));
  tester.view.physicalSize = device.physical;
  await tester.pumpWidget(
    themed(
      device,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => open(context),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

/// Every row the covered edge of a dates sheet's months cuts through
/// (WholeRows.cutRow): such a row is left out whole, an empty band under
/// the header or the fields. Empty when the sheet sits on a row boundary.
List<String> _cutRows(WidgetTester tester) => [
  for (final rows in tester.renderObjectList<RenderWholeRows>(
    find.byType(WholeRows),
  ))
    if (rows.attached && rows.geometry != null && rows.cutRow != null)
      'row ${rows.cutRow} cut by the edge at ${rows.coveredEdge}',
];

/// The day cell that reads [day] first.
Finder _dayCell(DateTime day) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(spokenDay(day))}'));

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBrandFonts);

  // -------------------------------------------------------------------------
  // B-6: the flight and hotel dates sheets open on a row boundary.
  // -------------------------------------------------------------------------
  group('135 (7) B-6 (pins M12): the flight dates sheet opens on a row '
      'boundary at 2.625x and 3x', () {
    final departures = [
      DateTime(2027, 1, 30),
      DateTime(2027, 5, 31),
      DateTime(2027, 8, 29),
      DateTime(2027, 11, 28),
    ];
    for (final (width, height) in _sizes) {
      for (final ratio in _ratios) {
        for (final scale in _textScales) {
          final device = _phone(width, height, ratio);
          testWidgets('${device.name} at ${_pct(scale)}', (tester) async {
            for (final reduced in const [false, true]) {
              for (final depart in departures) {
                final search = FlightSearchController(
                  repository: FakeFlightsRepository(),
                  clock: _now,
                )..chooseDates(depart: depart);
                await _open(
                  tester,
                  device,
                  scale,
                  reduced,
                  (context) => showFlightDatesSheet(context, search),
                );
                final when = '${_motion(reduced)}, departing $depart';
                // Denied under M12: on the shorter phones the months stop
                // where the departure shows and the edge cuts a row.
                expect(_cutRows(tester), isEmpty, reason: when);
                expect(_dayCell(depart), findsOneWidget, reason: when);
                expect(tester.takeException(), isNull, reason: when);
                await _close(tester);
                search.dispose();
              }
            }
          });
        }
      }
    }
  });

  group('135 (7) B-6 (M11): the hotel dates sheet opens on a row boundary '
      'at 2.625x and 3x', () {
    final checkIns = [
      DateTime(2027, 1, 30),
      DateTime(2027, 5, 31),
      DateTime(2027, 8, 29),
      DateTime(2027, 11, 28),
      DateTime(2028, 5, 28),
    ];
    for (final (width, height) in _sizes) {
      for (final ratio in _ratios) {
        for (final scale in _textScales) {
          final device = _phone(width, height, ratio);
          testWidgets('${device.name} at ${_pct(scale)}', (tester) async {
            for (final reduced in const [false, true]) {
              for (final checkIn in checkIns) {
                final search =
                    HotelSearchController(
                      repository: FakeHotelsRepository(),
                      clock: _now,
                    )..chooseRange(
                      checkIn: checkIn,
                      checkOut: checkIn.add(const Duration(days: 2)),
                    );
                await _open(
                  tester,
                  device,
                  scale,
                  reduced,
                  (context) =>
                      showStayDatesPicker(context, search, checkOut: false),
                );
                final when = '${_motion(reduced)}, check-in $checkIn';
                expect(_cutRows(tester), isEmpty, reason: when);
                expect(tester.takeException(), isNull, reason: when);
                await _close(tester);
                search.dispose();
              }
            }
          });
        }
      }
    }

    // The defect this round's tests found (R11-T-1, fixed at the merge):
    // with the check-in in the last bookable month the months cannot open
    // with that month at the top (the scroll ends first). Below 150% text
    // the sheet opened with a week cut by the pinned header and left out,
    // an empty band up to a row tall, on the 402 pt iPhone and the 411 dp
    // and 360 dp phones.
    for (final (device, scale) in [
      (_phone(402, 874, 3, platform: TargetPlatform.iOS), 1.0),
      (_phone(402, 874, 3, platform: TargetPlatform.iOS), 1.3),
      (_phone(411, 914, 2.625), 1.0),
      (_phone(360, 800, 2.625), 1.0),
      (_phone(360, 800, 3), 1.3),
    ]) {
      testWidgets(
        '${device.name} at ${_pct(scale)}: a check-in in the last bookable '
        'month (June 2028) (defect R11-T-1)',
        (tester) async {
          for (final reduced in const [false, true]) {
            final search =
                HotelSearchController(
                  repository: FakeHotelsRepository(),
                  clock: _now,
                )..chooseRange(
                  checkIn: DateTime(2028, 6, 10),
                  checkOut: DateTime(2028, 6, 12),
                );
            await _open(
              tester,
              device,
              scale,
              reduced,
              (context) =>
                  showStayDatesPicker(context, search, checkOut: false),
            );
            expect(_cutRows(tester), isEmpty, reason: _motion(reduced));
            expect(_dayCell(DateTime(2028, 6, 10)), findsOneWidget);
            await _close(tester);
            search.dispose();
          }
        },
      );
    }
  });

  // -------------------------------------------------------------------------
  // B-5: the car dates and times sheet.
  // -------------------------------------------------------------------------
  group('135 (7) B-5 (pins M05): choosing a day in another month keeps the '
      'chosen day\'s semantics node, so the screen reader stays on it', () {
    for (final (width, height) in const [(360.0, 800.0), (411.0, 914.0)]) {
      for (final ratio in _ratios) {
        for (final scale in _textScales) {
          final device = _phone(width, height, ratio);
          testWidgets('${device.name} at ${_pct(scale)}', (tester) async {
            final semantics = tester.ensureSemantics();
            for (final reduced in const [false, true]) {
              for (final pickup in const [true, false]) {
                final search = CarSearchController(
                  repository: FakeCarsRepository(),
                  clock: () => carsNow,
                );
                search
                  ..pickupDate = DateTime(2027, 1, 28)
                  ..dropoffDate = DateTime(2027, 1, 30);
                await _open(
                  tester,
                  device,
                  scale,
                  reduced,
                  (context) =>
                      showRentalDatesSheet(context, search, pickup: pickup),
                );
                final when =
                    '${_motion(reduced)}, setting the '
                    '${pickup ? 'pick-up' : 'drop-off'}';
                // A day in the month after the one the sheet opened on.
                final day = DateTime(2027, 2, 2);
                final cell = _dayCell(day);
                await tester.ensureVisible(cell);
                await tester.pumpAndSettle();
                final node = tester.getSemantics(cell);
                final id = node.id;
                final at = tester.getRect(cell);
                node.owner!.performAction(id, SemanticsAction.tap);
                await tester.pumpAndSettle();
                // Denied under M05: the opening month's key follows the end
                // being set into February, the months' elements are moved
                // and rebuilt, and the chosen day gets a new node (the
                // screen reader loses its place).
                expect(tester.getSemantics(cell).id, id, reason: when);
                expect(
                  tester.getSemantics(cell).flagsCollection.isSelected,
                  ui.Tristate.isTrue,
                  reason: when,
                );
                expect(tester.getRect(cell), at, reason: when);
                expect(tester.takeException(), isNull, reason: when);
                await _close(tester);
                search.dispose();
              }
            }
            semantics.dispose();
          });
        }
      }
    }
  });

  group('135 (7) B-5 (pins M22): the car summary line keeps each unit whole '
      'on one line and inside the sheet', () {
    /// Each run of the summary ends' text between ordinary spaces (a unit
    /// bound with no-break spaces), with the global boxes of its glyphs.
    List<({String unit, List<Rect> boxes})> units(WidgetTester tester) {
      final out = <({String unit, List<Rect> boxes})>[];
      for (final element
          in find
              .descendant(
                of: find.byType(RentalSummaryEnd),
                matching: find.byType(RichText),
              )
              .evaluate()) {
        final paragraph = element.renderObject! as RenderParagraph;
        final text = paragraph.text.toPlainText();
        var start = 0;
        for (final part in text.split(' ')) {
          final boxes = <Rect>[];
          for (var i = start; i < start + part.length; i++) {
            if (RegExp('[\\s ⁠]').hasMatch(text[i])) continue;
            for (final box
                in paragraph
                    .getBoxesForSelection(
                      TextSelection(baseOffset: i, extentOffset: i + 1),
                      boxHeightStyle: ui.BoxHeightStyle.max,
                    )
                    .take(1)) {
              boxes.add(
                Rect.fromPoints(
                  paragraph.localToGlobal(box.toRect().topLeft),
                  paragraph.localToGlobal(box.toRect().bottomRight),
                ),
              );
            }
          }
          if (boxes.isNotEmpty) out.add((unit: part, boxes: boxes));
          start += part.length + 1;
        }
      }
      return out;
    }

    final rentals = [
      (DateTime(2027, 5, 12), DateTime(2027, 5, 19), '10:30', '12:30'),
      (DateTime(2027, 9, 29), DateTime(2027, 10, 27), '20:30', '22:30'),
      (DateTime(2027, 2, 24), DateTime(2027, 2, 28), '08:00', '09:30'),
    ];
    for (final (device, scales) in [
      for (final ratio in _ratios) ...[
        (_phone(360, 800, ratio), const [1.75, 2.0]),
        (_phone(411, 914, ratio), const [1.75, 2.0]),
        (
          _phone(402, 874, ratio, platform: TargetPlatform.iOS),
          const [1.75, 2.0, 3.12],
        ),
      ],
    ]) {
      for (final scale in scales) {
        testWidgets('${device.name} at ${_pct(scale)}', (tester) async {
          for (final reduced in const [false, true]) {
            for (final (pickup, dropoff, from, to) in rentals) {
              final search = CarSearchController(
                repository: FakeCarsRepository(),
                clock: () => carsNow,
              );
              search
                ..pickupDate = pickup
                ..dropoffDate = dropoff
                ..pickupTime = from
                ..dropoffTime = to;
              await _open(
                tester,
                device,
                scale,
                reduced,
                (context) =>
                    showRentalDatesSheet(context, search, pickup: true),
              );
              final when = '${_motion(reduced)}, $pickup $from to $dropoff $to';
              final all = units(tester);
              expect(all, isNotEmpty, reason: when);
              final sheet = tester.getRect(find.byType(RentalDatesSheet));
              for (final (:unit, :boxes) in all) {
                // Denied under M22 at AX5 on the iPhone: "Wed, May 12 ·" is
                // wider than the line and breaks inside the date.
                for (final box in boxes) {
                  expect(
                    (box.top - boxes.first.top).abs(),
                    lessThan(.5),
                    reason: '$when: "$unit" is broken across lines',
                  );
                  expect(box.left, greaterThanOrEqualTo(sheet.left - .01));
                  expect(box.right, lessThanOrEqualTo(sheet.right + .01));
                }
              }
              expect(tester.takeException(), isNull, reason: when);
              await _close(tester);
              search.dispose();
            }
          }
        });
      }
    }
  });
}
