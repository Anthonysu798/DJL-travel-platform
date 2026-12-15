// Round R8a (PM decision 128 (1), with decisions 93, 112, 124 and 127 (1)
// still in force): every Retry-After countdown keeps its figure and its
// unit on one line ("30 seconds", "1 second", "2 minutes") at every text
// size, beside Search on the narrow forms and in every notice, not only in
// the receipt's docked notice.
//
// The countdown surfaces (every visible countdown is a WaitLine, built from
// retryWaitText through RetryGate.waitMessage):
//
// * RetryWait (lib/shared/widgets/retry_wait.dart) on the hotel, flight
//   and car search forms (under or beside Search), on hotel, flight and car
//   results (the failure notice's footer, the quiet copy under Show more,
//   the filter re-search notice of filter_refresh.dart), on the sign-in
//   sheet, on saved details (Remove, and the editor sheet), on the receipt
//   (the cancellation gate, the docked refresh notice), on My Trips (the
//   pending purchase) and in the cancellation quote sheet;
// * WaitLine itself in the checkout price stub's footnote (checkout_page)
//   and in the saved details load notice (saved_details_page).
//
// Each surface is read on the golden devices' screens (iPhone 17 Pro 402 x
// 874 pt, the Android phone 411 x 914 dp) with Geist loaded, at 100% and
// 200% on both platforms and at iOS AX5 (310%), with animations on and
// off, for a wait of 30 seconds, 1 second and 2 minutes. The WaitLine
// itself is also read across every width from 120 to 420 pt. Denied: a plain
// Text of the same sentence, in the same style at the same width, splits
// the figure from its unit where the countdown does not.
//
// A screen reader still reads the exact words: one node, the fixed label
// "Retry paused" with the countdown as its value, announced once, never on
// a tick.

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/retry_gate.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/shared/widgets/retry_wait.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/text_scan.dart';
import 'account/account_driver.dart' show confirmNative;
import 'checkout/checkout_fixtures.dart';
import 'r6_text_scan_test.dart' show scanServices;
import 'trips/trip_fixtures.dart';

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

/// 100% and 200% on both platforms, and AX5 (310%) on the iPhone.
const _sizes = <(_Device, double)>[
  (_iPhone, 1),
  (_iPhone, 2),
  (_iPhone, 3.1),
  (_android, 1),
  (_android, 2),
];

/// The waits read: their seconds and the figure and unit they show.
const _waits = <(int, String)>[
  (30, '30 seconds'),
  (1, '1 second'),
  (120, '2 minutes'),
];

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => 'animations ${reduced ? 'off' : 'on'}';

DateTime _now() => DateTime(2027, 1, 7, 9);

/// A 429 with Retry-After of [seconds].
TravelFailure _limited(int seconds) => TravelFailure.fromResponse(429, {
  'error': {'code': 'RATE_LIMITED', 'message': 'x'},
}, retryAfter: '$seconds');

/// A countdown's figure and unit, however the line binds them.
final _figureAndUnit = RegExp('(\\d+)[  ⁠]+(seconds?|minutes?)');

/// The app as these tests drive it: the production router, the app's own
/// theme and the reader's motion setting.
class _App extends StatelessWidget {
  const _App({
    required this.services,
    required this.home,
    required this.platform,
    required this.reduced,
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

/// Pumps a fresh app showing [home].
Future<void> _pumpApp(
  WidgetTester tester,
  _Device device,
  AppServices services,
  Widget home, {
  required bool reduced,
}) async {
  await tester.pumpWidget(
    _App(
      key: UniqueKey(),
      services: services,
      platform: device.platform,
      reduced: reduced,
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens [route] over a plain page.
Future<void> _push(
  WidgetTester tester,
  _Device device,
  AppServices services,
  AppRoute<Object?> route, {
  required bool reduced,
}) async {
  await _pumpApp(
    tester,
    device,
    services,
    const Scaffold(body: Center(child: Text('Under the page'))),
    reduced: reduced,
  );
  AppNavigator.push(tester.element(find.text('Under the page')), route);
  await tester.pumpAndSettle();
}

/// Scrolls the page until [finder] is built and in view, then taps it.
Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .hitTestable()
          .first,
    );
  }
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first, warnIfMissed: false);
  await tester.pumpAndSettle();
}

HotelSearchController _hotelSearch(AppServices services) =>
    HotelSearchController(repository: services.hotels, clock: _now)
      ..setDestination('Toronto')
      ..chooseRange(
        checkIn: DateTime(2027, 1, 9),
        checkOut: DateTime(2027, 1, 11),
      );

FlightSearchController _flightSearch(AppServices services) =>
    FlightSearchController(repository: services.flights, clock: _now)
      ..chooseDates(depart: DateTime(2027, 1, 10));

CarSearchController _carSearch(AppServices services) =>
    CarSearchController(repository: services.cars, clock: _now)
      ..chooseDate(pickup: true, selection: DateTime(2027, 1, 9))
      ..chooseDate(pickup: false, selection: DateTime(2027, 1, 12));

/// Opens a surface with a Retry-After wait of the given seconds running;
/// returns what to dispose once the screen is gone.
typedef _Open =
    Future<List<ChangeNotifier>> Function(
      WidgetTester tester,
      _Device device,
      int seconds,
      bool reduced,
    );

class _Surface {
  const _Surface(this.name, this.open);

  final String name;
  final _Open open;
}

final _surfaces = <_Surface>[
  _Surface('the hotel search form, the wait by Search', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(),
      hotels: FakeHotelsRepository((_) async => throw _limited(seconds)),
    );
    final search = _hotelSearch(services);
    await search.search();
    await _pumpApp(
      tester,
      device,
      services,
      Scaffold(
        body: SafeArea(
          child: HotelsPage(
            repository: services.hotels,
            clock: _now,
            controller: search,
          ),
        ),
      ),
      reduced: reduced,
    );
    return [search];
  }),
  _Surface('the flight search form, the wait under Search', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(),
      flights: FakeFlightsRepository((_) async => throw _limited(seconds)),
    );
    final search = _flightSearch(services);
    await search.search();
    await _pumpApp(
      tester,
      device,
      services,
      Scaffold(
        body: SafeArea(
          child: FlightsPage(
            repository: services.flights,
            clock: _now,
            controller: search,
          ),
        ),
      ),
      reduced: reduced,
    );
    return [search];
  }),
  _Surface('the car search form, the wait under Search', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(),
      cars: FakeCarsRepository((_) async => throw _limited(seconds)),
    );
    final search = _carSearch(services);
    await search.search();
    await _pumpApp(
      tester,
      device,
      services,
      Scaffold(
        body: SafeArea(
          child: CarsPage(
            repository: services.cars,
            clock: _now,
            controller: search,
          ),
        ),
      ),
      reduced: reduced,
    );
    return [search];
  }),
  _Surface('hotel results, the failure notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(),
      hotels: FakeHotelsRepository((_) async => throw _limited(seconds)),
    );
    final search = _hotelSearch(services);
    await search.search();
    await _push(
      tester,
      device,
      services,
      HotelResultsRoute(search),
      reduced: reduced,
    );
    return [search];
  }),
  _Surface('flight results, the failure notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(),
      flights: FakeFlightsRepository((_) async => throw _limited(seconds)),
    );
    final search = _flightSearch(services);
    await search.search();
    await _push(
      tester,
      device,
      services,
      FlightResultsRoute(search),
      reduced: reduced,
    );
    return [search];
  }),
  _Surface('car results, the failure notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(),
      cars: FakeCarsRepository((_) async => throw _limited(seconds)),
    );
    final search = _carSearch(services);
    await search.search();
    await _push(
      tester,
      device,
      services,
      CarResultsRoute(search),
      reduced: reduced,
    );
    return [search];
  }),
  _Surface('hotel results, the filter re-search notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    var calls = 0;
    final services = await scanServices();
    final hotels = FakeHotelsRepository((request) async {
      if (calls++ == 0) return services.hotels.search(request);
      throw _limited(seconds);
    });
    final search = HotelSearchController(repository: hotels, clock: _now)
      ..setDestination('Toronto')
      ..chooseRange(
        checkIn: DateTime(2027, 1, 9),
        checkOut: DateTime(2027, 1, 11),
      );
    await search.search();
    await _push(
      tester,
      device,
      services,
      HotelResultsRoute(search),
      reduced: reduced,
    );
    search.toggleRefundable(true);
    await tester.pumpAndSettle();
    expect(search.filterFailure, isNotNull);
    return [search];
  }),
  _Surface('saved details, the load notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(signedInAs: 'traveler_A'),
      account: FakeAccountRepository(
        onLoad: () async => throw _limited(seconds),
      ),
    );
    await _push(
      tester,
      device,
      services,
      const SavedDetailsRoute(),
      reduced: reduced,
    );
    return [];
  }),
  _Surface('saved details, Remove held', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(signedInAs: 'traveler_A'),
      account: FakeAccountRepository(
        onLoad: () async => const Account(
          saved: true,
          name: 'Sample Traveler',
          email: 'traveler@example.com',
        ),
        onRemove: () async => throw _limited(seconds),
      ),
    );
    await _push(
      tester,
      device,
      services,
      const SavedDetailsRoute(),
      reduced: reduced,
    );
    await _tapVisible(tester, find.text('Remove saved details'));
    await confirmNative(tester, 'Remove');
    await tester.pumpAndSettle();
    return [];
  }),
  _Surface('the sign-in sheet, the wait under its primary', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final transport = FakeTransport()
      ..on('POST', '/v1/session/password', (_) => throw _limited(seconds));
    final services = testServices(await testSession(transport: transport));
    await _push(
      tester,
      device,
      services,
      const SignInRoute(),
      reduced: reduced,
    );
    await tester.enterText(field('Email'), 'traveler@example.com');
    await tester.enterText(field('Password'), 'synthetic harbour lantern');
    // The primary scrolls with the form (R13): at the largest sizes it sits
    // below the fold.
    await tester.ensureVisible(find.text('Sign in with email'));
    await tester.pumpAndSettle();
    // The held primary's drain animates every second of the wait, so the
    // screen is read a moment after the refusal rather than settled.
    await tester.tap(find.text('Sign in with email'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    return [];
  }),
  _Surface('checkout, the price stub\'s footnote under the held Pay', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final transport = FakeTransport()
      ..on('POST', '/v1/bookings', (_) => throw _limited(seconds));
    final services = await scanServices(transport: transport, today: compNow);
    await _push(
      tester,
      device,
      services,
      CheckoutRoute(compStay()),
      reduced: reduced,
    );
    await _tapVisible(tester, find.byKey(const ValueKey('checkout-consent')));
    await _tapVisible(tester, find.textContaining(RegExp(r'^Pay USD')));
    return [];
  }),
  _Surface('the receipt, the docked refresh notice', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(signedInAs: 'traveler_A'),
      trips: FakeTripsRepository(onGet: (_) async => throw _limited(seconds)),
    );
    await _push(
      tester,
      device,
      services,
      ReceiptRoute(stayTrip()),
      reduced: reduced,
    );
    return [];
  }),
  _Surface('the cancellation quote sheet, Confirm held', (
    tester,
    device,
    seconds,
    reduced,
  ) async {
    final services = testServices(
      await testSession(signedInAs: 'traveler_A'),
      trips: FakeTripsRepository(
        onGet: (_) async => stayTrip(),
        onCancellationQuote: (_) async => stayQuote(),
        onCancel: (_, _) async => throw TravelFailure(
          'service_busy',
          status: 503,
          uncertain: true,
          retryAfter: Duration(seconds: seconds),
        ),
      ),
    );
    await _push(
      tester,
      device,
      services,
      ReceiptRoute(stayTrip()),
      reduced: reduced,
    );
    await _tapVisible(tester, find.text('Review cancellation'));
    await _tapVisible(tester, find.text('Confirm cancellation'));
    return [];
  }),
];

/// The paragraphs of every countdown on screen (the drawn line and, in the
/// docked notice, the hidden room it keeps).
List<RenderParagraph> _countdowns() => [
  for (final element
      in find
          .descendant(
            of: find.byType(WaitLine),
            matching: find.byType(RichText),
          )
          .evaluate())
    if (element.renderObject case final RenderParagraph paragraph
        when paragraph.attached && paragraph.hasSize)
      paragraph,
];

/// Whether [paragraph] draws a countdown's figure and unit on two lines.
bool _splits(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText();
  final lineOf = drawnLineOf(paragraph);
  return _figureAndUnit
      .allMatches(text)
      .any((match) => lineOf[match.start] != lineOf[match.end - 1]);
}

/// Whether a plain Text of [message] in [style], laid out across [width] at
/// [scaler] as a Text draws it, sets its figure and unit on two lines.
bool _plainSplits(
  String message,
  TextStyle? style,
  double width,
  TextScaler scaler,
) {
  final painter = TextPainter(
    text: TextSpan(text: message, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout(maxWidth: width);
  try {
    final match = _figureAndUnit.firstMatch(message)!;
    double top(int index) => painter
        .getBoxesForSelection(
          TextSelection(baseOffset: index, extentOffset: index + 1),
        )
        .first
        .top;
    return (top(match.start) - top(match.end - 1)).abs() > 1;
  } finally {
    painter.dispose();
  }
}

/// The countdown drawn for [words] ("30 seconds"): its visible paragraph,
/// read as the exact sentence.
RenderParagraph _shown(String words) {
  final sentence = 'Try again in $words.';
  final shown = _countdowns()
      .where((paragraph) => plainText(paragraph.text.toPlainText()) == sentence)
      .where((paragraph) {
        final opacity = find
            .ancestor(
              of: find.byElementPredicate(
                (element) => element.renderObject == paragraph,
              ),
              matching: find.byType(Opacity),
            )
            .evaluate()
            .map((element) => (element.widget as Opacity).opacity);
        return opacity.every((value) => value > 0);
      })
      .toList();
  expect(shown, isNotEmpty, reason: 'no countdown "$sentence" on screen');
  return shown.first;
}

/// Scrolls the countdown into view where the page builds it lazily.
Future<void> _reveal(WidgetTester tester) async {
  final line = find.byType(WaitLine);
  if (line.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      line,
      100,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .hitTestable()
          .first,
    );
  }
  await tester.pump();
}

/// Lets the running waits end and the screen go, so no timer outlives the
/// test.
Future<void> _close(WidgetTester tester, List<ChangeNotifier> owned) async {
  await tester.pumpWidget(const SizedBox.shrink());
  for (final notifier in owned) {
    notifier.dispose();
  }
  await tester.pump(const Duration(minutes: 3));
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  _surfaceTests();
  _widthTests();
  _deniedTests();
  _readerTests();
}

// ---------------------------------------------------------------------------
// Every countdown surface, on the golden devices.
// ---------------------------------------------------------------------------

void _surfaceTests() {
  group('decision 128 (1): every countdown keeps its figure and unit '
      'together', () {
    for (final surface in _surfaces) {
      for (final (device, scale) in _sizes) {
        testWidgets('${surface.name}: ${device.name} at ${_pct(scale)}, '
            'with animations on and off, "30 seconds", "1 second" and '
            '"2 minutes" each on one line', (tester) async {
          await tester.runAsync(loadBrandFonts);
          _view(tester, device, scale);
          for (final reduced in const [false, true]) {
            for (final (seconds, words) in _waits) {
              final owned = await surface.open(
                tester,
                device,
                seconds,
                reduced,
              );
              await _reveal(tester);
              final case_ = '"$words", ${_motion(reduced)}';
              final shown = _shown(words);
              expect(_splits(shown), isFalse, reason: case_);
              // Every countdown on screen, the docked notice's kept room
              // included.
              expect(
                _countdowns()
                    .where(_splits)
                    .map(
                      (paragraph) => plainText(paragraph.text.toPlainText()),
                    ),
                isEmpty,
                reason: case_,
              );
              expect(tester.takeException(), isNull, reason: case_);
              await _close(tester, owned);
            }
          }
        }, variant: TargetPlatformVariant.only(device.platform));
      }
    }
  });
}

// ---------------------------------------------------------------------------
// The WaitLine across every width a surface could give it.
// ---------------------------------------------------------------------------

/// The widths read: every 2 pt from 120 to 420 pt. The narrowest a screen
/// gives a countdown is about 195 pt (beside the held Pay at iOS AX5);
/// below about 106 pt even "30 seconds." alone, at the smallest size it may
/// be set, is wider than its line (decision 124's single word longer than
/// its line).
final _widths = [for (var width = 120.0; width <= 420; width += 2) width];

/// Pumps one countdown line per width in [_widths], each [line] built for
/// its sentence, in a column the reader can scroll.
Future<void> _pumpWidths(
  WidgetTester tester,
  _Device device,
  double scale,
  Widget Function(String sentence) line,
  String sentence,
) async {
  await tester.pumpWidget(
    _App(
      key: UniqueKey(),
      services: testServices(await testSession()),
      platform: device.platform,
      reduced: false,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final width in _widths)
                SizedBox(
                  key: ValueKey(width),
                  width: width,
                  child: line(sentence),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void _widthTests() {
  group('decision 128 (1): a countdown line never splits its figure from '
      'its unit at any width', () {
    final lines = <String, Widget Function(String sentence)>{
      'a WaitLine (RetryWait, a notice\'s footer)': (sentence) =>
          WaitLine(sentence),
      'a quiet WaitLine (the copy beside Search)': (sentence) =>
          WaitLine(sentence, announce: false),
      'a WaitLine in a price stub\'s tone': (sentence) => WaitLineTone(
        color: DjlColor.onInkQuiet,
        child: WaitLine(sentence, color: DjlColor.onInkQuiet),
      ),
      'a docked notice\'s WaitLine (decision 127 (1))': (sentence) =>
          KeptWaitLines(child: WaitLine(sentence)),
    };
    for (final MapEntry(key: name, value: line) in lines.entries) {
      for (final (device, scale) in _sizes) {
        testWidgets('$name: ${device.name} at ${_pct(scale)}, every width '
            'from 120 to 420 pt', (tester) async {
          await tester.runAsync(loadBrandFonts);
          _view(tester, device, scale);
          for (final (seconds, words) in _waits) {
            final sentence = retryWaitText(seconds);
            expect(sentence, 'Try again in $words.');
            await _pumpWidths(tester, device, scale, line, sentence);
            final split = [
              for (final width in _widths)
                for (final paragraph
                    in find
                        .descendant(
                          of: find.byKey(ValueKey(width)),
                          matching: find.byType(RichText),
                        )
                        .evaluate()
                        .map((e) => e.renderObject! as RenderParagraph))
                  if (plainText(paragraph.text.toPlainText()) == sentence &&
                      _splits(paragraph))
                    width,
            ];
            expect(split, isEmpty, reason: '"$words" split at these widths');
          }
        }, variant: TargetPlatformVariant.only(device.platform));
      }
    }
  });
}

// ---------------------------------------------------------------------------
// Denied: a plain Text of the same sentence does split.
// ---------------------------------------------------------------------------

void _deniedTests() {
  group('decision 128 (1), denied: a plain Text of the same sentence at the '
      'same width splits its figure from its unit', () {
    for (final (device, scale) in _sizes) {
      testWidgets('${device.name} at ${_pct(scale)}: at the widths where the '
          'plain sentence splits, the WaitLine keeps each wait whole', (
        tester,
      ) async {
        await tester.runAsync(loadBrandFonts);
        _view(tester, device, scale);
        for (final (seconds, words) in _waits) {
          final sentence = retryWaitText(seconds);
          await _pumpWidths(
            tester,
            device,
            scale,
            (sentence) => WaitLine(sentence),
            sentence,
          );
          final plainSplit = <double>[];
          for (final width in _widths) {
            final paragraph = find
                .descendant(
                  of: find.byKey(ValueKey(width)),
                  matching: find.byType(RichText),
                )
                .evaluate()
                .map((e) => e.renderObject! as RenderParagraph)
                .single;
            final style = paragraph.text.style;
            if (_plainSplits(
              sentence,
              style,
              paragraph.constraints.maxWidth,
              MediaQuery.textScalerOf(
                tester.element(find.byKey(ValueKey(width))),
              ),
            )) {
              plainSplit.add(width);
              expect(
                _splits(paragraph),
                isFalse,
                reason: '"$words" at $width pt',
              );
            }
          }
          // The plain sentence does split at some of these widths, so the
          // check above is not empty.
          expect(plainSplit, isNotEmpty, reason: '"$words"');
        }
      }, variant: TargetPlatformVariant.only(device.platform));
    }

    // On the surfaces themselves: where the plain sentence would split at
    // the width the countdown is given, the countdown keeps it whole.
    // One setting per surface where it would (each surface's plain
    // sentence splits at one or more of the sizes read).
    for (final (surface, device, scale, seconds, words) in [
      // The hotel and car forms give the wait the full width under their
      // action (Explore C): it would split there only at AX5.
      (_surfaces[0], _iPhone, 3.1, 30, '30 seconds'),
      (_surfaces[1], _iPhone, 3.1, 120, '2 minutes'),
      (_surfaces[2], _iPhone, 3.1, 30, '30 seconds'),
      (_surfaces[3], _android, 2.0, 1, '1 second'),
      (_surfaces[4], _iPhone, 2.0, 120, '2 minutes'),
      (_surfaces[5], _iPhone, 2.0, 30, '30 seconds'),
      (_surfaces[6], _android, 2.0, 120, '2 minutes'),
      (_surfaces[7], _iPhone, 2.0, 1, '1 second'),
      (_surfaces[8], _iPhone, 3.1, 30, '30 seconds'),
      (_surfaces[9], _iPhone, 3.1, 120, '2 minutes'),
      (_surfaces[10], _iPhone, 3.1, 30, '30 seconds'),
      (_surfaces[11], _iPhone, 2.0, 30, '30 seconds'),
      (_surfaces[12], _iPhone, 3.1, 1, '1 second'),
    ]) {
      testWidgets('${surface.name}: ${device.name} at ${_pct(scale)}, '
          '"$words": a plain Text there splits it, the countdown does not', (
        tester,
      ) async {
        await tester.runAsync(loadBrandFonts);
        _view(tester, device, scale);
        final owned = await surface.open(tester, device, seconds, false);
        await _reveal(tester);
        final shown = _shown(words);
        final element = find
            .byType(RichText)
            .evaluate()
            .firstWhere((element) => element.renderObject == shown);
        expect(
          _plainSplits(
            'Try again in $words.',
            shown.text.style,
            shown.constraints.maxWidth,
            MediaQuery.textScalerOf(element),
          ),
          isTrue,
        );
        expect(_splits(shown), isFalse);
        await _close(tester, owned);
      }, variant: TargetPlatformVariant.only(device.platform));
    }
  });
}

// ---------------------------------------------------------------------------
// A screen reader reads the exact words, announced once.
// ---------------------------------------------------------------------------

void _readerTests() {
  group('decision 128 (1) with 112: read as the exact words, never on a '
      'tick', () {
    for (final (device, scale) in _sizes) {
      testWidgets('${device.name} at ${_pct(scale)}: one node, "Retry '
          'paused" with the countdown\'s exact words as its value, a polite '
          'live region; a tick changes only the value', (tester) async {
        final semantics = tester.ensureSemantics();
        await tester.runAsync(loadBrandFonts);
        _view(tester, device, scale);
        final owned = await _surfaces[0].open(tester, device, 30, false);
        tester.takeAnnouncements();
        final wait = find.descendant(
          of: find.byType(RetryWait),
          matching: find.bySemanticsLabel(retryPausedLabel),
        );
        expect(wait, findsOneWidget);
        final node = tester.getSemantics(wait);
        expect(node.value, 'Try again in 30 seconds.');
        expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
        // The words on screen are not separate nodes.
        expect(find.bySemanticsLabel(RegExp('Try again in')), findsNothing);
        for (var second = 1; second <= 3; second++) {
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeAnnouncements(), isEmpty, reason: 'tick $second');
          final ticked = tester.getSemantics(wait);
          expect(ticked.label, retryPausedLabel);
          expect(ticked.value, 'Try again in ${30 - second} seconds.');
        }
        await _close(tester, owned);
        semantics.dispose();
      }, variant: TargetPlatformVariant.only(device.platform));
    }
  });
}
