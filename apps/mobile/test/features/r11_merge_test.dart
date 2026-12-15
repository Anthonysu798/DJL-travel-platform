// Round R11, merge step: defect R11-T-1 (found by lane T, fixed in
// hotel_pickers.dart `_revealDay`).
//
// With the check-in in the last bookable month the months cannot open with
// that month at the top: the months end first, and the opening offset lies
// past the end of the scroll. The sheet aligned its rows in the first frame,
// while the scroll still sat past its end, and the scroll then sprang back
// to its end over some 40 frames, off a row boundary (PM decision 134 (1),
// FB-IOS-2 and FAB-4) and with motion nobody asked for, with animations off
// too. Now it settles at the end at once and aligns its rows there.
//
// Every case: the 402 pt iPhone, the 411 dp and 360 dp phones, at 100%,
// 130%, 150%, 175% and 200% (and iOS AX5), with animations on and with
// disableAnimations true; the sheet opens on a row boundary, the check-in
// shows above Done, and the scroll comes to rest within the first frames.
//
// Defect R11-M-1, found while proving that fix (hotel_pickers.dart
// `_monthHeight`): the sheet opens on the check-in's month by summing the
// heights of the months before it without building them, and counted each
// month's heading as one line. At AX5 on an iPhone narrower than 402 pt
// (375 pt, 390 pt) the longer headings ("September 2027", "February 2028")
// wrap, the sum fell short by a line a month, and from about February 2028
// the sheet opened on an earlier month: the check-in out of view, not
// built, so not aligned, and a row cut under the floating fields. The
// heading's lines are now measured in its room.
import 'package:djl_travel/core/travel_format.dart' show spokenDay;
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/fakes.dart';

/// Dec 10, 2026: the hotel's last bookable day is June 12, 2028 (550 days).
DateTime _now() => DateTime(2026, 12, 10, 9);

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => 'animations ${reduced ? 'off' : 'on'}';

Device _phone(double width, double height, double ratio, TargetPlatform os) =>
    Device(
      '${os == TargetPlatform.iOS ? 'iOS' : 'Android'} '
      '${width.round()} x ${height.round()} @${ratio}x',
      Size(width * ratio, height * ratio),
      ratio,
      os == TargetPlatform.iOS ? 62 : 24,
      os == TargetPlatform.iOS ? 34 : 24,
      os,
    );

/// The months' scroll of the open dates sheet.
Finder _monthsScroll() => find
    .ancestor(
      of: find.byType(RangeCalendar, skipOffstage: false).first,
      matching: find.byType(Scrollable),
    )
    .first;

List<String> _cutRows(WidgetTester tester) => [
  for (final rows in tester.renderObjectList<RenderWholeRows>(
    find.byType(WholeRows),
  ))
    if (rows.attached && rows.geometry != null && rows.cutRow != null)
      'row ${rows.cutRow} cut by the edge at ${rows.coveredEdge}',
];

void main() {
  setUpAll(loadBrandFonts);

  group('R11-T-1: a check-in in the last bookable month opens the hotel '
      'dates sheet on a row boundary, at rest at once', () {
    final phones = [
      _phone(402, 874, 3, TargetPlatform.iOS),
      _phone(411, 914, 2.625, TargetPlatform.android),
      _phone(360, 800, 2.625, TargetPlatform.android),
      _phone(360, 800, 3, TargetPlatform.iOS),
    ];
    for (final device in phones) {
      final scales = [1.0, 1.3, 1.5, 1.75, 2.0, if (device.ios) 3.12];
      for (final scale in scales) {
        testWidgets('${device.name} at ${_pct(scale)}', (tester) async {
          for (final reduced in const [false, true]) {
            for (final checkIn in [
              DateTime(2028, 6, 1),
              DateTime(2028, 6, 10),
            ]) {
              final when = '${_motion(reduced)}, check-in $checkIn';
              final search =
                  HotelSearchController(
                    repository: FakeHotelsRepository(),
                    clock: _now,
                  )..chooseRange(
                    checkIn: checkIn,
                    checkOut: checkIn.add(const Duration(days: 2)),
                  );
              applyDevice(
                tester,
                device,
                Reader(textScale: scale, reduceMotion: reduced),
              );
              tester.view.physicalSize = device.physical;
              await tester.pumpWidget(
                themed(
                  device,
                  Builder(
                    builder: (context) => Center(
                      child: TextButton(
                        onPressed: () => showStayDatesPicker(
                          context,
                          search,
                          checkOut: false,
                        ),
                        child: const Text('Open'),
                      ),
                    ),
                  ),
                ),
              );
              await tester.tap(find.text('Open'));
              // The scroll offset frame by frame from the first frame the
              // months are laid out.
              final trace = <double>[];
              for (var frame = 0; frame < 60; frame++) {
                await tester.pump(const Duration(milliseconds: 16));
                if (_monthsScroll().evaluate().isEmpty) continue;
                trace.add(
                  tester
                      .state<ScrollableState>(_monthsScroll())
                      .position
                      .pixels,
                );
              }
              await tester.pumpAndSettle();
              final position = tester
                  .state<ScrollableState>(_monthsScroll())
                  .position;
              final rest = position.pixels;
              expect(trace, isNotEmpty, reason: when);
              // At rest within the first frames: no spring back from past
              // the end of the scroll (denied on the R10 build).
              final late = [
                for (final pixels in trace.skip(4))
                  if ((pixels - rest).abs() > .01) pixels,
              ];
              expect(late, isEmpty, reason: '$when, at rest at $rest');
              expect(
                position.pixels,
                lessThanOrEqualTo(position.maxScrollExtent + .01),
                reason: when,
              );
              // On a row boundary: no row is cut and left out.
              expect(_cutRows(tester), isEmpty, reason: when);
              // The check-in shows, above Done.
              expect(
                find
                    .bySemanticsLabel(
                      RegExp('^${RegExp.escape(spokenDay(checkIn))}'),
                    )
                    .hitTestable(),
                findsOneWidget,
                reason: when,
              );
              expect(tester.takeException(), isNull, reason: when);
              await tester.pumpWidget(const SizedBox.shrink());
              await tester.pumpAndSettle();
              search.dispose();
            }
          }
        });
      }
    }
  });
  group('R11-M-1: at large text on narrower iPhones the hotel dates sheet '
      'opens on the check-in\'s month, whose headings wrap', () {
    final phones = [
      _phone(375, 667, 2, TargetPlatform.iOS),
      _phone(390, 844, 3, TargetPlatform.iOS),
      _phone(402, 874, 3, TargetPlatform.iOS),
      _phone(360, 800, 3, TargetPlatform.iOS),
    ];
    for (final device in phones) {
      for (final scale in const [2.0, 3.12]) {
        testWidgets('${device.name} at ${_pct(scale)}', (tester) async {
          for (final reduced in const [false, true]) {
            for (final checkIn in [
              DateTime(2027, 9, 1),
              DateTime(2027, 12, 20),
              DateTime(2028, 2, 1),
              DateTime(2028, 4, 15),
              DateTime(2028, 5, 28),
            ]) {
              final when = '${_motion(reduced)}, check-in $checkIn';
              final search =
                  HotelSearchController(
                    repository: FakeHotelsRepository(),
                    clock: _now,
                  )..chooseRange(
                    checkIn: checkIn,
                    checkOut: checkIn.add(const Duration(days: 2)),
                  );
              applyDevice(
                tester,
                device,
                Reader(textScale: scale, reduceMotion: reduced),
              );
              tester.view.physicalSize = device.physical;
              await tester.pumpWidget(
                themed(
                  device,
                  Builder(
                    builder: (context) => Center(
                      child: TextButton(
                        onPressed: () => showStayDatesPicker(
                          context,
                          search,
                          checkOut: false,
                        ),
                        child: const Text('Open'),
                      ),
                    ),
                  ),
                ),
              );
              await tester.tap(find.text('Open'));
              await tester.pumpAndSettle();
              // The check-in shows, above Done (denied on the R10 build from
              // February 2028 on the 375 pt and 390 pt iPhones at AX5).
              expect(
                find
                    .bySemanticsLabel(
                      RegExp('^${RegExp.escape(spokenDay(checkIn))}'),
                    )
                    .hitTestable(),
                findsOneWidget,
                reason: when,
              );
              expect(_cutRows(tester), isEmpty, reason: when);
              expect(tester.takeException(), isNull, reason: when);
              await tester.pumpWidget(const SizedBox.shrink());
              await tester.pumpAndSettle();
              search.dispose();
            }
          }
        });
      }
    }
  });
}
