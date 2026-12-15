// Round R8b, lane C: cars (PM decision 129 items 1, 5 and 6), on the golden
// devices' screens (iPhone 17 Pro 402 x 874 pt, the Android phone 411 x 914
// dp) with Geist loaded, at 100% and 200% on both platforms and at iOS AX5
// (310%) where text is involved:
//
// * Item 1: the dates and times sheet commits only through Done. Close
//   (X), swipe-down and system Back discard its draft, so a drop-off before
//   the pick-up never reaches the ticket. The driver age picker keeps the
//   same rule.
// * Item 5 (cars): the Explore ticket keeps a running Retry-After countdown
//   under its held action, also after a "Free cancellation only" re-search
//   on the results was answered 429 (decision 121), once the results no
//   longer cover it; the search sheet over the results shows it under its
//   own Search.
// * Item 6: the class rail's first pill reads "Any class" as in Filters; a
//   same-location rental's count line reads "YYZ · 3 days" and a one-way
//   one "YYZ to YVR · 3 days"; "Free cancellation only" drops a car whose
//   legacy cancellationDeadlineAt has passed on the device clock (decision
//   45); the vehicle detail's tax row uses the web's "Taxes"; under reduced
//   motion the one-way drop-off cell crossfades at DjlMotion.fast with no
//   size animation.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/cancellation.dart'
    show freeCancellationHasEnded;
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/features/cars/domain/rental_rules.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_details.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/drivers/car_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import 'cars/car_catalog.dart';

/// A golden device's screen and platform.
class _Device {
  const _Device(this.name, this.size, this.platform);

  final String name;
  final Size size;
  final TargetPlatform platform;
}

const _iPhone = _Device('iOS', Size(402, 874), TargetPlatform.iOS);
const _android = _Device('Android', Size(411, 914), TargetPlatform.android);
const _devices = [_iPhone, _android];

/// 100% and 200% on both platforms, and AX5 (310%) on the iPhone.
const _sizes = <(_Device, double)>[
  (_iPhone, 1),
  (_iPhone, 2),
  (_iPhone, 3.1),
  (_android, 1),
  (_android, 2),
];

/// 100% and 200% on both platforms.
const _twoSizes = <(_Device, double)>[
  (_iPhone, 1),
  (_iPhone, 2),
  (_android, 1),
  (_android, 2),
];

String _pct(double scale) => '${(scale * 100).round()}%';

const _rateLimited = TravelFailure(
  'rate_limited',
  status: 429,
  retryAfter: Duration(seconds: 6),
);

void _view(WidgetTester tester, Size size, double scale) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// The Cars ticket alone (its results push over it), on [device] at
/// [scale].
Future<AppServices> _pumpTicket(
  WidgetTester tester,
  _Device device,
  double scale, {
  FakeCarsRepository? repository,
  bool reduced = false,
  DateTime? now,
  bool tall = false,
}) async {
  // A tall screen where only the result flow is read, not the screen's
  // height (the whole ticket and its action in view at large text).
  _view(tester, tall ? Size(device.size.width, 3200) : device.size, scale);
  final cars = repository ?? FakeCarsRepository((_) async => carCatalog);
  final services = testServices(
    await testSession(),
    cars: cars,
    today: now ?? carsNow,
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
  return services;
}

CarSearchController _search(WidgetTester tester) => tester
    .widget<CarSearchForm>(find.byType(CarSearchForm, skipOffstage: false))
    .search;

/// The search's two dates and two times (read field by field, so this file
/// also runs against the R7 build for the failing-first log).
List<Object> _when(CarSearchController search) => [
  search.pickupDate,
  search.pickupTime,
  search.dropoffDate,
  search.dropoffTime,
];

/// What the ticket's four date and time cells read.
List<String> _ticketWhen(WidgetTester tester) => [
  for (final label in const [
    'Pick-up date',
    'Pick-up time',
    'Drop-off date',
    'Drop-off time',
  ])
    tester.widget<TicketCell>(cell(label)).semanticLabel,
];

/// Opens the dates and times sheet on the drop-off and enters a draft that
/// breaks the order rule: drop-off on the pick-up day at 08:00, before the
/// 10:00 pick-up (the pre-check's evidence, check4 font200).
Future<void> _enterInvalidDraft(WidgetTester tester) async {
  await carSearch.openDates(tester, 'Drop-off date');
  expect(find.byType(RentalDatesSheet), findsOneWidget);
  final pickupDay = _search(tester).pickupDate;
  final day = carSearch.day(pickupDay);
  await tester.ensureVisible(day);
  await tester.pumpAndSettle();
  await tester.tap(day);
  await tester.pumpAndSettle();
  final slot = carSearch.slot('Drop-off time', '08:00');
  await tester.ensureVisible(slot);
  await tester.pumpAndSettle();
  await tester.tap(slot);
  await tester.pumpAndSettle();
  // The sheet holds the invalid draft and says so. The draft is the
  // sheet's own, apart from the ticket's search (PM decision 132 (4)).
  final draft = tester
      .widget<RentalDatesSheet>(find.byType(RentalDatesSheet))
      .draft!;
  expect(draft.dropoffTime, '08:00');
  expect(
    RentalRules.check(draft.request, now: _search(tester).now).dropoffWhen,
    RentalRules.dropoffOrder,
  );
  expect(
    find.descendant(
      of: find.byType(RentalDatesSheet),
      matching: find.text(RentalRules.dropoffOrder),
    ),
    findsOneWidget,
  );
}

/// The ways a sheet is dismissed without Done.
enum _Dismiss { close, swipe, back }

Future<void> _dismiss(WidgetTester tester, _Dismiss how, double width) async {
  switch (how) {
    case _Dismiss.close:
      await tester.tap(find.byTooltip('Close'));
    case _Dismiss.swipe:
      // A swipe down from under the grabber.
      final top = tester.getTopLeft(find.byType(BottomSheet));
      await tester.flingFrom(
        Offset(width / 2, top.dy + 10),
        const Offset(0, 700),
        2000,
      );
    case _Dismiss.back:
      await tester.binding.handlePopRoute();
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('decision 129 (1): the car dates and times sheet commits only '
      'through Done', () {
    for (final (device, scale) in _sizes) {
      for (final how in _Dismiss.values) {
        testWidgets('${device.name} at ${_pct(scale)}: ${how.name} discards '
            'an invalid draft, so the ticket keeps the rental it had and '
            'shows no rule', (tester) async {
          await _pumpTicket(tester, device, scale);
          final before = _ticketWhen(tester);
          final kept = _when(_search(tester));

          await _enterInvalidDraft(tester);
          await _dismiss(tester, how, device.size.width);

          // Denied: the draft never reaches the ticket.
          expect(find.byType(RentalDatesSheet), findsNothing);
          expect(_when(_search(tester)), kept);
          expect(_ticketWhen(tester), before);
          expect(
            RentalRules.check(
              _search(tester).request,
              now: _search(tester).now,
            ).dropoffWhen,
            isNull,
          );
          expect(find.text(RentalRules.dropoffOrder), findsNothing);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('${device.name} at ${_pct(scale)}: Done commits the '
          'draft to the ticket', (tester) async {
        await _pumpTicket(tester, device, scale);
        await carSearch.openDates(tester, 'Drop-off time');
        final slot = carSearch.slot('Drop-off time', '12:00');
        await tester.ensureVisible(slot);
        await tester.pumpAndSettle();
        await tester.tap(slot);
        await tester.pumpAndSettle();
        await carSearch.closeDates(tester);

        // Allowed: Done keeps it, and the ticket shows it.
        expect(find.byType(RentalDatesSheet), findsNothing);
        expect(_search(tester).dropoffTime, '12:00');
        expect(
          tester.widget<TicketCell>(cell('Drop-off time')).semanticLabel,
          'Drop-off time · 12:00',
        );
        // A later Close keeps what Done committed.
        await carSearch.openDates(tester, 'Drop-off time');
        await _dismiss(tester, _Dismiss.close, device.size.width);
        expect(_search(tester).dropoffTime, '12:00');
        expect(tester.takeException(), isNull);
      });
    }

    for (final (device, scale) in _twoSizes) {
      testWidgets('${device.name} at ${_pct(scale)}: a draft that fixes the '
          'rule the ticket shows, then Close, puts back the rental and its '
          'rule on the ticket (round R8 review)', (tester) async {
        await _pumpTicket(tester, device, scale);
        // Done commits an invalid draft (PM decision 130, accepted), and
        // Search shows its rule on the ticket.
        await _enterInvalidDraft(tester);
        await carSearch.closeDates(tester);
        final broken = _when(_search(tester));
        final search = find.text('Search cars');
        await tester.ensureVisible(search);
        await tester.pumpAndSettle();
        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(find.text(RentalRules.dropoffOrder), findsWidgets);

        // The sheet's draft fixes the order: the rule clears as it applies.
        await carSearch.openDates(tester, 'Drop-off time');
        final slot = carSearch.slot('Drop-off time', '12:00');
        await tester.ensureVisible(slot);
        await tester.pumpAndSettle();
        await tester.tap(slot);
        await tester.pumpAndSettle();
        // The sheet's draft no longer breaks the rule; the ticket keeps the
        // rental and the rule it had until Done (PM decision 132 (4)).
        expect(
          find.descendant(
            of: find.byType(RentalDatesSheet),
            matching: find.text(RentalRules.dropoffOrder),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(CarSearchForm),
            matching: find.text(RentalRules.dropoffOrder),
          ),
          findsWidgets,
        );

        // Close discards it: the broken rental is back, and so is its rule.
        await _dismiss(tester, _Dismiss.close, device.size.width);
        expect(find.byType(RentalDatesSheet), findsNothing);
        expect(_when(_search(tester)), broken);
        expect(find.text(RentalRules.dropoffOrder), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (device, scale) in _twoSizes) {
      testWidgets('${device.name} at ${_pct(scale)}: the driver age picker '
          'keeps a band only through Done; swipe-down and Back put back the age '
          'it opened on', (tester) async {
        await _pumpTicket(tester, device, scale);
        String age() =>
            tester.widget<TicketCell>(cell('Driver age')).value ?? '';
        expect(age(), '25–69');

        for (final how in [_Dismiss.swipe, _Dismiss.back]) {
          await carSearch.openDriverAge(tester);
          await tester.tap(find.text('70+').last);
          await tester.pumpAndSettle();
          expect(carSearch.ageChoice(tester, '70+').selected, isTrue);
          await _dismiss(tester, how, device.size.width);
          expect(find.byType(DriverAgeChoices), findsNothing);
          expect(age(), '25–69', reason: how.name);
          expect(_search(tester).driverAge, DriverAgeBand.age25To69);
        }

        await carSearch.chooseDriverAge(tester, '70+');
        expect(age(), '70+');
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('decision 129 (5): the Home cars ticket keeps a running '
      'Retry-After countdown under its held action', () {
    for (final (device, scale) in _sizes) {
      testWidgets('${device.name} at ${_pct(scale)}: after a "Free '
          'cancellation only" re-search was answered 429, Back to Home '
          'shows the countdown under the held Search cars; while the '
          'results cover the ticket it stays out', (tester) async {
        _view(tester, Size(device.size.width, 2400), scale);
        final cars = FakeCarsRepository((request) async {
          if (request.refundable) throw _rateLimited;
          return carCatalog;
        });
        final services = testServices(
          await testSession(),
          cars: cars,
          today: carsNow,
        );
        await tester.pumpWidget(
          TestApp(
            services: services,
            platform: device.platform,
            home: HomeShell(services: services),
          ),
        );
        await tester.pumpAndSettle();
        final segment = vertical('Cars');
        await tester.ensureVisible(segment);
        await tester.pumpAndSettle();
        await tester.tap(segment);
        await tester.pumpAndSettle();
        await carSearch.search(tester);
        expect(find.byType(CarResultsPage), findsOneWidget);

        final freeOnly = chip('Free cancellation only');
        await tester.ensureVisible(freeOnly);
        await tester.pumpAndSettle();
        await tester.tap(freeOnly);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final search = _search(tester);
        expect(search.retry.waiting, isTrue);
        expect(search.filterFailure, isNotNull);

        Finder ticketWait() => find.descendant(
          of: find.byType(CarSearchForm, skipOffstage: false),
          matching: find.byType(WaitLine, skipOffstage: false),
        );
        // The results show the wait beside their own Retry; the covered
        // ticket adds none.
        expect(ticketWait().hitTestable(), findsNothing);

        await carSearch.backToTicket(tester);
        expect(find.byType(CarResultsPage), findsNothing);

        // Allowed: the held action with the running countdown under it.
        final action = find.byType(CompactSearch);
        expect(tester.widget<CompactSearch>(action).onSubmit, isNull);
        expect(ticketWait(), findsOneWidget);
        final first = tester.widget<WaitLine>(ticketWait()).message;
        expect(first, startsWith('Try again in '));
        expect(
          tester.getTopLeft(ticketWait()).dy,
          greaterThanOrEqualTo(
            tester.getBottomLeft(find.text(carSearchLabel)).dy - .5,
          ),
          reason: 'the countdown sits under the action',
        );
        await tester.pump(const Duration(seconds: 2));
        final later = tester.widget<WaitLine>(ticketWait()).message;
        expect(later, isNot(first), reason: 'the countdown runs');
        expect(later, startsWith('Try again in '));
        expect(tester.takeException(), isNull);

        // Once the wait is over the line leaves and Search works again.
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
        // PM decision 134 (1): the line keeps its room, empty and silent.
        expect(tester.widget<WaitLine>(ticketWait()).ended, isTrue);
        expect(tester.widget<CompactSearch>(action).onSubmit, isNotNull);
      });
    }

    for (final device in _devices) {
      testWidgets('${device.name}: the search sheet over the results shows '
          'the countdown under its own held Search', (tester) async {
        final cars = FakeCarsRepository((request) async {
          if (request.refundable) throw _rateLimited;
          return carCatalog;
        });
        await _pumpTicket(tester, device, 1, repository: cars, tall: true);
        await carSearch.search(tester);
        final freeOnly = chip('Free cancellation only');
        await tester.ensureVisible(freeOnly);
        await tester.pumpAndSettle();
        await tester.tap(freeOnly);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(_search(tester).filterFailure, isNotNull);

        await tester.tap(find.byType(SearchStub));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final sheetForm = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(CarSearchForm),
        );
        expect(sheetForm, findsOneWidget);
        final wait = find.descendant(
          of: sheetForm,
          matching: find.byType(WaitLine),
        );
        expect(wait, findsOneWidget);
        final action = find.descendant(
          of: sheetForm,
          matching: find.widgetWithText(DjlPill, carSearchLabel),
        );
        expect(tester.widget<DjlPill>(action).onPressed, isNull);
        await tester.pump(const Duration(seconds: 7));
        await tester.pumpAndSettle();
      });
    }
  });

  group('decision 129 (6): car results and the vehicle detail', () {
    for (final (device, scale) in _sizes) {
      testWidgets('${device.name} at ${_pct(scale)}: the class rail starts '
          'with "Any class", as Filters does', (tester) async {
        await _pumpTicket(tester, device, scale, tall: true);
        await carSearch.search(tester);
        final rail = find.byKey(const ValueKey('car-class-rail'));
        expect(
          find.descendant(of: rail, matching: find.text('Any class')),
          findsOneWidget,
        );
        expect(find.text('All classes'), findsNothing);
        // The first pill is "Any class", left of every class.
        final any = tester.getTopLeft(
          find.descendant(of: rail, matching: find.text('Any class')),
        );
        final economy = find.descendant(
          of: rail,
          matching: find.text('Economy'),
        );
        expect(any.dx, lessThan(tester.getTopLeft(economy).dx));

        // Filters name the same value the same way.
        final filters = chip('Filters');
        await tester.ensureVisible(filters);
        await tester.pumpAndSettle();
        await tester.tap(filters);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(CarFiltersSheet),
            matching: find.text('Any class'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('${device.name} at ${_pct(scale)}: the count line reads '
          '"YYZ · 3 days" for a same-location rental and "YYZ to YVR · 4 '
          'days" for a one-way one', (tester) async {
        await _pumpTicket(tester, device, scale, tall: true);
        await carSearch.search(tester);
        expect(keptText('YYZ · 3 days'), findsOneWidget);
        expect(keptText('YYZ to YYZ · 3 days'), findsNothing);

        await carSearch.backToTicket(tester);
        final oneWay = carSearch.oneWay;
        await tester.ensureVisible(oneWay);
        await tester.pumpAndSettle();
        await tester.tap(oneWay);
        await tester.pumpAndSettle();
        await carSearch.search(tester);
        // Toronto to Vancouver: the three-hour zone difference makes the
        // rental four started days.
        expect(keptText('YYZ to YVR · 4 days'), findsOneWidget);
        expect(keptText('YYZ · 4 days'), findsNothing);
        expect(keptText('YYZ · 3 days'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('${device.name} at ${_pct(scale)}: the vehicle detail\'s '
          'tax row reads "Taxes", the web\'s label', (tester) async {
        _view(tester, Size(device.size.width, 5200 * scale), scale);
        final services = testServices(await testSession());
        await tester.pumpWidget(
          TestApp(
            services: services,
            platform: device.platform,
            home: CarOfferDetails(offer: oneWayYoungDriver),
          ),
        );
        await tester.pumpAndSettle();
        expect(const CarKindView().taxLabel, 'Taxes');
        expect(inPage(find.text('Taxes')), findsOneWidget);
        expect(find.text('Sales tax'), findsNothing);
        // The included line keeps its own words.
        expect(find.text('Sales tax on the online price'), findsOneWidget);
        // The row sits after the pre-tax price, as before.
        expect(
          tester.getTopLeft(inPage(find.text('Taxes'))).dy,
          greaterThan(
            tester
                .getTopLeft(find.text('Price before tax (rental and fees)'))
                .dy,
          ),
        );
        expect(tester.takeException(), isNull);
      });
    }

    group('"Free cancellation only" and a legacy deadline (decision 45)', () {
      final ended = carOfferWith(
        id: 'car-legacy-ended',
        title: 'Nissan Versa or similar',
        details: {
          ...carDetails(vehicleName: 'Nissan Versa or similar'),
          'cancellationDeadlineAt': '2027-01-07T13:00:00.000Z',
        },
      );
      // carOffer: no server tier, legacy deadline 2027-02-05T15:00Z.
      final ahead = carOffer;

      test('without a server tier the legacy deadline ends the free promise '
          'on the device clock', () {
        final before = DateTime.utc(2027, 1, 7, 12, 59);
        final after = DateTime.utc(2027, 1, 7, 13);
        expect(freeCancellationNow(ended, now: before), isTrue);
        expect(freeCancellationNow(ended, now: after), isFalse);
        expect(freeCancellationNow(ahead, now: after), isTrue);
        // Without a clock it stays the server's answer.
        expect(freeCancellationNow(ended), isTrue);
        // The card line and the filter agree.
        expect(
          carResultCancellation(ended, now: after),
          freeCancellationHasEnded,
        );
        const filters = CarFilters(freeCancellation: true);
        expect(filters.apply([ended, ahead], now: before), [ended, ahead]);
        expect(filters.apply([ended, ahead], now: after), [ahead]);
        // The chip off keeps both.
        expect(const CarFilters().apply([ended, ahead], now: after), [
          ended,
          ahead,
        ]);
      });

      for (final device in _devices) {
        testWidgets('${device.name}: the results drop a car whose legacy '
            'deadline has passed once the chip is on', (tester) async {
          final cars = FakeCarsRepository((_) async => [ended, ahead]);
          await _pumpTicket(tester, device, 1, repository: cars, tall: true);
          await carSearch.search(tester);
          expect(find.text('2 cars'), findsOneWidget);
          expect(find.text(freeCancellationHasEnded), findsOneWidget);

          final freeOnly = chip('Free cancellation only');
          await tester.ensureVisible(freeOnly);
          await tester.pumpAndSettle();
          await tester.tap(freeOnly);
          await tester.pumpAndSettle();
          expect(cars.searches.last.refundable, isTrue);
          expect(find.text('1 car'), findsOneWidget);
          expect(find.text(ended.title), findsNothing);
          expect(find.text(ahead.title), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    });

    for (final (device, scale) in _twoSizes) {
      testWidgets('${device.name} at ${_pct(scale)}, animations off: the '
          'one-way drop-off crossfades at DjlMotion.fast and the ticket '
          'takes its new height at once', (tester) async {
        await _pumpTicket(tester, device, scale, reduced: true);
        final oneWay = carSearch.oneWay;
        await tester.ensureVisible(oneWay);
        await tester.pumpAndSettle();
        final dateBefore = tester.getTopLeft(cell('Pick-up date')).dy;
        await tester.tap(oneWay);
        await tester.pump();
        final dropoff = cell('Drop-off · YVR');
        expect(dropoff, findsOneWidget);
        expect(
          find.ancestor(of: dropoff, matching: find.byType(AnimatedSize)),
          findsNothing,
        );
        final switcher = tester.widget<AnimatedSwitcher>(
          find.ancestor(of: dropoff, matching: find.byType(AnimatedSwitcher)),
        );
        expect(switcher.duration, DjlMotion.fast);
        await tester.pump(const Duration(milliseconds: 75));
        final fade = tester.widget<FadeTransition>(
          find
              .ancestor(of: dropoff, matching: find.byType(FadeTransition))
              .first,
        );
        expect(fade.opacity.value, greaterThan(0));
        expect(fade.opacity.value, lessThan(1));
        final dateMid = tester.getTopLeft(cell('Pick-up date')).dy;
        expect(dateMid, greaterThan(dateBefore));
        await tester.pumpAndSettle();
        // No size animation: the rows under it were already in place.
        expect(tester.getTopLeft(cell('Pick-up date')).dy, dateMid);
        expect(
          tester
              .widget<FadeTransition>(
                find
                    .ancestor(
                      of: dropoff,
                      matching: find.byType(FadeTransition),
                    )
                    .first,
              )
              .opacity
              .value,
          1,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('${device.name} at ${_pct(scale)}, animations on: the '
          'drop-off slides in over 200 ms with its size', (tester) async {
        await _pumpTicket(tester, device, scale);
        final oneWay = carSearch.oneWay;
        await tester.ensureVisible(oneWay);
        await tester.pumpAndSettle();
        final dateBefore = tester.getTopLeft(cell('Pick-up date')).dy;
        await tester.tap(oneWay);
        await tester.pump();
        final dropoff = cell('Drop-off · YVR');
        expect(
          find.ancestor(of: dropoff, matching: find.byType(AnimatedSize)),
          findsOneWidget,
        );
        final switcher = tester.widget<AnimatedSwitcher>(
          find.ancestor(of: dropoff, matching: find.byType(AnimatedSwitcher)),
        );
        expect(switcher.duration, DjlMotion.status);
        await tester.pump(const Duration(milliseconds: 60));
        final dateMid = tester.getTopLeft(cell('Pick-up date')).dy;
        await tester.pumpAndSettle();
        final dateAfter = tester.getTopLeft(cell('Pick-up date')).dy;
        expect(dateMid, greaterThan(dateBefore));
        expect(dateMid, lessThan(dateAfter));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
