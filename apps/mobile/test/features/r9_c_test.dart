// Round R9, lane C: cars and pickers (PM decision 132 items 3, 4, 7 (cars),
// 11, 18 and 20 (cars)), on the golden devices' screens (iPhone 17 Pro 402 x
// 874 pt with its 62 / 34 pt insets, the Android phone 411 x 914 dp with 36
// / 24 dp) with Geist loaded, on both platforms at 100% and 200%, and at iOS
// AX5 (312%) where text is involved; with animations on and with
// disableAnimations where motion is involved.
//
// * Item 3: the driver age sheet is the shared picker scaffold: Done in the
//   pinned footer, clear of the home indicator, at every size; from 150% it
//   opens at the large detent.
// * Item 4: a picker's draft never reaches the ticket before Done, on any
//   close path, in any frame of the dismissal: the car driver age and dates
//   and times sheets, and the hotel guests and dates and flight party and
//   dates pickers (the audit).
// * Item 7 (cars): the counter picker's rows keep "Toronto time" whole.
// * Item 11: Done on a car draft that breaks a rule shows the rule on the
//   ticket at once, marking both date fields and the past pick-up time.
// * Item 18: a tap just after a sheet starts closing is never dropped: Sort,
//   then Filters; the driver age Done, then the next ticket cell.
// * Item 20 (cars): the car results skeleton uses the hotel skeleton's
//   blocks and tokens.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/travel_format.dart' show spokenDay, zonePlace;
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/cars/domain/rental_rules.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/counter_picker_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/drivers/car_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/icons.dart';
import 'cars/car_catalog.dart';

/// A golden device's screen, insets and platform.
class _Device {
  const _Device(this.name, this.size, this.top, this.bottom, this.platform);

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;
}

const _iPhone = _Device('iOS', Size(402, 874), 62, 34, TargetPlatform.iOS);
const _android = _Device(
  'Android',
  Size(411, 914),
  36,
  24,
  TargetPlatform.android,
);
const _devices = [_iPhone, _android];

/// iOS AX5 as the device reports it.
const _ax5 = 3.12;

/// 100% and 200% on both platforms.
const _twoSizes = <(_Device, double)>[
  (_iPhone, 1),
  (_iPhone, 2),
  (_android, 1),
  (_android, 2),
];

/// 100% and 200% on both platforms, and AX5 on the iPhone.
const _textSizes = <(_Device, double)>[..._twoSizes, (_iPhone, _ax5)];

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => reduced ? 'disableAnimations' : 'animations on';

/// [device]'s screen at [scale], with its safe-area insets; [height]
/// replaces its height (a tall screen where a whole page is read).
void _view(
  WidgetTester tester,
  _Device device,
  double scale, {
  double? height,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(
    device.size.width,
    height ?? device.size.height,
  );
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// The Cars ticket alone (its results push over it).
Future<FakeCarsRepository> _pumpTicket(
  WidgetTester tester,
  _Device device,
  double scale, {
  bool reduced = false,
  double? height,
  FakeCarsRepository? repository,
}) async {
  _view(tester, device, scale, height: height);
  final cars = repository ?? FakeCarsRepository((_) async => carCatalog);
  final services = testServices(
    await testSession(),
    cars: cars,
    today: carsNow,
  );
  await tester.pumpWidget(
    TestApp(
      services: services,
      platform: device.platform,
      disableAnimations: reduced,
      home: Scaffold(
        body: CarsPage(repository: cars, clock: services.clock),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return cars;
}

CarSearchController _search(WidgetTester tester) => tester
    .widget<CarSearchForm>(find.byType(CarSearchForm, skipOffstage: false))
    .search;

/// The ticket cell labelled [label] as the ticket draws it now.
TicketCell _cell(WidgetTester tester, String label) =>
    tester.widget<TicketCell>(
      find.byWidgetPredicate((w) => w is TicketCell && w.label == label),
    );

/// The ways a sheet closes without Done.
enum _Close { close, swipe, scrim, back }

/// Closes the open sheet [how], checking [check] in every frame from the
/// first move to the sheet's removal: the drag's own frames for a swipe,
/// then every 16 ms frame of the closing.
Future<void> _closeWatching(
  WidgetTester tester,
  _Close how,
  _Device device,
  void Function(String frame) check,
) async {
  check('open');
  switch (how) {
    case _Close.close:
      await tester.tap(find.byTooltip('Close'));
    case _Close.swipe:
      final top = tester.getTopLeft(find.byType(BottomSheet));
      final gesture = await tester.startGesture(
        Offset(device.size.width / 2, top.dy + 12),
      );
      for (var step = 0; step < 24; step++) {
        await gesture.moveBy(const Offset(0, 40));
        await tester.pump(const Duration(milliseconds: 16));
        check('drag $step');
      }
      await gesture.up();
    case _Close.scrim:
      await tester.tapAt(Offset(device.size.width / 2, 8));
    case _Close.back:
      await tester.binding.handlePopRoute();
  }
  for (var frame = 0; frame < 120; frame++) {
    check('closing frame $frame');
    if (find.byType(BottomSheet).evaluate().isEmpty) break;
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pumpAndSettle();
  check('closed');
  expect(find.byType(BottomSheet), findsNothing, reason: how.name);
}

/// The open sheet's footer and its Done.
Finder _footer() => find.byKey(sheetFooterKey);
Finder _footerDone() =>
    find.descendant(of: _footer(), matching: find.byType(FilledButton));

/// A page with one button that opens [open] (a sheet), and [ticket] (what
/// the committed search shows) above it.
Widget _opener(
  TargetPlatform platform,
  double scale,
  bool reduced,
  Listenable search,
  String Function() ticket,
  void Function(BuildContext context) open,
) => MaterialApp(
  theme: travelAppTheme(platform: platform),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(scale),
      disableAnimations: reduced,
    ),
    child: page!,
  ),
  home: Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListenableBuilder(
              listenable: search,
              builder: (context, _) =>
                  Text(ticket(), key: const ValueKey('ticket')),
            ),
            TextButton(
              onPressed: () => open(context),
              child: const Text('Open'),
            ),
          ],
        ),
      ),
    ),
  ),
);

String _ticketText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('ticket'))).data!;

/// Brings [target] to the middle of its scroll, then taps it.
Future<void> _tapInScroll(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The calendar day [day] in the open sheet (its spoken date first).
Finder _day(DateTime day) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.button == true &&
      (widget.properties.label?.startsWith(spokenDay(day)) ?? false),
);

/// The stepper's plus in the open sheet.
Finder _plus() => find.descendant(
  of: find.byType(DjlStepper),
  matching: findTravelIcon(TravelIcons.plus),
);

DateTime _now() => DateTime(2027, 1, 7, 9);

/// The SkeletonBlocks of the first skeleton card under [page], as (width,
/// height, radius).
List<(double?, double, double)> _blocks(WidgetTester tester, Finder page) {
  final card = find.descendant(of: page, matching: find.byType(Skeleton)).first;
  return [
    for (final element
        in find
            .descendant(of: card, matching: find.byType(SkeletonBlock))
            .evaluate())
      switch (element.widget as SkeletonBlock) {
        final block => (block.width, block.height, block.radius),
      },
  ];
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('decision 132 (4): a picker draft never reaches the ticket before '
      'Done, on any close path, in any frame', () {
    for (final (device, scale) in _twoSizes) {
      for (final reduced in const [false, true]) {
        for (final how in const [_Close.swipe, _Close.scrim, _Close.back]) {
          testWidgets('${device.name} at ${_pct(scale)}, ${_motion(reduced)}: '
              'driver age 21–24 then ${how.name}: the ticket reads 25–69 '
              'while the sheet is open and in every frame of its closing', (
            tester,
          ) async {
            await _pumpTicket(tester, device, scale, reduced: reduced);
            await carSearch.openDriverAge(tester);
            await tester.tap(find.text('21–24').last);
            await tester.pumpAndSettle();
            // The sheet shows the draft.
            expect(carSearch.ageChoice(tester, '21–24').selected, isTrue);
            await _closeWatching(tester, how, device, (frame) {
              expect(
                _cell(tester, 'Driver age').value,
                '25–69',
                reason: '${how.name}, $frame',
              );
              expect(
                _search(tester).driverAge,
                DriverAgeBand.age25To69,
                reason: frame,
              );
            });
            expect(tester.takeException(), isNull);
          });
        }

        testWidgets('${device.name} at ${_pct(scale)}, ${_motion(reduced)}: '
            'driver age Done keeps the band; allowed', (tester) async {
          await _pumpTicket(tester, device, scale, reduced: reduced);
          await carSearch.chooseDriverAge(tester, '21–24');
          expect(_cell(tester, 'Driver age').value, '21–24');
          expect(_search(tester).driverAge, DriverAgeBand.age21To24);
        });

        for (final how in _Close.values) {
          testWidgets('${device.name} at ${_pct(scale)}, ${_motion(reduced)}: '
              'a dates and times draft (drop-off 08:00 on the pick-up day) '
              'then ${how.name}: the ticket keeps 10:00 and its day, with no '
              'rule, in every frame', (tester) async {
            await _pumpTicket(tester, device, scale, reduced: reduced);
            final before = [
              for (final label in const [
                'Pick-up date',
                'Pick-up time',
                'Drop-off date',
                'Drop-off time',
              ])
                _cell(tester, label).semanticLabel,
            ];
            await carSearch.openDates(tester, 'Drop-off date');
            final pickupDay = _search(tester).pickupDate;
            await _tapInScroll(tester, carSearch.day(pickupDay));
            await _tapInScroll(
              tester,
              carSearch.slot('Drop-off time', '08:00'),
            );
            // The sheet holds the broken draft and says so.
            expect(
              find.descendant(
                of: find.byType(RentalDatesSheet),
                matching: find.text(RentalRules.dropoffOrder),
              ),
              findsOneWidget,
            );
            await _closeWatching(tester, how, device, (frame) {
              expect(
                [
                  for (final label in const [
                    'Pick-up date',
                    'Pick-up time',
                    'Drop-off date',
                    'Drop-off time',
                  ])
                    _cell(tester, label).semanticLabel,
                ],
                before,
                reason: '${how.name}, $frame',
              );
              expect(_search(tester).dropoffTime, '10:00', reason: frame);
              expect(
                find.descendant(
                  of: find.byType(CarSearchForm),
                  matching: find.text(RentalRules.dropoffOrder),
                ),
                findsNothing,
                reason: frame,
              );
            });
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    // The audit: the other pickers already keep a sheet-local draft; their
    // committed value holds in every frame of every close path.
    for (final device in _devices) {
      for (final scale in const [1.0, 2.0]) {
        for (final how in const [_Close.swipe, _Close.scrim, _Close.back]) {
          testWidgets('${device.name} at ${_pct(scale)}: hotel guests +1 '
              'then ${how.name} keeps 1 guest in every frame', (tester) async {
            _view(tester, device, 1);
            final search = HotelSearchController(
              repository: FakeHotelsRepository(),
              clock: _now,
            );
            addTearDown(search.dispose);
            await tester.pumpWidget(
              _opener(
                device.platform,
                scale,
                false,
                search,
                () => '${search.guests}',
                (context) => showGuestsPicker(context, search),
              ),
            );
            await tester.tap(find.text('Open'));
            await tester.pumpAndSettle();
            await _tapInScroll(tester, _plus());
            await _closeWatching(tester, how, device, (frame) {
              expect(_ticketText(tester), '1', reason: frame);
            });
          });

          testWidgets('${device.name} at ${_pct(scale)}: flight party +1 '
              'then ${how.name} keeps the party in every frame', (
            tester,
          ) async {
            _view(tester, device, 1);
            final search = FlightSearchController(
              repository: FakeFlightsRepository(),
              clock: _now,
            );
            addTearDown(search.dispose);
            final kept = '${search.passengers} ${search.cabin}';
            await tester.pumpWidget(
              _opener(
                device.platform,
                scale,
                false,
                search,
                () => '${search.passengers} ${search.cabin}',
                (context) => showFlightPartySheet(context, search),
              ),
            );
            await tester.tap(find.text('Open'));
            await tester.pumpAndSettle();
            await _tapInScroll(tester, _plus());
            await _closeWatching(tester, how, device, (frame) {
              expect(_ticketText(tester), kept, reason: frame);
            });
          });
        }

        for (final how in _Close.values) {
          testWidgets('${device.name} at ${_pct(scale)}: hotel dates draft '
              'then ${how.name} keeps the stay in every frame', (tester) async {
            _view(tester, device, 1);
            final search = HotelSearchController(
              repository: FakeHotelsRepository(),
              clock: _now,
            );
            addTearDown(search.dispose);
            final kept = '${search.checkIn} ${search.checkOut}';
            await tester.pumpWidget(
              _opener(
                device.platform,
                scale,
                false,
                search,
                () => '${search.checkIn} ${search.checkOut}',
                (context) =>
                    showStayDatesPicker(context, search, checkOut: true),
              ),
            );
            await tester.tap(find.text('Open'));
            await tester.pumpAndSettle();
            await _tapInScroll(tester, _day(DateTime(2027, 2, 10)));
            await _closeWatching(tester, how, device, (frame) {
              expect(_ticketText(tester), kept, reason: frame);
            });
          });

          testWidgets('${device.name} at ${_pct(scale)}: flight dates draft '
              'then ${how.name} keeps the trip in every frame', (tester) async {
            _view(tester, device, 1);
            final search =
                FlightSearchController(
                  repository: FakeFlightsRepository(),
                  clock: _now,
                )..chooseDates(
                  depart: DateTime(2027, 2, 7),
                  returnDate: DateTime(2027, 2, 14),
                );
            addTearDown(search.dispose);
            final kept = '${search.depart} ${search.returnDate}';
            await tester.pumpWidget(
              _opener(
                device.platform,
                scale,
                false,
                search,
                () => '${search.depart} ${search.returnDate}',
                (context) => showFlightDatesSheet(
                  context,
                  search,
                  end: FlightDateEnd.ret,
                ),
              ),
            );
            await tester.tap(find.text('Open'));
            await tester.pumpAndSettle();
            await _tapInScroll(tester, _day(DateTime(2027, 2, 16)));
            await _closeWatching(tester, how, device, (frame) {
              expect(_ticketText(tester), kept, reason: frame);
            });
          });
        }
      }
    }
  });

  group('decision 132 (3): the driver age sheet is the shared picker '
      'scaffold', () {
    for (final (device, scale) in [
      ..._textSizes,
      (_iPhone, 1.5),
      (_android, 1.5),
    ]) {
      testWidgets(
        '${device.name} at ${_pct(scale)}: Done is pinned in the '
        'footer above the ${device.name == 'iOS' ? 'home indicator' : 'gesture handle'}'
        '${scale >= 1.5 ? ', at the large detent' : ', sized to its content'}',
        (tester) async {
          await _pumpTicket(tester, device, scale);
          await carSearch.openDriverAge(tester);
          expect(find.byType(DriverAgeChoices), findsOneWidget);
          final done = _footerDone();
          expect(done, findsOneWidget, reason: 'Done is in the sheet footer');
          expect(done.hitTestable(), findsOneWidget);
          expect(
            find.ancestor(of: done, matching: find.byType(Scrollable)),
            findsNothing,
            reason: 'Done is pinned, not in the scroll',
          );
          final doneRect = tester.getRect(done);
          expect(
            doneRect.bottom,
            lessThanOrEqualTo(device.size.height - device.bottom + .5),
            reason: 'clear of the home indicator',
          );
          final sheet = tester.getRect(find.byType(BottomSheet));
          final available = device.size.height - device.top;
          if (scale >= 1.5) {
            expect(
              sheet.height,
              greaterThanOrEqualTo(available * .9),
              reason: 'the large detent',
            );
          } else {
            expect(sheet.height, lessThan(available * .8));
          }
          // The choices and the explanation are all reachable above Done.
          await tester.scrollUntilVisible(
            find.text(driverAgeExplanation),
            100,
            scrollable: find
                .descendant(
                  of: find.byType(BottomSheet),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          expect(tester.getRect(done), doneRect, reason: 'Done stays put');
          expect(
            tester.getRect(find.text(driverAgeExplanation)).top,
            lessThan(doneRect.top),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('decision 132 (11): Done on a car draft that breaks a rule shows the '
      'rule on the ticket at once', () {
    for (final (device, scale) in _textSizes) {
      testWidgets('${device.name} at ${_pct(scale)}: a pick-up at 07:00 today '
          '(past) and a drop-off at 07:00 the same day mark both dates and '
          'the pick-up time, with both sentences, before any search', (
        tester,
      ) async {
        final cars = await _pumpTicket(tester, device, scale, height: 2600);
        final today = DateTime(2027, 1, 7);
        await carSearch.openDates(tester, 'Pick-up date');
        await _tapInScroll(tester, carSearch.day(today));
        await _tapInScroll(tester, carSearch.day(today));
        await _tapInScroll(tester, carSearch.slot('Pick-up time', '07:00'));
        await _tapInScroll(tester, carSearch.slot('Drop-off time', '07:00'));
        await carSearch.closeDates(tester);

        // Allowed: the draft is kept, and its rules show on the ticket.
        final search = _search(tester);
        expect(search.pickupTime, '07:00');
        expect(search.dropoffDate, today);
        expect(_cell(tester, 'Pick-up date').error, RentalRules.futurePickup);
        expect(_cell(tester, 'Drop-off date').error, RentalRules.dropoffOrder);
        expect(_cell(tester, 'Pick-up time').error, RentalRules.futurePickup);
        // The drop-off on the pick-up day at its time: its time is part of
        // the rule too.
        expect(_cell(tester, 'Drop-off time').error, RentalRules.dropoffOrder);
        for (final rule in const [
          RentalRules.futurePickup,
          RentalRules.dropoffOrder,
        ]) {
          expect(
            find.descendant(
              of: find.byType(CarSearchForm),
              matching: find.text(rule),
            ),
            findsOneWidget,
            reason: rule,
          );
        }
        // Nothing was sent.
        expect(cars.searches, isEmpty);

        // A later Done that fixes them clears them.
        await carSearch.openDates(tester, 'Pick-up time');
        await _tapInScroll(tester, carSearch.slot('Pick-up time', '10:00'));
        await _tapInScroll(tester, carSearch.slot('Drop-off time', '12:00'));
        await carSearch.closeDates(tester);
        expect(_cell(tester, 'Pick-up date').error, isNull);
        expect(_cell(tester, 'Drop-off date').error, isNull);
        expect(_cell(tester, 'Pick-up time').error, isNull);
        expect(_cell(tester, 'Drop-off time').error, isNull);
        expect(find.text(RentalRules.futurePickup), findsNothing);
        expect(find.text(RentalRules.dropoffOrder), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('denied: a future pick-up whose drop-off day is earlier marks '
        'the dates, not the times', (tester) async {
      await _pumpTicket(tester, _iPhone, 1, height: 2600);
      final search = _search(tester);
      search.commitWhen((
        pickupDate: DateTime(2027, 2, 10),
        pickupTime: '10:00',
        dropoffDate: DateTime(2027, 2, 9),
        dropoffTime: '12:00',
      ));
      await tester.pumpAndSettle();
      expect(_cell(tester, 'Drop-off date').error, RentalRules.dropoffOrder);
      expect(_cell(tester, 'Drop-off time').error, isNull);
      expect(_cell(tester, 'Pick-up time').error, isNull);
    });
  });

  group('decision 132 (18): a tap just after a sheet starts closing is never '
      'dropped', () {
    for (final device in _devices) {
      for (final reduced in const [false, true]) {
        for (final frames in const [0, 1, 6]) {
          testWidgets('${device.name}, ${_motion(reduced)}: Sort "Lowest '
              'price", then Filters ${frames == 0 ? 'before the next frame' : 'after $frames frame(s)'} '
              'opens Filters', (tester) async {
            await _pumpTicket(
              tester,
              device,
              1,
              reduced: reduced,
              height: 2400,
            );
            await carSearch.search(tester);
            expect(find.byType(CarResultsPage), findsOneWidget);
            // The row scrolled to its end: Sort and Filters both in view.
            await tester.ensureVisible(chip('Filters'));
            await tester.pumpAndSettle();
            expect(chip('Sort').hitTestable(), findsOneWidget);
            await tester.tap(chip('Sort'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Lowest price').last);
            for (var i = 0; i < frames; i++) {
              await tester.pump(const Duration(milliseconds: 16));
            }
            // The sheet is closing (or about to): the first tap on Filters.
            await tester.tapAt(tester.getCenter(chip('Filters')));
            await tester.pumpAndSettle();
            expect(find.byType(CarFiltersSheet), findsOneWidget);
            expect(_search(tester).filters.sort, CarSort.price);
            expect(tester.takeException(), isNull);
          });
        }

        testWidgets('${device.name}, ${_motion(reduced)}: driver age Done, '
            'then at once the Pick-up date cell opens the dates sheet', (
          tester,
        ) async {
          await _pumpTicket(tester, device, 1, reduced: reduced, height: 2400);
          await carSearch.openDriverAge(tester);
          await tester.tap(find.text('70+').last);
          await tester.pumpAndSettle();
          final dateCell = tester.getCenter(cell('Pick-up date'));
          await tester.tap(_footerDone());
          await tester.tapAt(dateCell);
          await tester.pumpAndSettle();
          expect(find.byType(RentalDatesSheet), findsOneWidget);
          expect(_search(tester).driverAge, DriverAgeBand.age70Plus);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('denied: a tap on a sheet that is closing does nothing to '
        'the screen under it (a second Sort row)', (tester) async {
      await _pumpTicket(tester, _iPhone, 1, height: 2400);
      await carSearch.search(tester);
      await tester.ensureVisible(chip('Sort'));
      await tester.pumpAndSettle();
      await tester.tap(chip('Sort'));
      await tester.pumpAndSettle();
      final highest = tester.getCenter(find.text('Highest price').last);
      await tester.tap(find.text('Lowest price').last);
      await tester.tapAt(highest);
      await tester.pumpAndSettle();
      // The closing sheet took no second choice, and the results are still
      // there under it.
      expect(_search(tester).filters.sort, CarSort.price);
      expect(find.byType(CarResultsPage), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
    });
  });

  group('decision 132 (7): the counter picker keeps "Toronto time" whole', () {
    for (final (device, scale) in [..._textSizes, (_android, _ax5)]) {
      testWidgets('${device.name} at ${_pct(scale)}: every row\'s zone place '
          'sits on one line with its "time"; no line starts with the dot', (
        tester,
      ) async {
        _view(tester, device, scale, height: 6000);
        await tester.pumpWidget(
          MaterialApp(
            theme: travelAppTheme(platform: device.platform),
            home: CounterPickerPage(
              title: 'Pick-up location',
              counters: rentalLocations,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final rows = find.byType(CounterRow);
        expect(rows, findsWidgets);
        for (final element in rows.evaluate()) {
          final counter = (element.widget as CounterRow).counter;
          final place = zonePlace(counter.zone.id);
          final paragraphs = find
              .descendant(
                of: find.byElementPredicate((e) => e == element),
                matching: find.byType(RichText),
              )
              .evaluate()
              .map((e) => e.renderObject! as RenderParagraph)
              .toList();
          var seen = false;
          for (final paragraph in paragraphs) {
            final text = paragraph.text
                .toPlainText(includeSemanticsLabels: false)
                .replaceAll(' ', ' ');
            final at = text.indexOf(place);
            if (at < 0) continue;
            seen = true;
            final boxes = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: at, extentOffset: at + place.length),
            );
            final lines = {for (final box in boxes) box.top.round()};
            expect(
              lines,
              hasLength(1),
              reason: '"$place" of ${counter.code} drawn on one line',
            );
            // No drawn line starts with the dot: the paragraph laid out
            // again as drawn, line by line.
            final painter = TextPainter(
              text: paragraph.text,
              textScaler: paragraph.textScaler,
              textDirection: paragraph.textDirection,
            )..layout(maxWidth: paragraph.size.width);
            var offset = 0;
            while (offset < text.length) {
              final line = painter.getLineBoundary(
                TextPosition(offset: offset),
              );
              if (line.start > 0) {
                expect(
                  text.substring(line.start).trimLeft().startsWith('·'),
                  isFalse,
                  reason: '${counter.code}: a line starts with the dot',
                );
              }
              if (line.end <= offset) break;
              offset = line.end;
            }
            painter.dispose();
          }
          expect(seen, isTrue, reason: '${counter.code} names its place');
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('at 100% the row still reads "YYZ · Toronto time" as one '
        'line', (tester) async {
      _view(tester, _iPhone, 1);
      await tester.pumpWidget(
        MaterialApp(
          home: CounterPickerPage(
            title: 'Pick-up location',
            counters: rentalLocations,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('YYZ · Toronto time'), findsOneWidget);
    });
  });

  group('decision 132 (20): the car skeleton uses the hotel and flight '
      'skeleton tokens', () {
    for (final device in _devices) {
      for (final reduced in const [false, true]) {
        testWidgets('${device.name}, ${_motion(reduced)}: below the class '
            'panel the car card skeleton draws the hotel card skeleton\'s '
            'blocks', (tester) async {
          _view(tester, device, 1, height: 2400);
          final services = testServices(await testSession());
          final hotels = HotelSearchController(
            repository: FakeHotelsRepository((_) => pending()),
            clock: _now,
          )..setDestination('Toronto');
          addTearDown(hotels.dispose);
          hotels.search();
          await tester.pumpWidget(
            TestApp(
              services: services,
              platform: device.platform,
              disableAnimations: reduced,
              home: HotelResultsPage(search: hotels),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          final hotel = _blocks(tester, find.byType(HotelResultsPage));

          final cars = CarSearchController(
            repository: FakeCarsRepository((_) => pending()),
            clock: () => carsNow,
          );
          addTearDown(cars.dispose);
          cars.search();
          await tester.pumpWidget(
            TestApp(
              services: services,
              platform: device.platform,
              disableAnimations: reduced,
              home: CarResultsPage(search: cars),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          final car = _blocks(tester, find.byType(CarResultsPage));
          // Title, details and total remain shared. The car adds its
          // capacity, doors, transmission, bags and distance rows.
          expect(hotel, hasLength(5));
          expect(car, hasLength(10));
          expect([car[1], car[6], car[7], car.last], hotel.skip(1).toList());
          expect(car.sublist(2, 6), [
            for (final width in [62.0, 54.0, 65.0, 109.0]) (width, 16.0, 7.0),
          ]);
          expect(car[8], (153.0, 16.0, 7.0));
          expect(car.first.$2, 98.0);
          // The same document, the same skeleton (sweep and Desk blocks).
          expect(
            find.descendant(
              of: find.byType(CarResultsPage),
              matching: find.byType(Skeleton),
            ),
            findsNWidgets(3),
          );
        });
      }
    }
  });
}
