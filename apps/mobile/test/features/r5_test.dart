// R5 (PM decisions 113, 114 and 116), on iOS and Android at 100%, 150%,
// 175% and 200% text, on the golden devices' screens and safe areas.
//
// * Decision 113: the picker sheets (hotel dates and guests, flight dates
//   and passengers, car dates and times) keep Done pinned at every text
//   size, on screen and hittable when the sheet opens, and tapping it
//   applies the choice. From 150% the header and the summary scroll with
//   the calendar (decision 109 still holds) and only the footer stays; the
//   months keep at least 45% of the sheet. Done's spoken label carries the
//   selection and follows it. Denied: the sheets with money actions (price
//   details, the cancellation quote) still unpin from 150% (decision 100),
//   and a sheet body that does not ask for the pinned footer never gets it.
//   Decision 118 (r5b_test.dart) shows the car sheet's rules one at a time
//   from 150%; the rule sentence tests here follow it, and the notices'
//   scroll edge is tested where one rule still overflows (320 pt phones).
// * Decision 114: the car dates and times sheet reads header, pick-up and
//   return time rails, the counter-hours sentence, then the calendar.
// * Decision 116: the Android manifest opts in to predictive Back next to
//   the backup attributes; the framework claims Back only where the app
//   handles it, so Back from a root tab still leaves the app and a sheet
//   that holds Back keeps it.
import 'dart:io';

import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/retry_gate.dart';
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/cars/domain/rental_rules.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_labels.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/features/trips/presentation/widgets/cancellation_sheet.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/drivers/hotel_search_driver.dart';
import '../support/drivers/section_results.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/icons.dart';
import '../support/text_scan.dart';
import 'trips/trip_fixtures.dart';

DateTime _now() => DateTime(2027, 1, 7, 9);

const _scales = [1.0, 1.5, 1.75, 2.0];

String _pct(double scale) => '${(scale * 100).round()}%';

/// A golden device's screen: logical size, safe areas and platform.
class _Device {
  const _Device(this.name, this.size, this.top, this.bottom, this.platform);

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;
}

/// The iPhone 17 Pro and the Android phone the goldens render on.
const _devices = [
  _Device('iOS', Size(402, 874), 62, 34, TargetPlatform.iOS),
  _Device('Android', Size(411, 914), 36, 24, TargetPlatform.android),
];

void _view(WidgetTester tester, _Device device) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = device.size;
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
}

/// The app's theme for [platform] at [scale] text, with [home] on a page.
Widget _app(
  Widget home, {
  required double scale,
  required TargetPlatform platform,
}) => MaterialApp(
  theme: travelAppTheme(platform: platform),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: page!,
  ),
  home: home,
);

/// A page with one button that opens [open] (a sheet).
Widget _opener(void Function(BuildContext context) open) => Scaffold(
  body: Center(
    child: Builder(
      builder: (context) =>
          TextButton(onPressed: () => open(context), child: const Text('Open')),
    ),
  ),
);

/// The open sheet's footer.
Finder _footer() => find.byKey(sheetFooterKey);

/// The open sheet's Done.
Finder _done() =>
    find.descendant(of: _footer(), matching: find.byType(FilledButton));

/// The open sheet.
Finder _sheet() => find.byType(BottomSheet);

/// Whether [finder]'s widget scrolls (sits inside a scroll view).
bool _scrolls(Finder finder) => find
    .ancestor(of: finder, matching: find.byType(Scrollable))
    .evaluate()
    .isNotEmpty;

/// The hairline drawn at the bottom edge of a footer's notices while they
/// scroll in place ([inPlace] is their scroll).
Finder _noticeEdge(Finder inPlace) => find.ancestor(
  of: inPlace,
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is DecoratedBox &&
        widget.decoration is BoxDecoration &&
        ((widget.decoration as BoxDecoration).border?.bottom.width ?? 0) > 0 &&
        (widget.decoration as BoxDecoration).border?.top == BorderSide.none,
  ),
);

/// The calendar's scroll in an open dates sheet.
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
      (widget.properties.label?.startsWith(spokenDay(day)) ?? false),
);

/// Brings [target] to the middle of its scroll, then taps it.
Future<void> _tapInScroll(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The stepper's plus in the open sheet.
Finder _plus() => find.descendant(
  of: find.byType(DjlStepper),
  matching: findTravelIcon(TravelIcons.plus),
);

/// One picker sheet decision 113 names, opened over a page.
class _Picker {
  const _Picker({required this.name, required this.open, this.dates = false});

  final String name;

  /// Whether it is a dates sheet ([SheetScrollBody]) rather than a
  /// content-sized one ([ContentSheetBody]).
  final bool dates;

  /// Opens the sheet on [platform] at [scale] and returns what it set up.
  final Future<_Opened> Function(
    WidgetTester tester,
    double scale,
    TargetPlatform platform,
  )
  open;
}

/// An open picker: how to change its selection, whether the change landed
/// on the search, and Done's spoken label before and after it.
class _Opened {
  const _Opened({
    required this.change,
    required this.applied,
    required this.spokenBefore,
    required this.spokenAfter,
  });

  final Future<void> Function(WidgetTester tester) change;
  final bool Function() applied;
  final String spokenBefore;
  final String Function() spokenAfter;
}

Future<void> _pumpOpener(
  WidgetTester tester,
  double scale,
  TargetPlatform platform,
  void Function(BuildContext context) open,
) async {
  await tester.pumpWidget(
    _app(_opener(open), scale: scale, platform: platform),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

final _pickers = <_Picker>[
  _Picker(
    name: 'hotel dates',
    dates: true,
    open: (tester, scale, platform) async {
      final search = HotelSearchController(
        repository: FakeHotelsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      await _pumpOpener(tester, scale, platform, (context) {
        showStayDatesPicker(context, search, checkOut: true);
      });
      return _Opened(
        change: (tester) => _tapInScroll(tester, _day(DateTime(2027, 2, 10))),
        applied: () => search.checkOut == DateTime(2027, 2, 10),
        spokenBefore:
            'Done, Saturday, February 6, 2027 to Monday, February 8, 2027, '
            '2 nights',
        spokenAfter: () =>
            'Done, Saturday, February 6, 2027 to Wednesday, February 10, '
            '2027, 4 nights',
      );
    },
  ),
  _Picker(
    name: 'hotel guests',
    open: (tester, scale, platform) async {
      final search = HotelSearchController(
        repository: FakeHotelsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      await _pumpOpener(tester, scale, platform, (context) {
        showGuestsPicker(context, search);
      });
      final before = search.guests;
      return _Opened(
        change: (tester) => _tapInScroll(tester, _plus()),
        applied: () => search.guests == before + 1,
        spokenBefore: 'Done, ${guestsLabel(before)}',
        spokenAfter: () => 'Done, ${guestsLabel(before + 1)}',
      );
    },
  ),
  _Picker(
    name: 'flight dates',
    dates: true,
    open: (tester, scale, platform) async {
      final search =
          FlightSearchController(
            repository: FakeFlightsRepository(),
            clock: _now,
          )..chooseDates(
            depart: DateTime(2027, 2, 7),
            returnDate: DateTime(2027, 2, 14),
          );
      addTearDown(search.dispose);
      await _pumpOpener(tester, scale, platform, (context) {
        showFlightDatesSheet(context, search, end: FlightDateEnd.ret);
      });
      return _Opened(
        change: (tester) => _tapInScroll(tester, _day(DateTime(2027, 2, 16))),
        applied: () => search.returnDate == DateTime(2027, 2, 16),
        spokenBefore:
            'Done, Sunday, February 7, 2027 to Sunday, February 14, 2027',
        spokenAfter: () =>
            'Done, Sunday, February 7, 2027 to Tuesday, February 16, 2027',
      );
    },
  ),
  _Picker(
    name: 'flight passengers',
    open: (tester, scale, platform) async {
      final search = FlightSearchController(
        repository: FakeFlightsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      await _pumpOpener(tester, scale, platform, (context) {
        showFlightPartySheet(context, search);
      });
      final before = search.passengers;
      return _Opened(
        change: (tester) => _tapInScroll(tester, _plus()),
        applied: () => search.passengers == before + 1,
        spokenBefore:
            'Done, ${FlightSearchController.passengersLabel(before)}, '
            '${search.cabin}',
        spokenAfter: () =>
            'Done, ${FlightSearchController.passengersLabel(before + 1)}, '
            '${search.cabin}',
      );
    },
  ),
  _Picker(
    name: 'car dates and times',
    dates: true,
    open: (tester, scale, platform) async {
      final search = CarSearchController(
        repository: FakeCarsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      await _pumpOpener(tester, scale, platform, (context) {
        showRentalDatesSheet(context, search, pickup: false);
      });
      // The rental the open sheet shows: its own draft, which only Done
      // keeps (PM decision 132 (4)).
      String spoken() {
        final draft = tester
            .widget<RentalDatesSheet>(find.byType(RentalDatesSheet))
            .draft!;
        return 'Done, pick-up ${spokenDay(draft.pickupDate)}, '
            '${draft.pickupTime}, drop-off ${spokenDay(draft.dropoffDate)}, '
            '${draft.dropoffTime}, '
            '${CarLabels.days(draft.request.rentalDays!)}';
      }

      final before = spoken();
      return _Opened(
        change: (tester) => _tapInScroll(tester, _day(DateTime(2027, 2, 11))),
        applied: () => search.dropoffDate == DateTime(2027, 2, 11),
        spokenBefore: before,
        spokenAfter: spoken,
      );
    },
  ),
];

/// The scroll that holds the open sheet's content: the months of a dates
/// sheet, the content of a content-sized one.
Finder _contentScroll(_Picker picker) => picker.dates
    ? _monthsScroll()
    : find.descendant(of: _sheet(), matching: find.byType(Scrollable)).first;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('decision 113: Done stays pinned in every picker sheet', () {
    for (final picker in _pickers) {
      for (final device in _devices) {
        for (final scale in _scales) {
          testWidgets('${device.name} ${picker.name} at ${_pct(scale)}: Done '
              'is on screen and hittable at open, with no scrolling; tapping '
              'it applies the choice', (tester) async {
            _view(tester, device);
            final opened = await picker.open(tester, scale, device.platform);
            expect(tester.takeException(), isNull, reason: 'no overflow');

            // Allowed: pinned outside every scroll, on screen at once.
            expect(_done(), findsOneWidget);
            expect(_scrolls(_done()), isFalse);
            final done = tester.getRect(_done());
            expect(done.top, greaterThanOrEqualTo(0));
            expect(
              done.bottom,
              lessThanOrEqualTo(device.size.height - device.bottom + .5),
            );
            expect(_done().hitTestable(), findsOneWidget);
            expect(linesStartingWithDot(), isEmpty, reason: 'decision 112');
            expect(splitWordsOnScreen(), isEmpty);

            // The content keeps a usable share of the sheet.
            final sheet = tester.getRect(_sheet());
            final scroll = tester.getRect(_contentScroll(picker));
            final position = tester
                .state<ScrollableState>(_contentScroll(picker))
                .position;
            if (picker.dates || position.maxScrollExtent > 0) {
              expect(
                scroll.height / sheet.height,
                greaterThanOrEqualTo(.45),
                reason: 'the scroll keeps at least 45% of the sheet',
              );
            }
            // Done sits under the content, at the foot of the sheet.
            expect(done.top, greaterThanOrEqualTo(scroll.bottom - .5));

            // A choice, then Done, which is still where it was.
            await opened.change(tester);
            expect(_done().hitTestable(), findsOneWidget);
            expect(tester.getRect(_done()), done);
            await tester.tap(_done());
            await tester.pumpAndSettle();
            expect(_sheet(), findsNothing);
            expect(opened.applied(), isTrue);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    for (final picker in _pickers) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('${picker.name} at ${_pct(scale)}: Done\'s spoken label '
            'carries the selection and follows it; the visible label stays', (
          tester,
        ) async {
          final semantics = tester.ensureSemantics();
          _view(tester, _devices.first);
          final opened = await picker.open(tester, scale, TargetPlatform.iOS);
          final visible = find
              .descendant(of: _done(), matching: find.byType(Text))
              .evaluate()
              .map((element) => (element.widget as Text).data)
              .single;
          // The pill still shows what it showed: "Done", or the hotel's
          // "Done · 2 nights".
          expect(visible, matches(RegExp(r'^Done( · \d+ nights?)?$')));
          expect(
            tester.getSemantics(_done()),
            containsSemantics(label: opened.spokenBefore, isButton: true),
          );
          await opened.change(tester);
          final after = opened.spokenAfter();
          expect(after, isNot(opened.spokenBefore));
          expect(
            tester.getSemantics(_done()),
            containsSemantics(label: after, isButton: true),
          );
          // Denied: the old selection is no longer spoken.
          expect(find.bySemanticsLabel(opened.spokenBefore), findsNothing);
          semantics.dispose();
        });
      }
    }
  });

  group('decision 113: a rule\'s sentences stay over the pinned Done; from '
      '150% they take at most a quarter of the body', () {
    /// The car sheet with two rule sentences at once: a pick-up in the past
    /// and a drop-off that is not after it.
    Future<void> openRefusedCar(
      WidgetTester tester,
      _Device device,
      double scale,
    ) async {
      _view(tester, device);
      final search = CarSearchController(
        repository: FakeCarsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      search
        ..chooseDate(pickup: true, selection: DateTime(2027, 1, 7))
        ..chooseDate(pickup: false, selection: DateTime(2027, 1, 7))
        ..setTime(pickup: true, value: '07:00')
        ..setTime(pickup: false, value: '07:00');
      await _pumpOpener(tester, scale, device.platform, (context) {
        showRentalDatesSheet(context, search, pickup: true);
      });
    }

    for (final device in _devices) {
      for (final scale in _scales) {
        final caps = scale >= 1.5;
        testWidgets(
          '${device.name} car dates and times at ${_pct(scale)}: '
          '${caps ? 'the first sentence in reading order sits' : 'both sentences sit'} '
          'over Done in the footer'
          '${caps ? ', within a quarter of the body' : ', whole'}',
          (tester) async {
            await openRefusedCar(tester, device, scale);
            expect(tester.takeException(), isNull, reason: 'no overflow');
            final doneRect = tester.getRect(_done());
            // Decision 118: from 150% one rule at a time, pick-up's first.
            if (caps) {
              expect(
                find.text(RentalRules.dropoffOrder, skipOffstage: false),
                findsNothing,
              );
            }
            for (final sentence in [
              RentalRules.futurePickup,
              if (!caps) RentalRules.dropoffOrder,
            ]) {
              final text = find.text(sentence, skipOffstage: false);
              expect(
                find.descendant(of: _footer(), matching: text),
                findsOneWidget,
                reason: sentence,
              );
              // Each reads whole over Done, scrolled into its room if needed;
              // Done never moves.
              await Scrollable.ensureVisible(tester.element(text));
              await tester.pumpAndSettle();
              expect(
                tester.getTopLeft(text).dy,
                greaterThanOrEqualTo(tester.getTopLeft(_footer()).dy),
              );
              expect(
                tester.getBottomLeft(text).dy,
                lessThanOrEqualTo(doneRect.top + .5),
              );
              expect(tester.getRect(_done()), doneRect);
            }
            expect(_done().hitTestable(), findsOneWidget);
            final sheet = tester.getRect(_sheet());
            final months = tester.getRect(_monthsScroll());
            expect(months.height / sheet.height, greaterThanOrEqualTo(.45));
            final inPlace = find.descendant(
              of: _footer(),
              matching: find.byType(Scrollable),
            );
            if (caps) {
              final body = tester.getRect(find.byType(SheetScrollBody));
              expect(inPlace, findsOneWidget);
              expect(
                tester.getRect(inPlace).height,
                lessThanOrEqualTo(
                  body.height * SheetScrollBody.noticeShare + .5,
                ),
              );
            } else {
              // Denied below 150%: the sentences take the room they need.
              expect(inPlace, findsNothing);
            }
          },
        );
      }
    }

    testWidgets('allowed: at 200% the hotel stay rule\'s refusal reads over '
        'Done, whole', (tester) async {
      _view(tester, _devices.first);
      final search =
          HotelSearchController(repository: FakeHotelsRepository(), clock: _now)
            ..chooseRange(
              checkIn: DateTime(2027, 2, 6),
              checkOut: DateTime(2027, 3, 20),
            );
      addTearDown(search.dispose);
      await _pumpOpener(tester, 2, TargetPlatform.iOS, (context) {
        showStayDatesPicker(context, search, checkOut: true);
      });
      final refusal = find.descendant(
        of: _footer(),
        matching: find.byType(FieldMessage),
      );
      expect(refusal, findsOneWidget);
      final inPlace = find.descendant(
        of: _footer(),
        matching: find.byType(Scrollable),
      );
      expect(
        tester.state<ScrollableState>(inPlace).position.maxScrollExtent,
        0,
        reason: 'one sentence fits its room',
      );
      expect(_done().hitTestable(), findsOneWidget);
      expect(
        tester.getRect(_monthsScroll()).height /
            tester.getRect(_sheet()).height,
        greaterThanOrEqualTo(.45),
      );
      // Denied: sentences that fit get no scroll edge.
      expect(_noticeEdge(inPlace), findsNothing);
    });

    // Review fix R5-1, under decision 118: one rule fits its room on the
    // golden devices (r5b_test.dart), so the cap's scroll edge is the
    // fallback for phones too small to fit one rule: 320 pt wide, from
    // 175%, where the pick-up rule takes three lines. The cut sentence must
    // read as more to scroll, not as a box run into Done.
    const tooSmall = [
      _Device('iOS 320x568', Size(320, 568), 20, 0, TargetPlatform.iOS),
      _Device(
        'Android 320x640',
        Size(320, 640),
        24,
        48,
        TargetPlatform.android,
      ),
    ];
    for (final device in tooSmall) {
      for (final scale in const [1.75, 2.0]) {
        testWidgets('${device.name} car dates and times at ${_pct(scale)}: '
            'a rule too long for its room (the fallback) shows a scroll edge '
            'and keeps clear of Done', (tester) async {
          await openRefusedCar(tester, device, scale);
          final inPlace = find.descendant(
            of: _footer(),
            matching: find.byType(Scrollable),
          );
          final position = tester.state<ScrollableState>(inPlace).position;
          expect(position.maxScrollExtent, greaterThan(0));
          // A hairline marks the edge where the sentences scroll.
          expect(_noticeEdge(inPlace), findsOneWidget);
          expect(
            tester.getRect(_done()).top - tester.getRect(inPlace).bottom,
            greaterThanOrEqualTo(DjlSpace.xs - .5),
            reason: 'a gap between the cut sentence and Done',
          );
          // The months' scroll keeps the route's primary controller to
          // itself.
          final primary = PrimaryScrollController.maybeOf(
            tester.element(_footer()),
          );
          expect(
            primary?.positions ?? const <ScrollPosition>[],
            isNot(contains(position)),
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('decision 109 under 113: from 150% the header and the summary scroll '
      'away with the months; only the footer stays', () {
    /// The header's first end field (or, from 175%, its summary line).
    Finder header(String picker, double scale) {
      if (scale >= 1.75) return find.byType(RangeSummaryLine);
      return switch (picker) {
        'hotel dates' => keptText('Check-in'),
        'flight dates' => find.text('Depart'),
        _ => keptText('Pick-up'),
      };
    }

    for (final picker in _pickers.where((picker) => picker.dates)) {
      for (final device in _devices) {
        for (final scale in _scales) {
          final unpins = scale >= 1.5;
          testWidgets(
            '${device.name} ${picker.name} at ${_pct(scale)}: '
            '${unpins ? 'allowed: the header scrolls away, Done stays' : 'denied: the header stays pinned over the months'}',
            (tester) async {
              _view(tester, device);
              await picker.open(tester, scale, device.platform);
              final head = header(picker.name, scale);
              final pinnedHeads = find.byType(
                PinnedHeaderSliver,
                skipOffstage: false,
              );
              // To the top of the scroll, where the header shows either way.
              await tester.drag(_monthsScroll(), const Offset(0, 20000));
              await tester.pumpAndSettle();
              final headBox = tester.renderObject<RenderBox>(head);
              final headTop = headBox.localToGlobal(Offset.zero).dy;
              final doneTop = tester.getTopLeft(_done()).dy;
              await tester.drag(_monthsScroll(), const Offset(0, -240));
              await tester.pumpAndSettle();
              expect(tester.getTopLeft(_done()).dy, doneTop, reason: 'pinned');
              final headNow = headBox.localToGlobal(Offset.zero).dy;
              if (unpins) {
                expect(pinnedHeads, findsNothing);
                expect(
                  headNow,
                  lessThan(headTop - 200),
                  reason: 'the header went up with the months',
                );
              } else {
                expect(
                  find.ancestor(
                    of: head,
                    matching: find.byType(PinnedHeaderSliver),
                  ),
                  findsOneWidget,
                );
                expect(headNow, headTop, reason: 'the header stays');
              }

              // The summary: over Done below 150%, ending the scroll from
              // 150% (the car's sits in its header line from 175%).
              final summary = find.byKey(sheetSummaryKey, skipOffstage: false);
              if (picker.name == 'car dates and times' ||
                  (picker.name == 'hotel dates' && scale >= 1.75)) {
                expect(summary, findsNothing);
              } else if (unpins) {
                expect(summary, findsOneWidget);
                expect(_scrolls(summary), isTrue);
                expect(
                  find.descendant(of: _footer(), matching: summary),
                  findsNothing,
                );
                await tester.drag(_monthsScroll(), const Offset(0, -40000));
                await tester.pumpAndSettle();
                expect(
                  tester.getTopLeft(summary).dy,
                  greaterThan(
                    tester
                        .getBottomLeft(
                          find.byType(RangeCalendar, skipOffstage: false).last,
                        )
                        .dy,
                  ),
                );
                expect(
                  tester.getBottomLeft(summary).dy,
                  lessThanOrEqualTo(tester.getTopLeft(_footer()).dy + .5),
                );
              } else {
                expect(
                  find.descendant(of: _footer(), matching: summary),
                  findsOneWidget,
                );
                expect(_scrolls(summary), isFalse);
              }
              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }
  });

  group('decision 113 denied: sheets with money actions keep decision 100', () {
    Widget priceDetails() => PriceDetailsSheet(
      rows: const [
        LedgerRow('Per night', 'USD 243.00'),
        LedgerRow('Taxes', 'USD 56.00'),
      ],
      total: const LedgerTotal(
        'Stay total',
        'USD 486.00',
        caption: '2 nights · 1 guest',
      ),
      stub: PriceStub(
        lead: 'USD 486.00',
        caption: '2 nights · Feb 6 – 8',
        action: 'Review final quote',
        inFlow: true,
        sheetOpen: true,
        onAction: () {},
        onOpen: () {},
      ),
    );

    Widget cancellation() => Builder(
      builder: (context) => Material(
        child: CancellationSheet(
          flow: CancellationFlow()..quoted(stayQuote()),
          trip: stayTrip(),
          gate: RetryGate(),
          onConfirm: () {},
          onKeep: () {},
          onReview: () {},
        ),
      ),
    );

    for (final device in _devices) {
      for (final scale in _scales) {
        final unpins = scale >= 1.5;
        testWidgets(
          '${device.name} price details at ${_pct(scale)}: the '
          'stub ${unpins ? 'ends the scroll, under the total' : 'stays pinned at the foot'}',
          (tester) async {
            _view(tester, device);
            await tester.pumpWidget(
              _app(
                Scaffold(
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: priceDetails(),
                  ),
                ),
                scale: scale,
                platform: device.platform,
              ),
            );
            await tester.pumpAndSettle();
            final stub = find.byType(PriceStub);
            expect(_scrolls(stub), unpins);
            if (unpins) {
              expect(
                tester.getTopLeft(stub).dy,
                greaterThan(tester.getBottomLeft(keptText('Stay total')).dy),
              );
            }
            expect(tester.takeException(), isNull);
          },
        );

        testWidgets(
          '${device.name} cancellation quote at ${_pct(scale)}: '
          'Confirm cancellation ${unpins ? 'follows the refund in the scroll' : 'stays pinned under the quote'}',
          (tester) async {
            _view(tester, device);
            await tester.pumpWidget(
              _app(
                Scaffold(
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: cancellation(),
                  ),
                ),
                scale: scale,
                platform: device.platform,
              ),
            );
            await tester.pumpAndSettle();
            final confirm = find.text('Confirm cancellation');
            expect(_scrolls(confirm), unpins);
            if (unpins) {
              await tester.scrollUntilVisible(
                find.text('Keep booking'),
                200,
                scrollable: find.byType(Scrollable).last,
              );
              await tester.pumpAndSettle();
              expect(
                tester.getTopLeft(confirm).dy,
                greaterThan(
                  tester
                      .getBottomLeft(find.text('Refund to original payment'))
                      .dy,
                ),
              );
            }
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    for (final pinFooter in [false, true]) {
      testWidgets(
        'a sheet body ${pinFooter ? 'that asks for it pins its footer' : 'that does not ask keeps the footer in the scroll'} '
        'at 200%',
        (tester) async {
          _view(tester, _devices.first);
          await tester.pumpWidget(
            _app(
              Scaffold(
                body: SheetScrollBody(
                  pinFooter: pinFooter,
                  header: const Text('Header'),
                  summary: const Text('Summary'),
                  slivers: [
                    SliverList.builder(
                      itemCount: 40,
                      itemBuilder: (_, index) =>
                          SizedBox(height: 60, child: Text('Row $index')),
                    ),
                  ],
                  footer: const Text('Footer'),
                ),
              ),
              scale: 2,
              platform: TargetPlatform.iOS,
            ),
          );
          expect(_scrolls(find.text('Header')), isTrue);
          expect(find.byType(PinnedHeaderSliver), findsNothing);
          expect(
            _scrolls(find.text('Footer', skipOffstage: false)),
            !pinFooter,
          );
          expect(_scrolls(find.text('Summary', skipOffstage: false)), isTrue);
          expect(
            find.text('Footer').hitTestable().evaluate().isNotEmpty,
            pinFooter,
          );
        },
      );
    }
  });

  group('decision 114: the car sheet reads header, rails, the counter '
      'sentence, then the calendar', () {
    for (final device in _devices) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('${device.name} at ${_pct(scale)}', (tester) async {
          _view(tester, device);
          final search = CarSearchController(
            repository: FakeCarsRepository(),
            clock: _now,
          );
          addTearDown(search.dispose);
          await _pumpOpener(tester, scale, device.platform, (context) {
            showRentalDatesSheet(context, search, pickup: true);
          });
          await tester.drag(_monthsScroll(), const Offset(0, 20000));
          await tester.pumpAndSettle();
          final head = scale >= 1.75
              ? find.byType(RangeSummaryLine)
              : keptText('Pick-up');
          final rails = find.byType(SlotRail, skipOffstage: false);
          final sentence = find.byWidgetPredicate(
            (widget) =>
                widget is Text &&
                widget.semanticsLabel == counterHoursSentence(search.pickup),
            skipOffstage: false,
          );
          final calendar = find.byType(RangeCalendar, skipOffstage: false);
          expect(rails, findsNWidgets(2));
          expect(sentence, findsOneWidget);
          final order = [
            tester.getTopLeft(head).dy,
            tester.getTopLeft(rails.first).dy,
            tester.getTopLeft(rails.last).dy,
            tester.getTopLeft(sentence).dy,
            tester.getTopLeft(calendar.first).dy,
          ];
          for (var i = 1; i < order.length; i++) {
            expect(order[i], greaterThan(order[i - 1]), reason: 'step $i');
          }
          // The pick-up rail is read before the drop-off rail.
          expect(tester.widget<SlotRail>(rails.first).label, 'Pick-up time');
          expect(tester.widget<SlotRail>(rails.last).label, 'Drop-off time');
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('decision 116: Android predictive Back', () {
    Map<String, String> applicationAttributes(String manifest) {
      final tag = RegExp(r'<application\b([^>]*)>').firstMatch(manifest);
      expect(tag, isNotNull);
      return {
        for (final match in RegExp(
          r'([\w:]+)="([^"]*)"',
        ).allMatches(tag!.group(1)!))
          match.group(1)!: match.group(2)!,
      };
    }

    test('allowed: the manifest\'s application opts in to predictive Back, '
        'next to the backup attributes', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      final attributes = applicationAttributes(manifest);
      expect(attributes['android:enableOnBackInvokedCallback'], 'true');
      expect(attributes['android:allowBackup'], 'false');
      expect(
        attributes['android:dataExtractionRules'],
        '@xml/data_extraction_rules',
      );
      expect(attributes['android:fullBackupContent'], '@xml/backup_rules');
      // Once, on the application, so every activity takes it.
      expect(
        RegExp('enableOnBackInvokedCallback').allMatches(manifest),
        hasLength(1),
      );
    });

    test('denied: no other source set turns it off', () {
      for (final set in ['debug', 'profile']) {
        final file = File('android/app/src/$set/AndroidManifest.xml');
        if (!file.existsSync()) continue;
        expect(
          file.readAsStringSync(),
          isNot(contains('enableOnBackInvokedCallback')),
          reason: set,
        );
      }
    });

    /// Records what the framework tells Android about Back.
    List<bool> handlesBack(WidgetTester tester, List<String> calls) {
      final values = <bool>[];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call.method);
          if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
            values.add(call.arguments as bool);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return values;
    }

    testWidgets('allowed: Back from a root tab is left to Android, which '
        'leaves the app; results and sheets claim it and close first', (
      tester,
    ) async {
      final calls = <String>[];
      final values = handlesBack(tester, calls);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 915);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        TravelApp(services: testServices(await testSession())),
      );
      await tester.pumpAndSettle();

      // Explore's root: Android's own Back (and its preview) leaves.
      expect(values, isNotEmpty);
      expect(values.last, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(calls, contains('SystemNavigator.pop'));

      // A sheet over the root claims Back and closes on it.
      calls.clear();
      await hotelSearch.openTicket(tester);
      final guests = cell('Guests');
      await tester.ensureVisible(guests);
      await tester.pumpAndSettle();
      await tester.tap(guests);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(values.last, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(calls, isNot(contains('SystemNavigator.pop')));
      expect(values.last, isFalse);

      // Results in Explore's stack claim it. Back returns to the guide.
      await openSectionStays(tester);
      expect(find.byType(HotelResultsPage), findsOneWidget);
      expect(values.last, isTrue);

      // Another root tab leaves it to Android again; Explore's results
      // stay for when the traveler comes back.
      await tester.tap(tab('My Trips'));
      await tester.pumpAndSettle();
      expect(values.last, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(calls, contains('SystemNavigator.pop'));
      await tester.tap(tab('Explore'));
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsOneWidget);
      expect(values.last, isTrue);
      calls.clear();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsNothing);
      expect(calls, isNot(contains('SystemNavigator.pop')));
      expect(values.last, isFalse);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets(
      'denied: a sheet that holds Back claims it and keeps it',
      (tester) async {
        final calls = <String>[];
        final values = handlesBack(tester, calls);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(412, 915);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: travelAppTheme(platform: TargetPlatform.android),
            home: _opener(
              (context) => showTaskSheet<void>(
                context,
                title: 'Dates',
                builder: (_) =>
                    const PopScope(canPop: false, child: Text('Held sheet')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(values.last, isFalse);
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(values.last, isTrue);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Held sheet'), findsOneWidget);
        expect(calls, isNot(contains('SystemNavigator.pop')));
        expect(values.last, isTrue);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  });
}
