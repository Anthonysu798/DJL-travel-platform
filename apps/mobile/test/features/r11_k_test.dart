// Round R11, lane K: the picker sheets (PM decision 135 (1) to (3)), on the
// golden devices' screens (iPhone 17 Pro 402 x 874 pt with its 62 / 34 pt
// insets, the Android phones 411 x 914 dp with 36 / 24 dp and 360 x 800 dp)
// with Geist loaded, each screen on both platforms.
//
// * 135 (1), B-2: the car dates and times sheet's summary line keeps the
//   room of its widest value from 175%, as the hotel line does, so no day
//   tap moves the day just tapped or the sheet's scroll, opened from the
//   pick-up, the drop-off or a time, from 100% to AX5 (312%).
// * 135 (2), B-3: on every picker sheet with a pinned Done (hotel, flight
//   and car dates; guests, passengers and cabin, driver age), on a 360 dp
//   phone at 200% and at iOS AX5, the scroll ends at the top of the pinned
//   footer: scrolled to its end the last calendar row (or the last line of
//   the choices) sits fully above Done, and each time rail and the whole
//   counter-hours sentence can be scrolled fully into the room above it.
// * 135 (3): the hotel and flight sheets still keep the day just tapped
//   where it was at every text size, except the recorded 1 dp rounding on
//   the flight sheet on a 360 dp phone at 150%.
//
// On the R10 build (lib digest 5eccab1a) the car B-2 cases at 200% on the
// 402 pt and 360 dp screens fail (the day tapped moves 45 pt), and so do
// the hotel cases at 175% on the 402 and 411 screens (a stay past the
// 30-night rule, "98 nights", outgrew the room of "30 nights"). The B-3
// cases and the opening cases pass there too: they pin the rules, and
// mutants that run the scroll under the footer fail them.
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/travel_format.dart' show spokenDay;
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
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
  bool reduced = false,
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

/// The car sheet's counter-hours sentence for [search]'s pick-up counter.
Finder _counterHours(CarSearchController search) => find.byWidgetPredicate(
  (widget) =>
      widget is KeptText &&
      widget.semanticsLabel == counterHoursSentence(search.pickup),
);

/// The tests' clock for the hotel and flight sheets.
DateTime _now() => DateTime(2026, 12, 10, 9);

/// Taps [days] in turn in the dates sheet open on screen, each scrolled to
/// the middle of the sheet first, and checks that no tap moves the sheet's
/// scroll or the day just tapped (or its row's neighbours).
Future<void> _tapsKeepTheDay(
  WidgetTester tester,
  List<DateTime> days, {
  double epsilon = .5,
}) async {
  final position = tester.state<ScrollableState>(_monthsScroll()).position;
  for (final day in days) {
    final target = _day(day);
    // A month the lazy list has not built yet: dragged into the build.
    if (target.evaluate().isEmpty) {
      await tester.dragUntilVisible(
        target,
        _monthsScroll(),
        const Offset(0, -120),
      );
      await tester.pumpAndSettle();
    }
    expect(target, findsWidgets, reason: '$day');
    await Scrollable.ensureVisible(tester.element(target.first), alignment: .5);
    await tester.pumpAndSettle();
    final pixels = position.pixels;
    final before = tester.getRect(target.first);
    await tester.tap(target.hitTestable().first);
    await tester.pumpAndSettle();
    expect(position.pixels, pixels, reason: 'the scroll, tap on $day');
    final after = tester.getRect(target.first);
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
}

/// How the car sheet is opened: from the pick-up, the drop-off or a time.
enum _CarOpening { pickup, dropoff, time }

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  // -------------------------------------------------------------------------
  // 135 (1), B-2: the car summary line keeps its widest room.
  // -------------------------------------------------------------------------
  group('135 (1) B-2: no day tap moves the day just tapped on the car dates '
      'and times sheet', () {
    // Taps that lengthen the header: a wider date at either end, a
    // drop-off weeks and then months on (a one-, two- and three-figure
    // rental, the longer ones breaking the 30-day rule), and back.
    final taps = {
      _CarOpening.pickup: [
        DateTime(2027, 2, 1),
        DateTime(2027, 2, 1),
        DateTime(2027, 2, 24),
        DateTime(2027, 3, 27),
        DateTime(2027, 2, 3),
        DateTime(2027, 2, 13),
        DateTime(2027, 5, 10),
        DateTime(2027, 11, 24),
        DateTime(2027, 2, 2),
      ],
      _CarOpening.dropoff: [
        DateTime(2027, 2, 24),
        DateTime(2027, 3, 1),
        DateTime(2027, 5, 10),
        DateTime(2027, 11, 24),
        DateTime(2027, 2, 7),
      ],
      _CarOpening.time: [
        DateTime(2027, 2, 1),
        DateTime(2027, 3, 27),
        DateTime(2027, 2, 9),
      ],
    };
    for (final device in _screens) {
      for (final scale in [1.0, 1.5, 1.75, 2.0, _ax5]) {
        for (final opening in _CarOpening.values) {
          testWidgets('${device.label} at ${_pct(scale)}, opened from the '
              '${opening.name}', (tester) async {
            final search = CarSearchController(
              repository: FakeCarsRepository(),
              clock: () => carsNow,
            );
            addTearDown(search.dispose);
            await _open(
              tester,
              device,
              scale,
              (context) => showRentalDatesSheet(
                context,
                search,
                pickup: opening != _CarOpening.dropoff,
                times: opening == _CarOpening.time,
              ),
            );
            await _tapsKeepTheDay(tester, taps[opening]!);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });

  group('135 (1): from 150% the car sheet opens at its top with the summary '
      'and the pick-up rail in view', () {
    for (final device in _screens) {
      for (final scale in [1.5, 1.75, 2.0, _ax5]) {
        for (final reduced in const [false, true]) {
          testWidgets('${device.label} at ${_pct(scale)}, animations '
              '${reduced ? 'off' : 'on'}', (tester) async {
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
            final scroll = _monthsScroll();
            final position = tester.state<ScrollableState>(scroll).position;
            expect(position.pixels, 0, reason: 'opens at its top');
            final view = tester.getRect(scroll);
            final footer = tester.getRect(find.byKey(sheetFooterKey));
            bool shows(Finder finder) {
              final rect = tester.getRect(finder);
              return rect.top >= view.top - .5 &&
                  rect.bottom <= footer.top + .5;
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
            // The pick-up rail's slots: in view, whole, at open (on the
            // 360 dp phone at AX5 the rail's label and the first line of
            // its slots).
            final rail = find.byType(SlotRail).first;
            final railRect = tester.getRect(rail);
            expect(railRect.top, greaterThanOrEqualTo(view.top - .5));
            expect(
              railRect.top,
              lessThan(footer.top),
              reason: 'the pick-up rail starts in view',
            );
            if (scale < 1.75) {
              // Below 175% the drop-off rail and the counter hours still
              // show at open.
              expect(shows(find.byType(SlotRail).last), isTrue);
              expect(shows(_counterHours(search)), isTrue);
            }
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });

  // -------------------------------------------------------------------------
  // 135 (2), B-3: scrolled to the end, everything sits above Done.
  // -------------------------------------------------------------------------
  group('135 (2) B-3: every picker sheet\'s scroll ends above its pinned '
      'Done', () {
    // A 360 dp phone at 200% (both platforms), and AX5 on the iPhone and
    // on the 360 dp screen drawn as iOS.
    final configs = <(_Device, double)>[
      (_android360, 2.0),
      (_android360.other, 2.0),
      (_iPhone, _ax5),
      (_android360.other, _ax5),
    ];

    /// Scrolls [scroll] to its end and checks that the last line it holds
    /// ends at or above the top of the pinned footer, and that the scroll's
    /// own viewport ends there too.
    Future<void> endsAboveDone(WidgetTester tester, Finder scroll) async {
      final position = tester.state<ScrollableState>(scroll).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      final footer = tester.getRect(find.byKey(sheetFooterKey));
      final view = tester.getRect(scroll);
      expect(
        view.bottom,
        lessThanOrEqualTo(footer.top + .5),
        reason: 'the scroll ends at the footer',
      );
      var last = double.negativeInfinity;
      for (final element
          in find
              .descendant(of: scroll, matching: find.byType(RichText))
              .evaluate()) {
        final box = element.renderObject! as RenderBox;
        if (!box.attached || !box.hasSize) continue;
        final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
        if (bottom > last) last = bottom;
      }
      expect(last, isNot(double.negativeInfinity));
      expect(
        last,
        lessThanOrEqualTo(footer.top + .5),
        reason: 'the last line, scrolled to the end',
      );
      expect(last, lessThanOrEqualTo(view.bottom + .5));
    }

    for (final (device, scale) in configs) {
      final at = '${device.label} at ${_pct(scale)}';
      for (final opening in _CarOpening.values) {
        testWidgets('$at: car dates and times, opened from the '
            '${opening.name}: both rails, the counter hours and the last '
            'calendar row', (tester) async {
          final search = CarSearchController(
            repository: FakeCarsRepository(),
            clock: () => carsNow,
          );
          addTearDown(search.dispose);
          await _open(
            tester,
            device,
            scale,
            (context) => showRentalDatesSheet(
              context,
              search,
              pickup: opening != _CarOpening.dropoff,
              times: opening == _CarOpening.time,
            ),
          );
          final scroll = _monthsScroll();
          final position = tester.state<ScrollableState>(scroll).position;
          for (final (name, part) in [
            ('the pick-up rail', find.byType(SlotRail).first),
            ('the drop-off rail', find.byType(SlotRail).last),
            ('the counter hours', _counterHours(search)),
          ]) {
            for (final alignment in const [0.0, 1.0]) {
              await Scrollable.ensureVisible(
                tester.element(part),
                alignment: alignment,
              );
              await tester.pumpAndSettle();
              final view = tester.getRect(scroll);
              final footer = tester.getRect(find.byKey(sheetFooterKey));
              final rect = tester.getRect(part);
              expect(
                rect.top,
                greaterThanOrEqualTo(view.top - .5),
                reason: '$name at ${position.pixels}',
              );
              expect(
                rect.bottom,
                lessThanOrEqualTo(footer.top + .5),
                reason: '$name above Done at ${position.pixels}',
              );
            }
          }
          await endsAboveDone(tester, scroll);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('$at: hotel dates: the last calendar row', (tester) async {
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
          (context) => showStayDatesPicker(context, search, checkOut: false),
        );
        await endsAboveDone(tester, _monthsScroll());
        expect(tester.takeException(), isNull);
      });

      testWidgets('$at: flight dates: the last calendar row', (tester) async {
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
        );
        await endsAboveDone(tester, _monthsScroll());
        expect(tester.takeException(), isNull);
      });

      for (final picker in const ['guests', 'passengers', 'driver age']) {
        testWidgets('$at: $picker: the last line of the choices', (
          tester,
        ) async {
          final own = <ChangeNotifier>[];
          addTearDown(() {
            for (final notifier in own) {
              notifier.dispose();
            }
          });
          late final void Function(BuildContext) open;
          late final Finder content;
          switch (picker) {
            case 'guests':
              final search = HotelSearchController(
                repository: FakeHotelsRepository(),
                clock: _now,
              );
              own.add(search);
              open = (context) => showGuestsPicker(context, search);
              content = find.byType(DjlStepper);
            case 'passengers':
              final search = FlightSearchController(
                repository: FakeFlightsRepository(),
                clock: _now,
              );
              own.add(search);
              open = (context) => showFlightPartySheet(context, search);
              content = find.byType(DjlStepper);
            default:
              final search = CarSearchController(
                repository: FakeCarsRepository(),
                clock: () => carsNow,
              );
              own.add(search);
              open = (context) => showDriverAgeSheet(context, search);
              content = find.byType(DriverAgeChoices);
          }
          await _open(tester, device, scale, open);
          final scroll = find
              .ancestor(of: content.first, matching: find.byType(Scrollable))
              .first;
          await endsAboveDone(tester, scroll);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  // -------------------------------------------------------------------------
  // 135 (3): the hotel and flight sheets keep the day just tapped.
  // -------------------------------------------------------------------------
  group('135 (3): the hotel and flight dates sheets still keep the day just '
      'tapped where it was', () {
    final taps = {
      'hotel': [
        DateTime(2027, 1, 24),
        DateTime(2027, 1, 28),
        DateTime(2027, 1, 3),
        DateTime(2027, 1, 13),
        DateTime(2027, 2, 24),
        DateTime(2027, 2, 1),
        DateTime(2027, 5, 10),
        DateTime(2027, 6, 7),
      ],
      'flight': [
        DateTime(2027, 1, 31),
        DateTime(2027, 1, 1),
        DateTime(2027, 1, 22),
        DateTime(2027, 1, 7),
        DateTime(2027, 5, 10),
      ],
    };
    for (final kind in const ['hotel', 'flight']) {
      for (final device in _screens) {
        for (final scale in [1.0, 1.5, 1.75, 2.0, _ax5]) {
          // The flight sheet's one rounding dp on a 360 dp phone at 150%,
          // which the earlier build shares (PM decision 135 (3)).
          final rounding =
              kind == 'flight' && device.size.width == 360 && scale == 1.5;
          testWidgets('${device.label} $kind sheet at ${_pct(scale)}'
              '${rounding ? ' (within the recorded 1 dp)' : ''}', (
            tester,
          ) async {
            final own = <ChangeNotifier>[];
            addTearDown(() {
              for (final notifier in own) {
                notifier.dispose();
              }
            });
            late final void Function(BuildContext) open;
            if (kind == 'hotel') {
              final search =
                  HotelSearchController(
                    repository: FakeHotelsRepository(),
                    clock: _now,
                  )..chooseRange(
                    checkIn: DateTime(2027, 1, 10),
                    checkOut: DateTime(2027, 1, 12),
                  );
              own.add(search);
              open = (context) =>
                  showStayDatesPicker(context, search, checkOut: false);
            } else {
              final search =
                  FlightSearchController(
                    repository: FakeFlightsRepository(),
                    clock: _now,
                  )..chooseDates(
                    depart: DateTime(2027, 1, 10),
                    returnDate: DateTime(2027, 1, 12),
                  );
              own.add(search);
              open = (context) => showFlightDatesSheet(context, search);
            }
            await _open(tester, device, scale, open);
            await _tapsKeepTheDay(
              tester,
              taps[kind]!,
              epsilon: rounding ? 1.01 : .5,
            );
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}
