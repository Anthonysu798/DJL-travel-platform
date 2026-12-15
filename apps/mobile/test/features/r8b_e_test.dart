// Round R8b, lane E (PM decision 129, items 1 to 5, 8 and 18 for Explore,
// hotels and flights), on the golden devices' screens (iPhone 17 Pro 402 x
// 874 pt, the Android phone 411 x 914 dp) with Geist loaded:
//
// * (1) The hotel dates and guests sheets and the flight dates and
//   passengers sheets commit only through Done; Close (X), swipe-down and
//   system Back discard the draft, so an invalid draft never reaches the
//   ticket.
// * (2) The flight results' "Refundable only" re-search runs its line in
//   the reserved slot under the chips and says "Updating results" beside
//   the count, as hotel results do.
// * (3) The airport list equals the web's (a parity test reading the web's
//   source when it is beside this app).
// * (4) The airport and destination pickers' clear control reads "Clear
//   search".
// * (5) The Explore tickets keep a running Retry-After countdown under the
//   action whenever it is held, a failed re-search's too; the fares board
//   loads as "Loading fares".
// * From 150% text the flight dates sheet opens with its fields in view
//   over the selected month.
// * (8) A stacked fare leg draws a short route rule with one dot per stop.
// * (18) The hotel first-search skeleton keeps its status in the semantics
//   tree while it fades in.
import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/flights/data/flights_repository.dart';
import 'package:djl_travel/features/flights/presentation/pages/airport_picker_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/shared/widgets/filter_refresh.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import '../support/fixtures.dart';
import '../support/icons.dart';

/// A golden device's screen: logical size, safe areas and platform.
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

/// 100% and 200% on both platforms.
const _plain = <(_Device, double)>[
  (_iPhone, 1),
  (_iPhone, 2),
  (_android, 1),
  (_android, 2),
];

/// [_plain] and iOS AX5 (310%), where text is involved.
const _sizes = <(_Device, double)>[..._plain, (_iPhone, 3.1)];

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => 'animations ${reduced ? 'off' : 'on'}';

DateTime _now() => DateTime(2027, 1, 7, 9);

const _rateLimited = TravelFailure(
  'rate_limited',
  status: 429,
  retryAfter: Duration(seconds: 6),
);

/// The app as these tests drive it: the production router, the app's own
/// theme for [platform], and the reader's motion setting.
class _App extends StatelessWidget {
  const _App({
    required this.services,
    required this.home,
    required this.platform,
    this.reduced = false,
    super.key,
  });

  final AppServices services;
  final Widget home;
  final TargetPlatform platform;
  final bool reduced;

  @override
  Widget build(BuildContext context) => AppScope(
    services: services,
    child: MaterialApp(
      theme: travelAppTheme(platform: platform),
      onGenerateRoute: AppRouter.onGenerateRoute,
      onUnknownRoute: AppRouter.onUnknownRoute,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(supportsAnnounce: true, disableAnimations: reduced),
        child: child!,
      ),
      home: home,
    ),
  );
}

/// Sets the view to [device] at [scale] text, undone at tear-down.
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

/// Pumps [home] on [device] at [scale] text.
Future<AppServices> _pump(
  WidgetTester tester,
  _Device device,
  Widget Function(AppServices services) home, {
  double scale = 1,
  bool reduced = false,
  AppServices? services,
}) async {
  await tester.runAsync(loadBrandFonts);
  _view(tester, device, scale);
  final app = services ?? testServices(await testSession());
  await tester.pumpWidget(
    _App(
      key: UniqueKey(),
      services: app,
      platform: device.platform,
      reduced: reduced,
      home: home(app),
    ),
  );
  await tester.pump();
  return app;
}

/// A page with one "Open" button that runs [open].
Widget _opener(void Function(BuildContext context) open) => Builder(
  builder: (context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => open(context),
        child: const Text('Open'),
      ),
    ),
  ),
);

/// Opens a sheet from [_opener] on [device] at [scale].
Future<void> _openSheet(
  WidgetTester tester,
  _Device device,
  double scale,
  void Function(BuildContext context) open, {
  bool reduced = false,
}) async {
  await _pump(
    tester,
    device,
    (_) => _opener(open),
    scale: scale,
    reduced: reduced,
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

/// The open sheet.
Finder _sheet() => find.byType(BottomSheet);

/// The day cell for [day] in an open calendar.
Finder _day(DateTime day) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      (widget.properties.label?.startsWith(spokenDay(day)) ?? false),
  description: 'day ${spokenDay(day)}',
);

/// Brings [target] into its scroll's view and taps it: a month the sheet
/// has not built yet (beyond its scroll's cache) is scrolled to first.
Future<void> _tapInScroll(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find
          .descendant(of: _sheet(), matching: find.byType(Scrollable))
          .first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The ways a sheet closes without Done (PM decision 129 (1)).
enum _Dismiss { close, swipe, back }

/// Closes the open sheet by [how].
Future<void> _dismiss(WidgetTester tester, _Dismiss how) async {
  switch (how) {
    case _Dismiss.close:
      await tester.tap(
        find.descendant(of: _sheet(), matching: find.byTooltip('Close')),
      );
    case _Dismiss.swipe:
      // From the drag handle, down past half the sheet.
      final top = tester.getTopLeft(_sheet());
      await tester.dragFrom(
        top + const Offset(120, 12),
        Offset(0, tester.view.physicalSize.height),
      );
    case _Dismiss.back:
      await tester.binding.handlePopRoute();
  }
  await tester.pumpAndSettle();
  expect(_sheet(), findsNothing, reason: 'the sheet closed by ${how.name}');
}

/// The plus button of the open sheet's stepper.
Finder _plus() => find
    .ancestor(
      of: find.descendant(
        of: find.byType(DjlStepper),
        matching: findTravelIcon(TravelIcons.plus),
      ),
      matching: find.byType(GestureDetector),
    )
    .first;

/// The hotel search the hotel sheets open over: Feb 6 to Feb 8, 2027, one
/// guest.
HotelSearchController _hotels() {
  final search = HotelSearchController(
    repository: FakeHotelsRepository(),
    clock: _now,
  )..chooseRange(checkIn: DateTime(2027, 2, 6), checkOut: DateTime(2027, 2, 8));
  addTearDown(search.dispose);
  return search;
}

/// The flight search the flight sheets open over: a round trip from Feb 7
/// to Feb 14, 2027, one passenger in any cabin.
FlightSearchController _flights() {
  final search =
      FlightSearchController(repository: FakeFlightsRepository(), clock: _now)
        ..chooseDates(
          depart: DateTime(2027, 2, 7),
          returnDate: DateTime(2027, 2, 14),
        );
  addTearDown(search.dispose);
  return search;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  _draftTests();
  _flightUpdatingTests();
  _airportParityTests();
  _clearSearchTests();
  _exploreWaitTests();
  _flightDatesHeaderTests();
  _stackedLegTests();
  _hotelSkeletonTests();
}

// ---------------------------------------------------------------------------
// (1) Only Done commits.

void _draftTests() {
  group('decision 129 (1): a sheet commits only through Done', () {
    for (final (device, scale) in _plain) {
      final at = '${device.name} at ${_pct(scale)}';

      // The dates sheets have a Close (X); the content-sized guests and
      // passengers sheets close by swipe-down and Back.
      for (final how in _Dismiss.values) {
        testWidgets('$at: hotel dates, ${how.name} discards the draft, even '
            'one the stay rule refuses; Done applies it', (tester) async {
          final search = _hotels();
          void open(BuildContext context) =>
              showStayDatesPicker(context, search, checkOut: true);
          await _openSheet(tester, device, scale, open);
          // 40 nights: refused in place, still only a draft.
          await _tapInScroll(tester, _day(DateTime(2027, 3, 18)));
          expect(find.text('Choose a stay of 1 to 30 nights.'), findsOneWidget);
          await _dismiss(tester, how);
          expect(search.checkIn, DateTime(2027, 2, 6));
          expect(search.checkOut, DateTime(2027, 2, 8));

          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          await _tapInScroll(tester, _day(DateTime(2027, 2, 10)));
          await tester.tap(find.byKey(datesDoneKey));
          await tester.pumpAndSettle();
          expect(search.checkOut, DateTime(2027, 2, 10));
        });

        testWidgets('$at: flight dates, ${how.name} discards the draft, even '
            'an incomplete round trip; Done applies it', (tester) async {
          final search = _flights();
          void open(BuildContext context) =>
              showFlightDatesSheet(context, search);
          await _openSheet(tester, device, scale, open);
          // A departure past the return clears it: Done waits for one.
          await _tapInScroll(tester, _day(DateTime(2027, 2, 20)));
          await _dismiss(tester, how);
          expect(search.depart, DateTime(2027, 2, 7));
          expect(search.roundTrip, isTrue);
          expect(search.returnDate, DateTime(2027, 2, 14));

          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          await _tapInScroll(tester, _day(DateTime(2027, 2, 9)));
          await _tapInScroll(tester, _day(DateTime(2027, 2, 16)));
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();
          expect(search.depart, DateTime(2027, 2, 9));
          expect(search.returnDate, DateTime(2027, 2, 16));
        });
      }

      for (final how in [_Dismiss.swipe, _Dismiss.back]) {
        testWidgets('$at: hotel guests, ${how.name} discards the draft; Done '
            'applies it', (tester) async {
          final search = _hotels();
          void open(BuildContext context) => showGuestsPicker(context, search);
          await _openSheet(tester, device, scale, open);
          await tester.tap(_plus());
          await tester.pump();
          await tester.tap(_plus());
          await tester.pumpAndSettle();
          // The sheet follows the draft; the ticket does not.
          expect(tester.widget<DjlStepper>(find.byType(DjlStepper)).value, 3);
          expect(
            find.descendant(of: _sheet(), matching: find.text('3 guests')),
            findsWidgets,
          );
          expect(search.guests, 1);
          await _dismiss(tester, how);
          expect(search.guests, 1);

          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          expect(tester.widget<DjlStepper>(find.byType(DjlStepper)).value, 1);
          await tester.tap(_plus());
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(guestsDoneKey));
          await tester.pumpAndSettle();
          expect(search.guests, 2);
        });

        testWidgets('$at: flight passengers and cabin, ${how.name} discards '
            'the draft; Done applies it', (tester) async {
          final search = _flights();
          void open(BuildContext context) =>
              showFlightPartySheet(context, search);
          await _openSheet(tester, device, scale, open);
          await _tapInScroll(tester, _plus());
          await _tapInScroll(
            tester,
            find.descendant(
              of: find.byType(ChoiceGroup<String>),
              matching: find.text('Business'),
            ),
          );
          expect(
            find.descendant(
              of: _sheet(),
              matching: find.bySemanticsLabel('2 passengers · Business'),
            ),
            findsWidgets,
          );
          expect(search.passengers, 1);
          expect(search.cabin, anyCabin);
          await _dismiss(tester, how);
          expect(search.passengers, 1);
          expect(search.cabin, anyCabin);

          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          expect(tester.widget<DjlStepper>(find.byType(DjlStepper)).value, 1);
          await _tapInScroll(tester, _plus());
          await _tapInScroll(
            tester,
            find.descendant(
              of: find.byType(ChoiceGroup<String>),
              matching: find.text('Premium Economy'),
            ),
          );
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();
          expect(search.passengers, 2);
          expect(search.cabin, 'Premium Economy');
        });
      }
    }
  });
  // PM decision 130 (accepted): Done in the guests and passengers sheets is
  // held while a search runs, so a draft is never applied mid-search (round
  // R8 review).
  group('decision 130: Done in the guests and passengers sheets is held '
      'while a search runs', () {
    for (final device in _devices) {
      testWidgets('${device.name}: hotel guests', (tester) async {
        final pending = Completer<List<Offer>>();
        final search =
            HotelSearchController(
              repository: FakeHotelsRepository((_) => pending.future),
              clock: _now,
            )..chooseRange(
              checkIn: DateTime(2027, 2, 6),
              checkOut: DateTime(2027, 2, 8),
            );
        addTearDown(search.dispose);
        search.destination.text = 'Belize City';
        void open(BuildContext context) => showGuestsPicker(context, search);
        await _openSheet(tester, device, 1, open);
        await tester.tap(_plus());
        await tester.pumpAndSettle();
        expect(tester.widget<DjlStepper>(find.byType(DjlStepper)).value, 2);
        unawaited(search.search());
        await tester.pump();
        expect(search.searching, isTrue);
        final done = find.byKey(guestsDoneKey);
        // Denied: Done is held, and a tap on it applies nothing.
        expect(
          tester
              .widget<DjlPill>(
                find.ancestor(of: done, matching: find.byType(DjlPill)).first,
              )
              .onPressed,
          isNull,
        );
        await tester.tap(done, warnIfMissed: false);
        await tester.pump();
        expect(search.guests, 1);
        expect(_sheet(), findsOneWidget);
        // Allowed: once the search has answered, Done applies the draft.
        pending.complete(const [hotelOffer]);
        await tester.pumpAndSettle();
        expect(search.searching, isFalse);
        await tester.tap(done);
        await tester.pumpAndSettle();
        expect(search.guests, 2);
      });

      testWidgets('${device.name}: flight passengers and cabin', (
        tester,
      ) async {
        final pending = Completer<List<Offer>>();
        final search =
            FlightSearchController(
              repository: FakeFlightsRepository((_) => pending.future),
              clock: _now,
            )..chooseDates(
              depart: DateTime(2027, 2, 7),
              returnDate: DateTime(2027, 2, 14),
            );
        addTearDown(search.dispose);
        void open(BuildContext context) =>
            showFlightPartySheet(context, search);
        await _openSheet(tester, device, 1, open);
        await _tapInScroll(tester, _plus());
        expect(tester.widget<DjlStepper>(find.byType(DjlStepper)).value, 2);
        unawaited(search.search());
        await tester.pump();
        expect(search.searching, isTrue);
        final done = find.descendant(of: _sheet(), matching: find.text('Done'));
        // Denied: Done is held, and a tap on it applies nothing.
        expect(
          tester
              .widget<DjlPill>(
                find.ancestor(of: done, matching: find.byType(DjlPill)).first,
              )
              .onPressed,
          isNull,
        );
        await tester.tap(done, warnIfMissed: false);
        await tester.pump();
        expect(search.passengers, 1);
        expect(_sheet(), findsOneWidget);
        // Allowed: once the search has answered, Done applies the draft.
        pending.complete(const [flightOffer]);
        await tester.pumpAndSettle();
        expect(search.searching, isFalse);
        await tester.tap(done);
        await tester.pumpAndSettle();
        expect(search.passengers, 2);
      });
    }
  });
}

// ---------------------------------------------------------------------------
// (2) The flights re-search uses the reserved slot and the caption.

/// Flight results listed once, then "Refundable only" searching again
/// (held until the test answers it) on [device] at [scale].
Future<Completer<List<Offer>>> _refining(
  WidgetTester tester,
  _Device device,
  double scale, {
  required bool reduced,
}) async {
  final pending = Completer<List<Offer>>();
  final repository = FakeFlightsRepository(
    (search) =>
        search.refundable ? pending.future : Future.value(const [flightOffer]),
  );
  final search = FlightSearchController(repository: repository, clock: _now)
    ..chooseDates(depart: DateTime(2027, 2, 7));
  addTearDown(search.dispose);
  await search.search();
  await _pump(
    tester,
    device,
    (_) => FlightResultsPage(search: search),
    scale: scale,
    reduced: reduced,
  );
  await tester.pumpAndSettle();
  return pending;
}

void _flightUpdatingTests() {
  group('decision 129 (2): the flights "Refundable only" re-search', () {
    for (final (device, scale) in _sizes) {
      for (final reduced in [false, true]) {
        testWidgets('${device.name} at ${_pct(scale)}, ${_motion(reduced)}: '
            'the line runs in the reserved slot under the chips and "Updating '
            'results" shows beside the count; nothing moves', (tester) async {
          final semantics = tester.ensureSemantics();
          final pending = await _refining(
            tester,
            device,
            scale,
            reduced: reduced,
          );
          final count = find.textContaining(RegExp(r'^\d+ fares?$'));
          expect(count, findsOneWidget);
          final chips = find.byKey(const ValueKey('flight-filters'));
          final chipsBefore = tester.getRect(chips);
          final countBefore = tester.getRect(count);
          // At rest the slot is reserved and empty.
          expect(
            find.byWidgetPredicate((w) => w is UpdatingLine && !w.updating),
            findsOneWidget,
          );

          await tester.tap(find.text('Refundable only'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          final line = find.byWidgetPredicate(
            (w) => w is UpdatingLine && w.updating,
          );
          expect(line, findsOneWidget, reason: 'one line, in the slot');
          final slot = tester.getRect(line);
          expect(slot.top, greaterThanOrEqualTo(chipsBefore.bottom));
          expect(slot.bottom, lessThanOrEqualTo(tester.getRect(count).top));
          expect(slot.height, UpdatingLine.height);
          // The caption beside the count, the page's one such node.
          final caption = find.byWidgetPredicate(
            (w) => w is UpdatingCaption && w.updating,
          );
          expect(caption, findsOneWidget);
          // Beside the count, or from AX5 wrapped right under it.
          expect(
            tester.getRect(caption).top,
            lessThanOrEqualTo(tester.getRect(count).bottom + .5),
          );
          expect(find.bySemanticsLabel(updatingResultsLabel), findsOneWidget);
          expect(
            tester
                .widget<UpdatingResults>(find.byType(UpdatingResults))
                .indicator,
            isFalse,
          );
          // The chips and the count keep their place.
          expect(tester.getRect(chips), chipsBefore);
          expect(tester.getRect(count), countBefore);

          pending.complete(const [flightOffer]);
          await tester.pumpAndSettle();
          expect(find.bySemanticsLabel(updatingResultsLabel), findsNothing);
          expect(tester.getTopLeft(count), countBefore.topLeft);
          semantics.dispose();
        });
      }
    }
  });
}

// ---------------------------------------------------------------------------
// (3) One airport list, the web's.

/// The web's airport list as recorded with this round
/// (apps/web/src/features/hotels/search-form.tsx, `airportOptions`): what
/// the mobile list is compared with when the web's source is not beside
/// this app.
const _webAirports = [
  'YYZ — Toronto Pearson',
  'YUL — Montréal',
  'YVR — Vancouver',
  'YYC — Calgary',
  'JFK — New York Kennedy',
  'LGA — New York LaGuardia',
  'MIA — Miami',
  'LHR — London Heathrow',
  'CDG — Paris Charles de Gaulle',
  'HND — Tokyo Haneda',
  'BZE — Belize City',
];

/// The web's form source, found from this app's directory upward.
File? _webForm() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 6; i++) {
    for (final path in [
      'apps/web/src/features/hotels/search-form.tsx',
      '../web/src/features/hotels/search-form.tsx',
    ]) {
      final file = File('${dir.path}/$path');
      if (file.existsSync()) return file;
    }
    dir = dir.parent;
  }
  return null;
}

/// "YYZ — Toronto Pearson" entries as a code to name map.
Map<String, String> _named(Iterable<String> options) => {
  for (final option in options)
    option.split(' — ').first.trim(): option.split(' — ').last.trim(),
};

void _airportParityTests() {
  group('decision 129 (3): one airport list, equal to the web\'s', () {
    test('the recorded web list matches the web\'s own source', () {
      final file = _webForm();
      if (file == null) {
        // ignore: avoid_print
        print(
          'The web source is not beside this app; the mobile list is '
          'compared with the recorded web list only.',
        );
        return;
      }
      final source = file.readAsStringSync();
      final list = RegExp(
        r'export const airportOptions = \[([^\]]*)\]',
      ).firstMatch(source);
      if (list == null) {
        // The web form now searches its whole airport directory
        // (flights/duffel-airports.json) instead of an airportOptions list:
        // every recorded airport must still be one the web offers.
        final directory = File(
          '${file.parent.parent.path}/flights/duffel-airports.json',
        );
        expect(directory.existsSync(), isTrue, reason: directory.path);
        final codes = {
          for (final entry in jsonDecode(directory.readAsStringSync()) as List)
            (entry as Map)['code'] as String,
        };
        for (final code in _named(_webAirports).keys) {
          expect(codes, contains(code), reason: code);
        }
        return;
      }
      final options = RegExp(
        r'"([^"]+)"',
      ).allMatches(list.group(1)!).map((m) => m.group(1)!).toList();
      expect(options, _webAirports);
    });

    test('allowed: every airport is the web\'s, by code and name; denied: '
        'no name of its own', () {
      final mobile = {
        for (final airport in syntheticAirports) airport.code: airport.name,
      };
      expect(mobile, _named(_webAirports));
      expect(syntheticAirports, hasLength(_webAirports.length));
      // The ticket and the picker read the same list.
      final search = FlightSearchController(
        repository: FakeFlightsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      for (final MapEntry(key: code, value: name) in _named(
        _webAirports,
      ).entries) {
        expect(search.airportName(code), name, reason: code);
      }
      for (final stale in [
        'Montréal Trudeau',
        'Vancouver International',
        'Calgary International',
        'Miami International',
      ]) {
        expect(mobile.values, isNot(contains(stale)));
      }
    });

    for (final device in _devices) {
      testWidgets('${device.name}: the picker lists the web\'s names', (
        tester,
      ) async {
        await _pump(
          tester,
          device,
          (services) => AirportPickerPage(
            title: AirportPickerPage.departureTitle,
            airports: services.flights.airports,
          ),
        );
        await tester.pumpAndSettle();
        for (final name in ['Montréal', 'Vancouver', 'Calgary', 'Miami']) {
          await tester.scrollUntilVisible(
            find.text(name),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text(name), findsOneWidget);
        }
        expect(find.text('Montréal Trudeau'), findsNothing);
      });
    }
  });
}

// ---------------------------------------------------------------------------
// (4) "Clear search".

void _clearSearchTests() {
  group('decision 129 (4): every search field\'s clear control reads "Clear '
      'search"', () {
    for (final device in _devices) {
      testWidgets('${device.name}: the airport picker', (tester) async {
        await _pump(
          tester,
          device,
          (services) => AirportPickerPage(
            title: AirportPickerPage.departureTitle,
            airports: services.flights.airports,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Clear search'), findsNothing);
        await tester.enterText(find.byType(TextField), 'Atlantis');
        await tester.pump();
        expect(find.byTooltip('Clear search'), findsOneWidget);
        expect(find.byTooltip('Delete'), findsNothing);
        await tester.tap(find.byTooltip('Clear search'));
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );
      });

      testWidgets('${device.name}: the hotel destination picker', (
        tester,
      ) async {
        final search = _hotels();
        await _openSheetPage(
          tester,
          device,
          (context) => showDestinationPicker(context, search),
        );
        await tester.enterText(find.byType(TextField), 'Lisbon');
        await tester.pump();
        expect(find.byTooltip('Clear search'), findsOneWidget);
        expect(find.byTooltip('Delete'), findsNothing);
        await tester.tap(find.byTooltip('Clear search'));
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );
      });
    }
  });
}

/// Opens a full-height picker page from [_opener] on [device].
Future<void> _openSheetPage(
  WidgetTester tester,
  _Device device,
  void Function(BuildContext context) open,
) async {
  await _pump(tester, device, (_) => _opener(open));
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

// ---------------------------------------------------------------------------
// (5) Explore's tickets keep the countdown; "Loading fares".

/// The countdown line under a ticket's action.
Finder _ticketWait() => find.descendant(
  of: find.byType(SearchTicket),
  matching: find.byType(WaitLine),
);

void _exploreWaitTests() {
  group('decision 129 (5): a held Explore action keeps its countdown', () {
    for (final (device, scale) in _sizes) {
      testWidgets('${device.name} at ${_pct(scale)}: hotels, after a '
          '"Refundable only" re-search answered 429', (tester) async {
        final search =
            HotelSearchController(
                repository: FakeHotelsRepository(
                  (request) => request.refundable
                      ? Future.error(_rateLimited)
                      : Future.value(const [hotelOffer]),
                ),
                clock: _now,
              )
              ..setDestination('Toronto')
              ..chooseRange(
                checkIn: DateTime(2027, 2, 6),
                checkOut: DateTime(2027, 2, 8),
              );
        addTearDown(search.dispose);
        await search.search();
        search.toggleRefundable(true);
        await tester.runAsync(() async {});
        await _pump(
          tester,
          device,
          (_) => Scaffold(
            body: TravelScroll(
              children: [HotelSearchForm(search: search, onSent: () {})],
            ),
          ),
          scale: scale,
        );
        expect(search.filterFailure, isNotNull);
        expect(search.retry.waiting, isTrue);
        // Held, and the reason under it.
        final action = find.widgetWithText(DjlPill, hotelSearchLabel);
        expect(tester.widget<DjlPill>(action).onPressed, isNull);
        expect(_ticketWait(), findsOneWidget);
        expect(
          tester.widget<WaitLine>(_ticketWait()).message,
          'Try again in 6 seconds.',
        );
        expect(
          tester.getTopLeft(_ticketWait()).dy,
          greaterThan(tester.getTopLeft(action).dy),
        );
        // It runs: a second later it reads the next second.
        await tester.pump(const Duration(seconds: 1));
        expect(
          tester.widget<WaitLine>(_ticketWait()).message,
          'Try again in 5 seconds.',
        );
        // Denied: once the wait ends the action is live and the line goes.
        await tester.pump(const Duration(seconds: 6));
        // PM decision 134 (1): the line keeps its room, empty and silent.
        expect(tester.widget<WaitLine>(_ticketWait()).ended, isTrue);
        expect(tester.widget<DjlPill>(action).onPressed, isNotNull);
      });

      testWidgets('${device.name} at ${_pct(scale)}: flights, after a '
          '"Refundable only" re-search answered 429', (tester) async {
        final search = FlightSearchController(
          repository: FakeFlightsRepository(
            (request) => request.refundable
                ? Future.error(_rateLimited)
                : Future.value(const [flightOffer]),
          ),
          clock: _now,
        )..chooseDates(depart: DateTime(2027, 2, 7));
        addTearDown(search.dispose);
        await search.search();
        search.toggleRefundable(true);
        await tester.runAsync(() async {});
        await _pump(
          tester,
          device,
          (_) => Scaffold(
            body: TravelScroll(
              children: [FlightSearchForm(search: search, onSent: () {})],
            ),
          ),
          scale: scale,
        );
        expect(search.filterFailure, isNotNull);
        expect(search.retry.waiting, isTrue);
        final action = find.widgetWithText(DjlPill, flightSearchLabel);
        expect(tester.widget<DjlPill>(action).onPressed, isNull);
        expect(_ticketWait(), findsOneWidget);
        expect(
          tester.widget<WaitLine>(_ticketWait()).message,
          'Try again in 6 seconds.',
        );
        await tester.pump(const Duration(seconds: 7));
        // PM decision 134 (1): the line keeps its room, empty and silent.
        expect(tester.widget<WaitLine>(_ticketWait()).ended, isTrue);
      });
    }
  });

  group('decision 129 (5): the boards\' loading status', () {
    for (final device in _devices) {
      testWidgets('${device.name}: the fares board reads "Loading fares", '
          'the places board "Loading places"', (tester) async {
        final semantics = tester.ensureSemantics();
        await _pump(
          tester,
          device,
          (_) => const Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [BoardsLoading(fares: true), BoardsLoading()],
              ),
            ),
          ),
        );
        expect(find.bySemanticsLabel('Loading fares'), findsOneWidget);
        expect(find.bySemanticsLabel('Loading places'), findsOneWidget);
        semantics.dispose();
      });
    }
  });
}

// ---------------------------------------------------------------------------
// From 150% the flight dates sheet opens with its fields in view.

void _flightDatesHeaderTests() {
  group('decision 129: from 150% the flight dates sheet opens with its '
      'fields in view over the selected month', () {
    const large = <(_Device, double)>[
      (_iPhone, 1.5),
      (_iPhone, 2),
      (_iPhone, 3.1),
      (_android, 1.5),
      (_android, 2),
    ];
    for (final (device, scale) in large) {
      for (final reduced in [false, true]) {
        for (final end in FlightDateEnd.values) {
          testWidgets('${device.name} at ${_pct(scale)}, ${_motion(reduced)}, '
              'opened on ${end.name}', (tester) async {
            final search = _flights();
            await _openSheet(
              tester,
              device,
              scale,
              (context) => showFlightDatesSheet(context, search, end: end),
              reduced: reduced,
            );
            final scroll = find
                .ancestor(
                  of: find.byType(RangeCalendar).first,
                  matching: find.byType(Scrollable),
                )
                .first;
            final view = tester.getRect(scroll);
            // The fields: the two of them, or from 175% the one line.
            final fields = scale >= 1.75
                ? find.byType(RangeSummaryLine)
                : find.text('Depart');
            expect(fields.hitTestable(), findsOneWidget);
            final head = tester.getRect(fields);
            expect(head.top, greaterThanOrEqualTo(view.top - .5));
            // The selected day shows under them, and takes a tap.
            final selected = end == FlightDateEnd.depart
                ? DateTime(2027, 2, 7)
                : DateTime(2027, 2, 14);
            final day = _day(selected);
            expect(day.hitTestable(), findsOneWidget);
            expect(tester.getRect(day).top, greaterThan(head.bottom));
            expect(tester.getRect(day).bottom, lessThanOrEqualTo(view.bottom));
            // Below AX5 the month's title shows too.
            if (scale < 3) {
              expect(find.text('February 2027').hitTestable(), findsOneWidget);
            }
            // Decision 109 still holds: scrolling on, the fields leave with
            // the months.
            await tester.drag(scroll, const Offset(0, -300));
            await tester.pumpAndSettle();
            expect(fields.hitTestable(), findsNothing);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}

// ---------------------------------------------------------------------------
// (8) A stacked fare leg draws its short route rule.

FareLeg _leg(List<String> stops) => FareLeg(
  departTime: '08:10',
  departCode: 'YYZ',
  departDate: 'Sun, Feb 7',
  arriveTime: '13:05',
  arriveCode: 'BZE',
  arriveDate: 'Sun, Feb 7',
  duration: '4 h 55 min',
  stops: stops.isEmpty
      ? 'Nonstop'
      : '${stops.length} ${stops.length == 1 ? 'stop' : 'stops'} · '
            '${stops.join(', ')}',
  stopCodes: stops,
);

/// The stacked legs' route rules (found by name, so this file also runs
/// against the R7 build for the failing-first log).
Finder _rules() => find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == 'FareLegRule',
  description: 'FareLegRule',
  skipOffstage: false,
);

void _stackedLegTests() {
  group('decision 129 (8): a stacked fare leg draws a short route rule with '
      'its stop dots', () {
    for (final (device, scale) in _sizes) {
      testWidgets('${device.name} at ${_pct(scale)}: no rule side by side; '
          'stacked, the rule sits between the times with its dots', (
        tester,
      ) async {
        await _pump(
          tester,
          device,
          (_) => Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  for (final stops in const [
                    <String>[],
                    ['MIA'],
                    ['MIA', 'JFK'],
                  ])
                    FareStubCard(
                      legs: [_leg(stops)],
                      fareLine: 'Maple Air · Economy',
                      total: 'USD 412.00',
                      semanticLabel: 'Maple Air',
                    ),
                ],
              ),
            ),
          ),
          scale: scale,
        );
        final rules = _rules();
        if (scale < 1.3) {
          // Side by side the route line carries the dots.
          expect(rules, findsNothing);
          return;
        }
        expect(rules, findsNWidgets(3));
        for (final (index, stops) in const [0, 1, 2].indexed) {
          final card = find.byType(FareStubCard, skipOffstage: false).at(index);
          final rule = find.descendant(of: card, matching: _rules());
          await tester.ensureVisible(card);
          await tester.pump();
          expect((tester.widget(rule) as dynamic).stops, stops);
          // Between the two times, beside the duration and stops line.
          final departs = find.descendant(
            of: card,
            matching: find.text('08:10'),
          );
          final arrives = find.descendant(
            of: card,
            matching: find.text('13:05'),
          );
          final box = tester.getRect(rule);
          expect(box.top, greaterThanOrEqualTo(tester.getRect(departs).bottom));
          expect(box.bottom, lessThanOrEqualTo(tester.getRect(arrives).top));
          expect(box.height, greaterThanOrEqualTo(24));
          // The rule, then a halo and a dot per stop.
          var pattern = paints..line();
          for (var i = 0; i < stops; i++) {
            pattern = pattern
              ..circle(color: DjlColor.paper)
              ..circle(color: DjlColor.warning);
          }
          expect(rule, pattern);
          if (stops == 0) expect(rule, isNot(paints..circle()));
        }
        expect(tester.takeException(), isNull);
      });
    }
  });
}

// ---------------------------------------------------------------------------
// (18) The hotel skeleton's status is read at once.

void _hotelSkeletonTests() {
  group('decision 129 (18): the hotel first-search skeleton keeps its status '
      'in the semantics tree while it fades in', () {
    for (final device in _devices) {
      for (final reduced in [false, true]) {
        testWidgets('${device.name}, ${_motion(reduced)}: "Searching hotels" '
            'is read from the first frame', (tester) async {
          final semantics = tester.ensureSemantics();
          final pending = Completer<List<Offer>>();
          final search =
              HotelSearchController(
                  repository: FakeHotelsRepository((_) => pending.future),
                  clock: _now,
                )
                ..setDestination('Toronto')
                ..chooseRange(
                  checkIn: DateTime(2027, 2, 6),
                  checkOut: DateTime(2027, 2, 8),
                );
          addTearDown(search.dispose);
          unawaited(search.search());
          await _pump(
            tester,
            device,
            (_) => HotelResultsPage(search: search),
            reduced: reduced,
          );
          // Before the drawing fades in (300 ms), the status is there.
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.bySemanticsLabel('Searching hotels'), findsOneWidget);
          await tester.pump(const Duration(milliseconds: 700));
          expect(find.bySemanticsLabel('Searching hotels'), findsOneWidget);
          pending.complete(const [hotelOffer]);
          await tester.pumpAndSettle();
          expect(find.bySemanticsLabel('Searching hotels'), findsNothing);
          semantics.dispose();
        });
      }
    }
  });
}
