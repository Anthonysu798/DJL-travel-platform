// R5b (PM decision 118), on iOS and Android at 100%, 150%, 175% and 200%
// text, on the golden devices' screens and safe areas.
//
// * Below 150% every rule that applies shows over Done (decision 113). The
//   car dates and times sheet is the only picker that can show two at once
//   (a pick-up in the past and a drop-off not after it): from 150% it shows
//   one at a time, the first in reading order (pick-up before drop-off),
//   and the next once the first is resolved, announced as it appears.
// * No rule line is cut through: on the golden devices one rule fits its
//   room whole, so the notices draw no scroll edge (the 25% cap and its
//   hairline stay a fallback for phones too small to fit one rule,
//   r5_test.dart). Done stays pinned, on screen and hittable; the months
//   keep at least 45% of the sheet.
// * Done's spoken label names every rule that applies after its selection,
//   at every text size, even one the sheet does not show, and drops a rule
//   once it is resolved; the hotel and flight dates sheets' Done names
//   their rule too. Denied: with no rule applying, Done says its selection
//   alone. Done's visible label and what it does do not change.
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/core/validation/field_rules.dart';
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
import '../support/text_scan.dart';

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

/// Opens [open] (a sheet) from a page on [platform] at [scale] text.
Future<void> _pumpOpener(
  WidgetTester tester,
  double scale,
  TargetPlatform platform,
  void Function(BuildContext context) open,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: travelAppTheme(platform: platform),
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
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

/// The open sheet's footer.
Finder _footer() => find.byKey(sheetFooterKey);

/// The open sheet's Done.
Finder _done() =>
    find.descendant(of: _footer(), matching: find.byType(FilledButton));

/// The open sheet.
Finder _sheet() => find.byType(BottomSheet);

/// The calendar's scroll in an open dates sheet.
Finder _monthsScroll() => find
    .ancestor(
      of: find.byType(RangeCalendar, skipOffstage: false).first,
      matching: find.byType(Scrollable),
    )
    .first;

/// The footer's in-place scroll around the notices (from 150% text).
Finder _inPlace() =>
    find.descendant(of: _footer(), matching: find.byType(Scrollable));

/// The hairline drawn at the bottom edge of a footer's notices while they
/// scroll in place.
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

/// The rule notices drawn in the open sheet's footer.
Finder _notices() =>
    find.descendant(of: _footer(), matching: find.byType(InlineNotice));

/// [rule]'s sentence in the open sheet's footer.
Finder _rule(String rule) => find.descendant(
  of: _footer(),
  matching: find.text(rule, skipOffstage: false),
);

/// The slot [time] on the rail labelled [rail] ("Pick-up time").
Finder _slot(String rail, String time) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is SlotRail && w.label == rail,
    skipOffstage: false,
  ),
  matching: find.text(time, skipOffstage: false),
);

/// The calendar day labelled from [day] (its spoken date first).
Finder _day(DateTime day) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      (widget.properties.label?.startsWith(spokenDay(day)) ?? false),
);

/// Brings [target] to the middle of its scrolls, then taps it.
Future<void> _tapInScroll(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Every rule sentence a dates sheet can show.
const _allRules = [
  RentalRules.sameCountry,
  RentalRules.counterHours,
  RentalRules.futurePickup,
  RentalRules.horizon,
  RentalRules.dropoffOrder,
  RentalRules.rentalLength,
  RentalRules.clockChange,
  RentalRules.driverAge,
  FieldMessages.checkInPast,
  FieldMessages.stayLength,
  FieldMessages.departPast,
  FieldMessages.returnOrder,
  FieldMessages.returnLength,
];

/// Done's spoken label in the open sheet.
String _spoken(WidgetTester tester) => tester.getSemantics(_done()).label;

/// Done's visible label in the open sheet.
String _visible() => find
    .descendant(of: _done(), matching: find.byType(Text))
    .evaluate()
    .map((element) => (element.widget as Text).data!)
    .single;

/// The car sheet with both rules: a pick-up in the past (07:00 today, the
/// clock at 09:00) and a drop-off that is not after it.
Future<CarSearchController> _openRefusedCar(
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
  return search;
}

/// The open car sheet's draft: the rental it shows and checks until Done
/// keeps it (PM decision 132 (4)).
RentalWhenDraft _draft(WidgetTester tester) =>
    tester.widget<RentalDatesSheet>(find.byType(RentalDatesSheet)).draft!;

/// The car's Done label for the rental in the open sheet ([search], its
/// draft), before any rule.
String _carSelection(RentalWhenDraft search) {
  final days = search.request.rentalDays;
  return [
    'Done',
    'pick-up ${spokenDay(search.pickupDate)}, ${search.pickupTime}',
    'drop-off ${spokenDay(search.dropoffDate)}, ${search.dropoffTime}',
    if (days != null && days >= 1) CarLabels.days(days),
  ].join(', ');
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('decision 118: the car sheet shows every rule below 150%, one at a '
      'time from 150%', () {
    for (final device in _devices) {
      for (final scale in _scales) {
        final oneAtATime = scale >= 1.5;
        testWidgets(
          '${device.name} at ${_pct(scale)} with both rules: '
          '${oneAtATime ? 'only the pick-up rule shows, whole; resolving it shows the drop-off rule' : 'both rules show over Done, pick-up first'}',
          (tester) async {
            final semantics = tester.ensureSemantics();
            final search = await _openRefusedCar(tester, device, scale);
            expect(tester.takeException(), isNull, reason: 'no overflow');
            expect(
              RentalRules.check(search.request, now: _now()).pickupWhen,
              RentalRules.futurePickup,
            );
            expect(
              RentalRules.check(search.request, now: _now()).dropoffWhen,
              RentalRules.dropoffOrder,
            );
            final doneRect = tester.getRect(_done());

            /// The rules drawn now: each whole over Done, in the footer,
            /// never cut by the notices' room; Done and the months as
            /// decision 113 keeps them.
            void expectWhole(List<String> rules) {
              expect(_notices(), findsNWidgets(rules.length));
              for (final rule in _allRules) {
                expect(
                  _rule(rule),
                  rules.contains(rule) ? findsOneWidget : findsNothing,
                  reason: rule,
                );
              }
              final footer = tester.getRect(_footer());
              for (final rule in rules) {
                final text = tester.getRect(_rule(rule));
                expect(
                  text.top,
                  greaterThanOrEqualTo(footer.top),
                  reason: rule,
                );
                expect(text.bottom, lessThanOrEqualTo(doneRect.top + .5));
                // A newly shown rule is announced.
                expect(
                  tester.getSemantics(_rule(rule)),
                  containsSemantics(label: rule, isLiveRegion: true),
                );
                if (oneAtATime) {
                  final room = tester.getRect(_inPlace());
                  expect(text.top, greaterThanOrEqualTo(room.top - .5));
                  expect(text.bottom, lessThanOrEqualTo(room.bottom + .5));
                }
              }
              // Reading order: pick-up's rule above drop-off's.
              if (rules.length == 2) {
                expect(
                  tester.getRect(_rule(rules.first)).bottom,
                  lessThanOrEqualTo(tester.getRect(_rule(rules.last)).top),
                );
              }
              if (oneAtATime) {
                // One rule fits its room: nothing scrolls in place, and the
                // fallback's hairline is not drawn.
                expect(_inPlace(), findsOneWidget);
                expect(
                  tester
                      .state<ScrollableState>(_inPlace())
                      .position
                      .maxScrollExtent,
                  0,
                );
                expect(_noticeEdge(), findsNothing);
                final body = tester.getRect(find.byType(SheetScrollBody));
                expect(
                  tester.getRect(_inPlace()).height,
                  lessThanOrEqualTo(
                    body.height * SheetScrollBody.noticeShare + .5,
                  ),
                );
              } else {
                expect(_inPlace(), findsNothing);
              }
              final done = tester.getRect(_done());
              for (final (drawn, pinned) in [
                (done.left, doneRect.left),
                (done.top, doneRect.top),
                (done.right, doneRect.right),
                (done.bottom, doneRect.bottom),
              ]) {
                expect(drawn, closeTo(pinned, .01), reason: 'Done stays put');
              }
              expect(_done().hitTestable(), findsOneWidget);
              expect(
                find.ancestor(of: _done(), matching: find.byType(Scrollable)),
                findsNothing,
                reason: 'Done stays pinned',
              );
              expect(doneRect.top, greaterThanOrEqualTo(0));
              expect(
                doneRect.bottom,
                lessThanOrEqualTo(device.size.height - device.bottom + .5),
              );
              final sheet = tester.getRect(_sheet());
              expect(
                tester.getRect(_monthsScroll()).height / sheet.height,
                greaterThanOrEqualTo(.45),
                reason: 'the months keep at least 45% of the sheet',
              );
              expect(linesStartingWithDot(), isEmpty, reason: 'decision 112');
              // A word breaks only at its own hyphen ("pick-" / "up.", PM
              // decision 119); no other word is split.
              expect(
                splitWordsOnScreen().where(
                  (split) => !split.substring(1).split('"').first.contains('-'),
                ),
                isEmpty,
              );
              expect(tester.takeException(), isNull);
            }

            expectWhole([
              RentalRules.futurePickup,
              if (!oneAtATime) RentalRules.dropoffOrder,
            ]);

            // Resolving the first rule: a pick-up later today.
            await _tapInScroll(tester, _slot('Pick-up time', '10:00'));
            expect(_draft(tester).pickupTime, '10:00');
            expect(
              RentalRules.check(_draft(tester).request, now: _now()).pickupWhen,
              isNull,
            );
            expectWhole([RentalRules.dropoffOrder]);

            // Resolving the second: a drop-off after pick-up. No rule
            // remains, so none shows.
            await _tapInScroll(tester, _slot('Drop-off time', '12:00'));
            expect(_draft(tester).dropoffTime, '12:00');
            expect(_notices(), findsNothing);
            for (final rule in _allRules) {
              expect(_rule(rule), findsNothing, reason: rule);
            }
            expect(_done().hitTestable(), findsOneWidget);
            expect(tester.takeException(), isNull);
            semantics.dispose();
          },
        );
      }
    }

    // Review R5b-1: the switch is 150% (decision 113's), not the sizes
    // below it where the sheet stacks (125%) or the rails unpin (130%).
    for (final device in _devices) {
      for (final scale in const [1.3, 1.4]) {
        testWidgets('${device.name} at ${_pct(scale)} with both rules: '
            'below 150% both rules still show over Done, pick-up first; '
            'denied: one at a time', (tester) async {
          final semantics = tester.ensureSemantics();
          await _openRefusedCar(tester, device, scale);
          expect(tester.takeException(), isNull);
          final doneTop = tester.getRect(_done()).top;
          expect(_notices(), findsNWidgets(2));
          expect(_inPlace(), findsNothing, reason: 'no cap below 150%');
          final footer = tester.getRect(_footer());
          for (final rule in const [
            RentalRules.futurePickup,
            RentalRules.dropoffOrder,
          ]) {
            expect(_rule(rule), findsOneWidget, reason: rule);
            final text = tester.getRect(_rule(rule));
            expect(text.top, greaterThanOrEqualTo(footer.top), reason: rule);
            expect(text.bottom, lessThanOrEqualTo(doneTop + .5), reason: rule);
            expect(
              tester.getSemantics(_rule(rule)),
              containsSemantics(label: rule, isLiveRegion: true),
            );
          }
          expect(
            tester.getRect(_rule(RentalRules.futurePickup)).bottom,
            lessThanOrEqualTo(
              tester.getRect(_rule(RentalRules.dropoffOrder)).top,
            ),
          );
          expect(
            _spoken(tester),
            '${_carSelection(_draft(tester))}. ${RentalRules.futurePickup} '
            '${RentalRules.dropoffOrder}',
          );
          expect(_done().hitTestable(), findsOneWidget);

          // Resolving the pick-up rule leaves the drop-off rule alone.
          await _tapInScroll(tester, _slot('Pick-up time', '10:00'));
          expect(_notices(), findsOneWidget);
          expect(_rule(RentalRules.futurePickup), findsNothing);
          expect(_rule(RentalRules.dropoffOrder), findsOneWidget);
          expect(tester.getRect(_done()).top, closeTo(doneTop, .5));
          expect(tester.takeException(), isNull);
          semantics.dispose();
        });
      }
    }
  });

  group('decision 118: Done\'s spoken label names every rule that applies', () {
    for (final device in _devices) {
      for (final scale in _scales) {
        testWidgets('${device.name} car dates and times at ${_pct(scale)}: '
            'both rules, even where one shows; a resolved rule is dropped; '
            'denied: no rule, no rule text', (tester) async {
          final semantics = tester.ensureSemantics();
          final search = await _openRefusedCar(tester, device, scale);
          final both =
              '${_carSelection(_draft(tester))}. ${RentalRules.futurePickup} '
              '${RentalRules.dropoffOrder}';
          expect(
            tester.getSemantics(_done()),
            containsSemantics(label: both, isButton: true, isEnabled: true),
          );
          // From 150% the drop-off rule is not drawn, but it is spoken.
          expect(
            _rule(RentalRules.dropoffOrder),
            scale >= 1.5 ? findsNothing : findsOneWidget,
          );
          expect(_spoken(tester), contains(RentalRules.dropoffOrder));
          // The pill still shows "Done".
          expect(_visible(), 'Done');

          await _tapInScroll(tester, _slot('Pick-up time', '10:00'));
          expect(
            _spoken(tester),
            '${_carSelection(_draft(tester))}. ${RentalRules.dropoffOrder}',
          );
          expect(_spoken(tester), isNot(contains(RentalRules.futurePickup)));
          expect(find.bySemanticsLabel(both), findsNothing);

          await _tapInScroll(tester, _slot('Drop-off time', '12:00'));
          // Denied: no rule applies, so Done says the rental alone.
          expect(
            _spoken(tester),
            'Done, pick-up ${spokenDay(DateTime(2027, 1, 7))}, 10:00, '
            'drop-off ${spokenDay(DateTime(2027, 1, 7))}, 12:00, 1 day',
          );
          for (final rule in _allRules) {
            expect(_spoken(tester), isNot(contains(rule)), reason: rule);
          }
          expect(_visible(), 'Done');

          // Done still keeps the choice and closes.
          await tester.tap(_done());
          await tester.pumpAndSettle();
          expect(_sheet(), findsNothing);
          expect(search.pickupTime, '10:00');
          expect(search.dropoffTime, '12:00');
          semantics.dispose();
        });
      }
    }

    for (final scale in const [1.0, 2.0]) {
      testWidgets('hotel dates at ${_pct(scale)}: Done names the stay rule '
          'while it applies, and not after', (tester) async {
        final semantics = tester.ensureSemantics();
        _view(tester, _devices.first);
        final search =
            HotelSearchController(
              repository: FakeHotelsRepository(),
              clock: _now,
            )..chooseRange(
              checkIn: DateTime(2027, 2, 6),
              checkOut: DateTime(2027, 3, 20),
            );
        addTearDown(search.dispose);
        await _pumpOpener(tester, scale, TargetPlatform.iOS, (context) {
          showStayDatesPicker(context, search, checkOut: true);
        });
        final refused =
            'Done, ${spokenDay(DateTime(2027, 2, 6))} to '
            '${spokenDay(DateTime(2027, 3, 20))}, 42 nights. '
            '${FieldMessages.stayLength}';
        expect(
          tester.getSemantics(_done()),
          containsSemantics(label: refused, isButton: true),
        );
        expect(
          find.descendant(
            of: _footer(),
            matching: find.text(FieldMessages.stayLength),
          ),
          findsOneWidget,
        );
        // The pill still shows the nights.
        expect(_visible(), 'Done · 42 nights');

        await _tapInScroll(tester, _day(DateTime(2027, 2, 10)));
        expect(
          _spoken(tester),
          'Done, ${spokenDay(DateTime(2027, 2, 6))} to '
          '${spokenDay(DateTime(2027, 2, 10))}, 4 nights',
        );
        for (final rule in _allRules) {
          expect(_spoken(tester), isNot(contains(rule)), reason: rule);
        }
        expect(find.bySemanticsLabel(refused), findsNothing);
        semantics.dispose();
      });

      testWidgets('flight dates at ${_pct(scale)}: Done names the dates rule '
          'while it applies, and not after', (tester) async {
        final semantics = tester.ensureSemantics();
        _view(tester, _devices.last);
        final search =
            FlightSearchController(
              repository: FakeFlightsRepository(),
              clock: _now,
            )..chooseDates(
              depart: DateTime(2027, 2, 7),
              returnDate: DateTime(2028, 2, 14),
            );
        addTearDown(search.dispose);
        await _pumpOpener(tester, scale, TargetPlatform.android, (context) {
          showFlightDatesSheet(context, search, end: FlightDateEnd.ret);
        });
        final refused =
            'Done, ${spokenDay(DateTime(2027, 2, 7))} to '
            '${spokenDay(DateTime(2028, 2, 14))}. '
            '${FieldMessages.returnLength}';
        expect(
          tester.getSemantics(_done()),
          containsSemantics(label: refused, isButton: true),
        );
        expect(
          find.descendant(
            of: _footer(),
            matching: find.text(FieldMessages.returnLength),
          ),
          findsOneWidget,
        );
        expect(_visible(), 'Done');

        await _tapInScroll(tester, _day(DateTime(2027, 2, 16)));
        expect(
          _spoken(tester),
          'Done, ${spokenDay(DateTime(2027, 2, 7))} to '
          '${spokenDay(DateTime(2027, 2, 16))}',
        );
        for (final rule in _allRules) {
          expect(_spoken(tester), isNot(contains(rule)), reason: rule);
        }
        expect(find.bySemanticsLabel(refused), findsNothing);
        semantics.dispose();
      });
    }

    test('spokenWithRules: the selection, then each rule after a full stop; '
        'denied: no rule, the selection alone', () {
      expect(spokenWithRules('Done, 2 guests', const []), 'Done, 2 guests');
      expect(
        spokenWithRules('Done, x', const ['Rule one.', 'Rule two.']),
        'Done, x. Rule one. Rule two.',
      );
    });
  });

  group('PM decision 119: an identical rule on both ends shows and is '
      'spoken once', () {
    for (final device in _devices) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets(
          '${device.name} at ${(scale * 100).round()}%: both ends past '
          'the 18-month horizon give one notice and one spoken sentence; '
          'denied: never twice',
          (tester) async {
            _view(tester, device);
            final search = CarSearchController(
              repository: FakeCarsRepository(),
              clock: _now,
            );
            addTearDown(search.dispose);
            search
              ..chooseDate(pickup: true, selection: DateTime(2028, 9, 1))
              ..chooseDate(pickup: false, selection: DateTime(2028, 12, 1));
            final problems = RentalRules.check(search.request, now: _now());
            expect(problems.pickupWhen, RentalRules.horizon);
            expect(problems.dropoffWhen, RentalRules.horizon);
            final semantics = tester.ensureSemantics();
            await _pumpOpener(tester, scale, device.platform, (context) {
              showRentalDatesSheet(context, search, pickup: true);
            });
            expect(
              find.descendant(
                of: _footer(),
                matching: find.text(RentalRules.horizon, skipOffstage: false),
              ),
              findsOneWidget,
            );
            final spoken = _spoken(tester);
            expect(
              RentalRules.horizon.allMatches(spoken).length,
              1,
              reason: spoken,
            );
            expect(
              spoken,
              '${_carSelection(_draft(tester))}. ${RentalRules.horizon}',
            );
            expect(tester.takeException(), isNull);
            semantics.dispose();
          },
        );
      }
    }
  });
}
