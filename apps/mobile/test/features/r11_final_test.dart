// Round R11, final fixer: the independent review's confirmed findings on
// the picker sheets (PM decision 135 (1) and (2)), on the golden devices'
// screens (iPhone 17 Pro 402 x 874 pt with its 62 / 34 pt insets, the
// Android phones 411 x 914 dp with 36 / 24 dp and 360 x 800 dp) with Geist
// loaded, each screen on both platforms, animations on and off.
//
// * R11-REV-1, 135 (1): on the hotel dates sheet, scrolled to the end of
//   the months, a day tap that shortens the pinned footer (the summary and
//   "Done · N nights", 100% to 140%) or takes the summary that ends the
//   scroll away (from 150%, a check-in with no check-out yet) pulled the
//   scroll's end up: the offset was clamped and the day just tapped moved
//   down 26 to 92 pt. The flight sheet runs the same sequence as a guard.
// * R11-REV-2, 135 (1): on the car dates and times sheet, scrolled to the
//   end, a day tap that clears a rule notice over Done moved the scroll and
//   the day by the notice's height (53 to 230 pt).
//   The fix: the scroll keeps the room the months lose at their end while
//   it is at its end ([SheetScrollBody]'s end slack, which also carries the
//   summary that ends the scroll from 150%), and gives it back as the reader
//   scrolls up, so the slack never comes back.
// * R11-REV-4, 135 (2), with a rule notice over Done: every rail and the
//   whole counter-hours sentence still fit above Done on a 360 dp phone at
//   200% and AX5, on the 411 dp phone at AX5 and on the 402 pt iPhone at
//   200% (a guard: these pass on the merge build too). The 402 pt iPhone at
//   AX5 with a rule is left out: there the sentence (300 pt, 304 pt one-way)
//   is 1.8 to 5.8 pt taller than the room above a whole rule and Done, and
//   making room would cut the rule, which PM decision 124 (3) shows whole.
//   It waits for a PM ruling.
// * R11-REV-6: the car summary line's widest trailing ("582 days") is at
//   least as wide as every rental a draft can reach.
//
// On the R11 merge build (mobile 6f829e1f10cfdb80) the REV-1 hotel cases
// from 100% to 150% (and on the 402 pt and 411 dp screens at AX5) and the
// REV-2 cases from 150% (and on the 411 dp screens at 100%) fail; the
// flight cases are guards and pass there. The REV-6 width test passes there
// and fails on the mutants that shorten the widest trailing (30 and 99
// days).
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/clock.dart' show addDays;
import 'package:djl_travel/core/travel_format.dart' show spokenDay;
import 'package:djl_travel/features/cars/domain/rental_counters.dart'
    show counterTimeSlots;
import 'package:djl_travel/features/cars/domain/rental_rules.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_labels.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import 'cars/car_catalog.dart';

/// A device's screen and insets, drawn on [platform].
class _Device {
  const _Device(this.name, this.size, this.top, this.bottom, this.platform);

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;

  bool get ios => platform == TargetPlatform.iOS;

  /// The same screen on the other platform.
  _Device get other => _Device(
    name,
    size,
    top,
    bottom,
    ios ? TargetPlatform.android : TargetPlatform.iOS,
  );

  String get label => '$name (${ios ? 'iOS' : 'Android'})';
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
const _android360 = _Device(
  'Android 360 dp',
  Size(360, 800),
  24,
  24,
  TargetPlatform.android,
);

/// Each golden screen on both platforms.
final _screens = [
  for (final device in const [_iPhone, _android, _android360]) ...[
    device,
    device.other,
  ],
];

/// iOS AX5 as the device reports it.
const _ax5 = 3.12;

/// The sizes each screen runs at: 130% and 140% are where the hotel footer
/// shortened most; AX5 runs on the iOS screens.
List<double> _scales(_Device device) => [
  1.0,
  1.3,
  1.4,
  1.5,
  1.75,
  2.0,
  if (device.ios) _ax5,
];

String _pct(double scale) => '${(scale * 100).round()}%';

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

/// Pumps a page with one button that opens [open] (a sheet) on [device]
/// at [scale], with animations on or off, and opens it.
Future<void> _open(
  WidgetTester tester,
  _Device device,
  double scale,
  void Function(BuildContext context) open, {
  required bool reduced,
}) async {
  _view(tester, device, scale);
  await tester.pumpWidget(
    MaterialApp(
      theme: travelAppTheme(platform: device.platform),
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
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

/// The dates sheets' scroll: the one holding the months.
Finder _monthsScroll() => find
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

/// The rule notices over Done.
Finder _notices() => find.byType(InlineNotice);

double _footerTop(WidgetTester tester) =>
    tester.getRect(find.byKey(sheetFooterKey)).top;

/// Scrolls the months to their end, taps [day] there and checks that the
/// tap moves neither the scroll nor the day. Where the day sits under the
/// pinned or floating header at the very end (a short room at 100%, the
/// tall fields at AX5), it is scrolled down into the room until it shows.
Future<void> _tapAtTheEnd(
  WidgetTester tester,
  ScrollPosition position,
  DateTime day, {
  double epsilon = .5,
}) async {
  position.jumpTo(position.maxScrollExtent);
  await tester.pumpAndSettle();
  final target = _day(day);
  expect(target, findsWidgets, reason: '$day');
  for (final alignment in const [.5, .75, 1.0]) {
    if (target.hitTestable().evaluate().isNotEmpty) break;
    await Scrollable.ensureVisible(
      tester.element(target.first),
      alignment: alignment,
    );
    await tester.pumpAndSettle();
  }
  expect(target.hitTestable(), findsWidgets, reason: '$day near the end');
  final pixels = position.pixels;
  final before = tester.getRect(target.first);
  await tester.tap(target.hitTestable().first);
  await tester.pumpAndSettle();
  final after = tester.getRect(target.first);
  expect(
    position.pixels,
    moreOrLessEquals(pixels, epsilon: .01),
    reason: 'the scroll, tap on $day',
  );
  expect(
    after.top,
    moreOrLessEquals(before.top, epsilon: epsilon),
    reason: 'the day tapped, $day',
  );
  expect(
    after.left,
    moreOrLessEquals(before.left, epsilon: epsilon),
    reason: 'the day tapped, $day',
  );
}

/// The tests' clock for the hotel and flight sheets.
DateTime _now() => DateTime(2026, 12, 10, 9);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('R11-REV-1, 135 (1): a day tap at the end of the months keeps the '
      'day', () {
    for (final device in _screens) {
      for (final scale in _scales(device)) {
        for (final reduced in const [false, true]) {
          final motion = reduced ? 'animations off' : 'animations on';
          testWidgets('hotel: ${device.label} at ${_pct(scale)}, $motion', (
            tester,
          ) async {
            final search =
                HotelSearchController(
                  repository: FakeHotelsRepository(),
                  clock: _now,
                )..chooseRange(
                  checkIn: DateTime(2027, 1, 10),
                  checkOut: DateTime(2027, 1, 12),
                );
            addTearDown(search.dispose);
            await _open(
              tester,
              device,
              scale,
              (context) =>
                  showStayDatesPicker(context, search, checkOut: false),
              reduced: reduced,
            );
            final position = tester
                .state<ScrollableState>(_monthsScroll())
                .position;
            // A check-in clears the check-out (the footer shortens), a
            // check-out sets it, a day before the check-in starts again.
            for (final day in [
              DateTime(2028, 6, 1),
              DateTime(2028, 6, 9),
              DateTime(2028, 5, 31),
              DateTime(2028, 6, 11),
              DateTime(2028, 6, 2),
            ]) {
              await _tapAtTheEnd(tester, position, day);
            }
          });

          testWidgets('flight: ${device.label} at ${_pct(scale)}, $motion', (
            tester,
          ) async {
            final search =
                FlightSearchController(
                  repository: FakeFlightsRepository(),
                  clock: _now,
                )..chooseDates(
                  depart: DateTime(2027, 1, 10),
                  returnDate: DateTime(2027, 1, 12),
                );
            addTearDown(search.dispose);
            await _open(
              tester,
              device,
              scale,
              (context) => showFlightDatesSheet(context, search),
              reduced: reduced,
            );
            final position = tester
                .state<ScrollableState>(_monthsScroll())
                .position;
            final last = search.lastDepartDay;
            final end = DateTime(last.year, last.month, last.day);
            // The flight sheet's 1 dp of layout rounding on a 360 dp phone
            // at 150% is accepted and recorded (PM decision 135 (3)).
            final rounding = device.size.width == 360 && scale == 1.5;
            for (final back in const [8, 2, 9, 1, 3]) {
              await _tapAtTheEnd(
                tester,
                position,
                addDays(end, -back),
                epsilon: rounding ? 1.01 : .5,
              );
            }
          });
        }
      }
    }
  });

  group('R11-REV-2, 135 (1): a day tap that clears a rule at the end of the '
      'months keeps the day, and the room it keeps goes as the reader '
      'scrolls up', () {
    for (final device in _screens) {
      for (final scale in [1.0, 1.5, 1.75, 2.0, if (device.ios) _ax5]) {
        for (final reduced in const [false, true]) {
          final motion = reduced ? 'animations off' : 'animations on';
          testWidgets('car: ${device.label} at ${_pct(scale)}, $motion', (
            tester,
          ) async {
            final search = CarSearchController(
              repository: FakeCarsRepository(),
              clock: () => carsNow,
            );
            addTearDown(search.dispose);
            await _open(
              tester,
              device,
              scale,
              (context) => showRentalDatesSheet(context, search, pickup: true),
              reduced: reduced,
            );
            final position = tester
                .state<ScrollableState>(_monthsScroll())
                .position;
            expect(_notices(), findsNothing, reason: 'no rule at open');
            // Pick-up, then a drop-off 31 days on: the rental-length rule
            // shows over Done.
            await _tapAtTheEnd(tester, position, DateTime(2028, 7, 10));
            await _tapAtTheEnd(tester, position, DateTime(2028, 8, 10));
            expect(_notices(), findsOneWidget, reason: 'a 31-day rental');
            final footerWithRule = _footerTop(tester);
            position.jumpTo(position.maxScrollExtent);
            await tester.pumpAndSettle();
            final endWithRule = position.maxScrollExtent;
            // A drop-off 29 days on clears it.
            await _tapAtTheEnd(tester, position, DateTime(2028, 8, 8));
            expect(_notices(), findsNothing, reason: 'a 29-day rental');
            final given = _footerTop(tester) - footerWithRule;
            expect(given, greaterThan(40), reason: 'the rule\'s room');
            // Scrolled back up, the kept room goes and does not come back:
            // the months end at the top of Done again.
            position.jumpTo(0);
            await tester.pumpAndSettle();
            expect(
              position.maxScrollExtent,
              moreOrLessEquals(endWithRule - given, epsilon: .5),
              reason: 'the end of the months once the reader scrolled up',
            );
          });
        }
      }
    }
  });

  group('R11-REV-4, 135 (2): with a rule over Done, every rail and the whole '
      'counter-hours sentence still fit above Done', () {
    // Not the 402 pt iPhone at AX5: see the header (R11-REV-4).
    final configs = <(_Device, double)>[
      (_android, _ax5),
      (_android.other, _ax5),
      (_android360, _ax5),
      (_android360.other, _ax5),
      (_android360, 2.0),
      (_android360.other, 2.0),
      (_iPhone, 2.0),
      (_android, 2.0),
    ];
    for (final (device, scale) in configs) {
      for (final oneWay in const [false, true]) {
        for (final reduced in const [false, true]) {
          final motion = reduced ? 'animations off' : 'animations on';
          final place = oneWay ? 'one-way' : 'one counter';
          testWidgets(
            'car: ${device.label} at ${_pct(scale)}, $place, $motion',
            (tester) async {
              final search = CarSearchController(
                repository: FakeCarsRepository(),
                clock: () => carsNow,
              );
              addTearDown(search.dispose);
              if (oneWay) {
                search
                  ..chooseCounter(pickup: true, code: 'YVR')
                  ..setDifferentDropoff(true)
                  ..chooseCounter(pickup: false, code: 'YYC');
              }
              // A 115-day rental kept with Done (PM decision 132 (11)).
              search.commitWhen((
                pickupDate: search.pickupDate,
                pickupTime: search.pickupTime,
                dropoffDate: DateTime(2027, 6, 1),
                dropoffTime: search.dropoffTime,
              ));
              await _open(
                tester,
                device,
                scale,
                (context) =>
                    showRentalDatesSheet(context, search, pickup: false),
                reduced: reduced,
              );
              expect(_notices(), findsOneWidget, reason: 'the rule shows');
              final scroll = _monthsScroll();
              final place = find.byWidgetPredicate(
                (widget) =>
                    widget is KeptText &&
                    (widget.semanticsLabel?.startsWith('Local time at') ??
                        false),
                skipOffstage: false,
              );
              expect(place, findsOneWidget);
              final rails = find.byType(SlotRail, skipOffstage: false);
              for (final (name, part) in [
                ('pick-up rail', rails.first),
                ('drop-off rail', rails.last),
                ('counter-hours sentence', place),
              ]) {
                for (final alignment in const [0.0, 1.0]) {
                  await Scrollable.ensureVisible(
                    tester.element(part),
                    alignment: alignment,
                  );
                  await tester.pumpAndSettle();
                  final view = tester.getRect(scroll);
                  final rect = tester.getRect(part);
                  expect(
                    rect.top,
                    greaterThanOrEqualTo(view.top - .5),
                    reason: '$name, alignment $alignment: its top',
                  );
                  expect(
                    rect.bottom,
                    lessThanOrEqualTo(_footerTop(tester) + .5),
                    reason: '$name, alignment $alignment: above Done',
                  );
                }
              }
              // The rule still shows over Done: on a phone as wide as the
              // golden devices nearly all of its sentence (PM decision 124);
              // what the room above Done needs scrolls in place.
              final notice = tester.getRect(_notices());
              final shown = notice.intersect(
                tester.getRect(
                  find
                      .ancestor(
                        of: _notices(),
                        matching: find.byType(Scrollable),
                      )
                      .first,
                ),
              );
              expect(
                shown.height,
                device.size.width >= SheetScrollBody.fullRuleWidth
                    ? greaterThanOrEqualTo(notice.height * .9)
                    : greaterThan(40),
                reason: 'the rule over Done',
              );
            },
          );
        }
      }
    }
  });

  group('R11-REV-6: the car summary line keeps the room of the longest '
      'rental a draft can reach', () {
    testWidgets('no reachable rental is wider than its room', (tester) async {
      final search = CarSearchController(
        repository: FakeCarsRepository(),
        clock: () => carsNow,
      );
      addTearDown(search.dispose);
      // The longest draft: pick-up today at the first slot, drop-off on the
      // calendar's last day at the last slot.
      final today = search.today;
      final lastDay = addDays(
        addDays(today, RentalRules.maxAheadDays),
        RentalRules.maxRentalDays + 1,
      );
      search
        ..chooseDate(pickup: true, selection: today)
        ..setTime(pickup: true, value: counterTimeSlots.first)
        ..chooseDate(pickup: false, selection: lastDay)
        ..setTime(pickup: false, value: counterTimeSlots.last);
      final reach = search.request.rentalDays!;
      expect(reach, lessThanOrEqualTo(longestDraftRentalDays));
      late TextStyle style;
      await tester.pumpWidget(
        MaterialApp(
          theme: travelAppTheme(platform: TargetPlatform.iOS),
          home: Builder(
            builder: (context) {
              style = DjlType.of(context).geist(18, 700, height: 1.25);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      double width(String text) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      }

      final room = width(CarLabels.days(longestDraftRentalDays));
      for (var days = 1; days <= reach; days++) {
        expect(
          width(CarLabels.days(days)),
          lessThanOrEqualTo(room + .01),
          reason: CarLabels.days(days),
        );
      }
    });
  });
}
