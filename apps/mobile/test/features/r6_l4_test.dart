// Round 6, lane L4: shell, navigation and transitions.
//
// * NF1 (finish review, high): closing a picker route runs once and always
//   finishes. A swipe on an iOS sheet that is already closing used to stop
//   its closing animation for good: the sheet stayed on screen, popped but
//   never removed, Cancel did nothing, and the next choice on it popped the
//   screen under it (a frozen sheet over black). A second tap that reached
//   the picker while it closed (Cancel twice, Cancel then a row, a row held
//   down during the close) popped the screen under it as well.
// * PM decision 122: Android root Back moves the task to the background
//   (MainActivity); the framework's own Back is unchanged.
// * PM decision 123: the iOS status bar tap scrolls the visible scroll view
//   of the current page on the first tap, a results page over Explore
//   included.
// * PM decision 125 (8): the detail page's glass Back circle and the white
//   panel's rounded corner arrive with the route instead of popping in at
//   the end of the photo flight; decision 111: text in a Hero flight uses
//   the theme's text style.
import 'dart:io';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/cars/presentation/pages/counter_picker_page.dart';
import 'package:djl_travel/features/flights/data/flights_repository.dart';
import 'package:djl_travel/features/flights/presentation/pages/airport_picker_page.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart'
    show DetailHeroChrome;
import 'package:djl_travel/ui/shell/shell.dart' show DjlSection;
import 'package:djl_travel/ui/tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/section_results.dart';
import '../goldens/harness.dart'
    show Device, Reader, applyDevice, iPhone17Pro, androidPhone;
import '../support/fakes.dart';
import '../support/finders.dart' as finders;
import '../support/fixtures.dart';

// ---------------------------------------------------------------------------
// NF1 helpers

/// Records every route the app's navigator pops.
class _PopLog extends NavigatorObserver {
  final popped = <String?>[];

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      popped.add(route.settings.name);
}

/// A picker under test: how to open it and find its parts.
class _Picker {
  const _Picker({
    required this.name,
    required this.path,
    required this.page,
    required this.route,
    required this.first,
    required this.second,
  });

  final String name;
  final String path;
  final Type page;
  final AppRoute<String> Function() route;

  /// Two choosable rows, by code.
  final String first;
  final String second;

  Finder get sheet => find.byType(page);

  Finder row(String code) => page == AirportPickerPage
      ? find.descendant(of: sheet, matching: find.text(code))
      : find.byWidgetPredicate(
          (widget) => widget is CounterRow && widget.counter.code == code,
        );

  /// The picker's list.
  Finder get list => find
      .descendant(
        of: sheet,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      )
      .first;

  /// The spoken label of the row for [code].
  Pattern rowLabel(String code) => RegExp('^$code\\b');

  /// The spoken label of iOS "Cancel" or the Android Close.
  String get cancelLabel =>
      debugDefaultTargetPlatformOverride == TargetPlatform.iOS
      ? 'Cancel'
      : 'Close';

  /// iOS "Cancel" under the grabber, the Android Close.
  Finder get cancel => find.descendant(
    of: sheet,
    matching: debugDefaultTargetPlatformOverride == TargetPlatform.iOS
        ? find.text('Cancel')
        : find.byTooltip('Close'),
  );
}

final _pickers = [
  _Picker(
    name: 'airport picker',
    path: '/flights/airports',
    page: AirportPickerPage,
    route: () => const AirportPickerRoute(
      title: AirportPickerPage.arrivalTitle,
      airports: syntheticAirports,
    ),
    first: 'YYZ',
    second: 'BZE',
  ),
  _Picker(
    name: 'counter picker',
    path: '/cars/counters',
    page: CounterPickerPage,
    route: () => const CounterPickerRoute(
      title: 'Pick-up location',
      counters: rentalLocations,
    ),
    first: 'YYZ',
    second: 'YVR',
  ),
];

/// The screen the pickers open over: a page above the app's first screen
/// (as the ticket sheet over results is), with another control to prove the
/// app still answers once a picker has closed.
class _Middle extends StatefulWidget {
  const _Middle({required this.picker, required this.results});

  final _Picker picker;
  final List<String?> results;

  @override
  State<_Middle> createState() => _MiddleState();
}

class _MiddleState extends State<_Middle> {
  int _taps = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: () async {
              final chosen = await AppNavigator.push(
                context,
                widget.picker.route(),
              );
              widget.results.add(chosen);
            },
            child: const Text('Open picker'),
          ),
          TextButton(
            onPressed: () => setState(() => _taps++),
            child: Text('Other control $_taps'),
          ),
        ],
      ),
    ),
  );
}

class _PickerHarness {
  _PickerHarness(this.picker);

  final _Picker picker;
  final log = _PopLog();
  final results = <String?>[];
}

Device get _device => debugDefaultTargetPlatformOverride == TargetPlatform.iOS
    ? iPhone17Pro
    : androidPhone;

Future<_PickerHarness> _openPicker(
  WidgetTester tester,
  _Picker picker, {
  double textScale = 1,
}) async {
  applyDevice(tester, _device, Reader(textScale: textScale));
  tester.view.physicalSize = _device.physical;
  final harness = _PickerHarness(picker);
  final services = testServices(await testSession());
  await tester.pumpWidget(
    AppScope(
      services: services,
      child: MaterialApp(
        theme: travelAppTheme(),
        navigatorObservers: [harness.log],
        onGenerateRoute: AppRouter.onGenerateRoute,
        onUnknownRoute: AppRouter.onUnknownRoute,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(name: '/middle'),
                    builder: (_) =>
                        _Middle(picker: picker, results: harness.results),
                  ),
                ),
                child: const Text('Next'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Open picker'));
  await tester.pumpAndSettle();
  expect(picker.sheet, findsOneWidget);
  return harness;
}

/// After the scenario: no exception, the picker closed exactly once with
/// [result], the page under it kept, and the app answers the next tap.
Future<void> _expectClosedOnce(
  WidgetTester tester,
  _PickerHarness harness,
  String? result,
) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(harness.picker.sheet, findsNothing, reason: 'the picker has gone');
  expect(harness.log.popped, [harness.picker.path], reason: 'exactly one pop');
  expect(harness.results, [result], reason: 'one result, the right one');
  expect(find.byType(_Middle), findsOneWidget, reason: 'the page under it');
  await tester.tap(find.text('Other control 0'));
  await tester.pump();
  expect(find.text('Other control 1'), findsOneWidget);
}

/// Activates the control whose spoken label matches [label], as a screen
/// reader does: at once, with no frame first. With [stale] the control may
/// already have left the semantics tree's next frame, and nothing is
/// activated when it is gone.
void _activate(Pattern label, {bool stale = false}) {
  bool matches(String text) =>
      label is RegExp ? label.hasMatch(text) : text == label;
  final nodes = find.semantics
      .byPredicate((node) => matches(node.label) || matches(node.tooltip))
      .evaluate();
  if (stale && nodes.isEmpty) return;
  final node = nodes.first;
  node.owner!.performAction(node.id, SemanticsAction.tap);
}

final _bothPlatforms = TargetPlatformVariant(const {
  TargetPlatform.iOS,
  TargetPlatform.android,
});

// ---------------------------------------------------------------------------
// App helpers

/// The whole app on a golden device at [textScale], with the reader's
/// [reduceMotion] (iOS Reduce Motion: MediaQuery.disableAnimations through
/// the app's motion scope).
Future<AppServices> _launchApp(
  WidgetTester tester, {
  Device? device,
  double textScale = 1,
  bool reduceMotion = false,
  String? signedInAs,
  List<Offer>? stays,
  List<Trip>? trips,
}) async {
  final on = device ?? _device;
  applyDevice(tester, on, Reader(textScale: textScale));
  tester.view.physicalSize = on.physical;
  if (reduceMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
  }
  final services = testServices(
    await testSession(signedInAs: signedInAs),
    hotels: stays == null
        ? null
        : FakeHotelsRepository((_) => Future.value(stays)),
    trips: trips == null
        ? null
        : FakeTripsRepository(
            onList: (_) =>
                Future.value(TripPage(items: trips, nextCursor: null)),
          ),
  );
  await tester.pumpWidget(TravelApp(services: services));
  await tester.pumpAndSettle();
  return services;
}

/// Eight stays, so the results list scrolls at every text size.
final _manyStays = [
  hotelOffer,
  for (var i = 1; i < 8; i++)
    hotelOfferWith(id: 'synthetic-stay-$i', title: 'Synthetic Stay $i'),
];

/// The vertical scroll position of the page [page] builds (its outermost
/// vertical scrollable).
ScrollPosition _scrollOf(WidgetTester tester, Type page) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(page, skipOffstage: false),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
              skipOffstage: false,
            ),
            skipOffstage: false,
          )
          .first,
    )
    .position;

/// The iOS status bar tap as the engine delivers it: one touch down and up
/// at the top left corner of the screen (FlutterViewController's
/// scrollViewShouldScrollToTop:), then the scroll it starts.
Future<void> _tapStatusBar(WidgetTester tester) async {
  final touch = await tester.startGesture(
    Offset.zero,
    kind: PointerDeviceKind.touch,
  );
  await touch.up();
  await tester.pumpAndSettle();
}

/// The opacity an element is painted at: the product of every opacity
/// above it.
double _paintedOpacity(Element element) {
  var opacity = 1.0;
  element.visitAncestorElements((ancestor) {
    final box = ancestor.renderObject;
    if (ancestor is RenderObjectElement) {
      if (box is RenderOpacity) opacity *= box.opacity;
      if (box is RenderAnimatedOpacity) opacity *= box.opacity.value;
    }
    return true;
  });
  return opacity;
}

/// Whether [element] is drawn in a Hero flight (the navigator's overlay,
/// outside every route) rather than on a page.
bool _inFlight(Element element) => ModalRoute.of(element) == null;

/// Hotel results for Belize.
Future<void> _toHotelResults(WidgetTester tester) async {
  await openSectionStays(tester);
  expect(find.byType(HotelResultsPage), findsOneWidget);
}

/// Hotel results for Belize with the first stay's card ready to open.
Future<Finder> _toHotelCard(WidgetTester tester) async {
  await _toHotelResults(tester);
  final card = find.text(hotelOffer.title).first;
  await tester.ensureVisible(card);
  await tester.pumpAndSettle();
  return card;
}

/// The detail route while it is pushed (it is offstage in its first frame).
ModalRoute<dynamic> _detailRoute(WidgetTester tester) => ModalRoute.of(
  tester.element(find.text('Hotel details', skipOffstage: false)),
)!;

void main() {
  // -------------------------------------------------------------------------
  group('NF1: a picker closes once and always finishes closing', () {
    for (final picker in _pickers) {
      // A screen reader's activation reaches the control at once, with no
      // frame (and so no closing animation) in between: a double tap with
      // VoiceOver or TalkBack, or Switch Control, at large text where a
      // frame takes longest.
      testWidgets('${picker.name}: Cancel activated twice before the next '
          'frame closes it once and keeps the page under it', (tester) async {
        final semantics = tester.ensureSemantics();
        final harness = await _openPicker(tester, picker);
        _activate(picker.cancelLabel);
        // The first Cancel has popped the picker (its future has run), and
        // the second arrives before the frame that would hide it.
        await tester.idle();
        _activate(picker.cancelLabel);
        await _expectClosedOnce(tester, harness, null);
        semantics.dispose();
      }, variant: _bothPlatforms);

      testWidgets('${picker.name}: Cancel then a row, before the next frame, '
          'closes it with nothing', (tester) async {
        final semantics = tester.ensureSemantics();
        final harness = await _openPicker(tester, picker);
        _activate(picker.cancelLabel);
        _activate(picker.rowLabel(picker.first));
        await _expectClosedOnce(tester, harness, null);
        semantics.dispose();
      }, variant: _bothPlatforms);

      testWidgets('${picker.name}: a row chosen while another closes it '
          'changes nothing', (tester) async {
        final semantics = tester.ensureSemantics();
        final harness = await _openPicker(tester, picker);
        _activate(picker.rowLabel(picker.first));
        _activate(picker.rowLabel(picker.second));
        await tester.pump(const Duration(milliseconds: 16));
        _activate(picker.cancelLabel, stale: true);
        await _expectClosedOnce(tester, harness, picker.first);
        semantics.dispose();
      }, variant: _bothPlatforms);

      testWidgets('${picker.name}: the text size changing while it is open and '
          'while it closes, with a second choice in the closing frame', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final harness = await _openPicker(tester, picker);
        tester.platformDispatcher.textScaleFactorTestValue = 3.1;
        await tester.pumpAndSettle();
        expect(picker.sheet, findsOneWidget);
        await tester.scrollUntilVisible(
          picker.row(picker.second),
          120,
          scrollable: picker.list,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _activate(picker.rowLabel(picker.first));
        // The reader changes the text size as it closes, and chooses again.
        tester.platformDispatcher.textScaleFactorTestValue = 1.94;
        _activate(picker.rowLabel(picker.second));
        await tester.pump(const Duration(milliseconds: 60));
        tester.platformDispatcher.textScaleFactorTestValue = 1;
        await tester.pump(const Duration(milliseconds: 60));
        await _expectClosedOnce(tester, harness, picker.first);
        semantics.dispose();
      }, variant: _bothPlatforms);

      testWidgets('${picker.name}: a swipe on the closing iOS sheet never '
          'leaves it on screen', (tester) async {
        final harness = await _openPicker(tester, picker);
        await tester.tap(picker.cancel);
        await tester.pump(const Duration(milliseconds: 80));
        // The finger lands on the closing sheet and moves up, as a reader
        // reaching for the list would.
        final finger = await tester.startGesture(const Offset(200, 500));
        for (var i = 0; i < 30; i++) {
          await finger.moveBy(const Offset(0, -20));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await finger.up();
        await _expectClosedOnce(tester, harness, null);
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

      testWidgets('${picker.name}: a swipe already under way when the app '
          'closes it lets it finish closing', (tester) async {
        final harness = await _openPicker(tester, picker);
        // A drag on the sheet under its grabber; while it holds the sheet
        // the app closes the picker (as a session that ends closes every
        // screen), and the finger moves on before it lifts.
        final drag = await tester.startGesture(
          tester.getTopLeft(picker.sheet) + const Offset(200, 12),
        );
        for (var i = 0; i < 4; i++) {
          await drag.moveBy(const Offset(0, 12));
          await tester.pump(const Duration(milliseconds: 16));
        }
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        for (var i = 0; i < 4; i++) {
          await drag.moveBy(const Offset(0, -12));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await drag.up();
        await _expectClosedOnce(tester, harness, null);
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
    }

    testWidgets('in the app: a swipe on the closing departure picker leaves '
        'Explore answering, and the next picker opens and closes', (
      tester,
    ) async {
      applyDevice(tester, iPhone17Pro, const Reader());
      tester.view.physicalSize = iPhone17Pro.physical;
      final services = testServices(await testSession());
      await tester.pumpWidget(TravelApp(services: services));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Flights').first);
      await tester.pumpAndSettle();
      final from = finders.cell('From');
      await tester.ensureVisible(from);
      await tester.pumpAndSettle();
      await tester.tap(from);
      await tester.pumpAndSettle();
      expect(find.byType(AirportPickerPage), findsOneWidget);
      final home = ModalRoute.of(tester.element(find.byType(HomeShell)))!;
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 80));
      final finger = await tester.startGesture(const Offset(200, 500));
      for (var i = 0; i < 30; i++) {
        await finger.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await finger.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AirportPickerPage), findsNothing);
      expect(home.isCurrent, isTrue, reason: 'Explore is the screen on top');
      // The app answers: the picker opens again and a choice lands.
      await tester.tap(from);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AirportPickerPage),
          matching: find.text('JFK'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AirportPickerPage), findsNothing);
      expect(home.isActive, isTrue);
      expect(finders.cell('JFK'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
  // -------------------------------------------------------------------------
  group('122: Android root Back moves the task to the background', () {
    test('MainActivity backgrounds the task on both paths Back reaches the '
        'root by, and the manifest keeps the predictive Back opt-in', () {
      final activity = File(
        'android/app/src/main/kotlin/com/djltravel/djl_travel/MainActivity.kt',
      ).readAsStringSync();
      String body(String signature) {
        final start = activity.indexOf(signature);
        expect(start, isNonNegative, reason: signature);
        final open = activity.indexOf('{', start);
        var depth = 0;
        for (var i = open; i < activity.length; i++) {
          if (activity[i] == '{') depth++;
          if (activity[i] == '}' && --depth == 0) {
            return activity.substring(open, i + 1);
          }
        }
        fail('unbalanced $signature');
      }

      // A FlutterFragmentActivity, as the Stripe Android SDK requires
      // (flutter_stripe). It has no popSystemNavigator: Flutter's Back with
      // nothing left to close (SystemNavigator.pop) reaches the activity's
      // default Back, which ends in the same finish request as the system's.
      expect(
        activity,
        contains('class MainActivity : FlutterFragmentActivity()'),
      );
      expect(activity, isNot(contains('popSystemNavigator(): Boolean {')));
      // The system's own Back at the task root (its back-to-home preview),
      // and Flutter's: the finish it requests moves the task back instead.
      final finish = body('override fun finishAfterTransition()');
      expect(finish, contains('isTaskRoot'));
      expect(finish, contains('moveTaskToBack(true)'));
      expect(activity, isNot(contains('override fun onBackPressed')));
      expect(activity, isNot(contains('OnBackInvokedCallback')));

      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      expect(manifest, contains('android:enableOnBackInvokedCallback="true"'));
      expect(manifest, contains('android.intent.category.LAUNCHER'));
      for (final finishes in [
        'noHistory',
        'finishOnTaskLaunch',
        'clearTaskOnLaunch',
        'excludeFromRecents',
      ]) {
        expect(manifest, isNot(contains(finishes)), reason: finishes);
      }
    });

    /// Records what the framework asks of the platform.
    List<MethodCall> recordPlatform(WidgetTester tester) {
      // The app is in the foreground, so the framework tells the platform
      // whether it handles Back.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return calls;
    }

    /// The system Back as FlutterActivity hands it to the framework.
    Future<void> systemBack(WidgetTester tester) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/navigation',
        const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute')),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    int leaves(List<MethodCall> calls) =>
        calls.where((call) => call.method == 'SystemNavigator.pop').length;

    bool? handlesBack(List<MethodCall> calls) =>
        calls
                .lastWhere(
                  (call) =>
                      call.method == 'SystemNavigator.setFrameworkHandlesBack',
                  orElse: () => const MethodCall('none'),
                )
                .arguments
            as bool?;

    testWidgets('at each root tab the framework leaves Back to the system '
        '(its back-to-home preview), and Back that reaches the framework '
        'asks the platform to leave once, keeping the tab and its state', (
      tester,
    ) async {
      final calls = recordPlatform(tester);
      await _launchApp(tester, signedInAs: 'traveler_A');
      await tester.tap(find.text('Flights').first);
      await tester.pumpAndSettle();
      for (final section in DjlSection.values) {
        await tester.tap(finders.tab(section.label));
        await tester.pumpAndSettle();
        expect(handlesBack(calls), isFalse, reason: section.label);
        final before = leaves(calls);
        await systemBack(tester);
        expect(leaves(calls) - before, 1, reason: section.label);
        expect(find.byType(HomeShell), findsOneWidget);
      }
      // Nothing was closed or reset in the app.
      await tester.tap(finders.tab(DjlSection.home.label));
      await tester.pumpAndSettle();
      expect(find.text('Search flights'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('Back inside the app is unchanged: results on Explore close '
        'first and the platform is never asked to leave', (tester) async {
      final calls = recordPlatform(tester);
      await _launchApp(tester, stays: _manyStays);
      await _toHotelResults(tester);
      expect(handlesBack(calls), isTrue);
      await systemBack(tester);
      expect(find.byType(HotelResultsPage), findsNothing);
      expect(leaves(calls), 0);
      expect(handlesBack(calls), isFalse);
      await systemBack(tester);
      expect(leaves(calls), 1);
      expect(find.byKey(const ValueKey('guide-search')), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
    testWidgets('with Explore keeping its results, Back at My Trips leaves '
        'the app (decision 116 (5)) and the results are still there after', (
      tester,
    ) async {
      final calls = recordPlatform(tester);
      await _launchApp(tester, stays: _manyStays);
      await _toHotelResults(tester);
      await tester.tap(finders.tab('My Trips'));
      await tester.pumpAndSettle();
      expect(handlesBack(calls), isFalse, reason: 'the system previews');
      await systemBack(tester);
      expect(leaves(calls), 1);
      await tester.tap(finders.tab('Explore'));
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });

  // -------------------------------------------------------------------------
  group('123: the iOS status bar tap scrolls the page shown on the first '
      'tap', () {
    test('every accessibility mirror of a scroll view hands the tap to the '
        'engine, so UIKit never scrolls a mirror instead of Flutter', () {
      final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
      expect(
        delegate,
        contains('NSClassFromString("FlutterSemanticsScrollView")'),
      );
      expect(
        delegate,
        contains(
          '#selector(UIScrollViewDelegate.scrollViewShouldScrollToTop(_:))',
        ),
      );
      expect(delegate, contains('class_addMethod('));
      expect(delegate, contains('as? FlutterViewController'));
      final launch = delegate.indexOf('didFinishLaunchingWithOptions');
      expect(launch, isNonNegative);
      expect(
        delegate.indexOf('StatusBarTap.reachFlutterFromEveryScrollView()'),
        greaterThan(launch),
      );
    });

    for (final scale in [1.0, 3.1]) {
      testWidgets(
        'Explore at ${scale * 100 ~/ 1}%',
        (tester) async {
          await _launchApp(tester, device: iPhone17Pro, textScale: scale);
          await tester.tap(finders.tab('Explore'));
          await tester.pumpAndSettle();
          final explore = _scrollOf(tester, ExplorePage);
          expect(explore.maxScrollExtent, greaterThan(30));
          await tester.drag(find.byType(ExplorePage), const Offset(0, -400));
          await tester.pumpAndSettle();
          expect(explore.pixels, greaterThan(0));
          await _tapStatusBar(tester);
          expect(explore.pixels, 0);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      );

      testWidgets(
        'My Trips at ${scale * 100 ~/ 1}%',
        (tester) async {
          await _launchApp(
            tester,
            device: iPhone17Pro,
            textScale: scale,
            signedInAs: 'traveler_A',
            trips: [for (var i = 0; i < 8; i++) trip(id: 'synthetic-trip-$i')],
          );
          await tester.tap(finders.tab('My Trips'));
          await tester.pumpAndSettle();
          final trips = _scrollOf(tester, TripsPage);
          expect(trips.maxScrollExtent, greaterThan(200));
          await tester.drag(find.byType(TripsPage), const Offset(0, -400));
          await tester.pumpAndSettle();
          expect(trips.pixels, greaterThan(0));
          await _tapStatusBar(tester);
          expect(trips.pixels, 0);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      );

      testWidgets(
        'Account at ${scale * 100 ~/ 1}%',
        (tester) async {
          await _launchApp(
            tester,
            device: iPhone17Pro,
            textScale: scale,
            signedInAs: 'traveler_A',
          );
          await tester.tap(finders.tab('Profile'));
          await tester.pumpAndSettle();
          final account = _scrollOf(tester, AccountPage);
          if (account.maxScrollExtent == 0) {
            // Signed in at 100% the page fits the screen: nothing to scroll,
            // and the tap leaves it at its top.
            expect(scale, 1.0);
            await _tapStatusBar(tester);
            expect(account.pixels, 0);
            return;
          }
          await tester.drag(find.byType(AccountPage), const Offset(0, -400));
          await tester.pumpAndSettle();
          expect(account.pixels, greaterThan(0));
          await _tapStatusBar(tester);
          expect(account.pixels, 0);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      );

      testWidgets('results over Explore at ${scale * 100 ~/ 1}%: their own '
          'list scrolls, Explore under them keeps its place', (tester) async {
        await _launchApp(
          tester,
          device: iPhone17Pro,
          textScale: scale,
          stays: _manyStays,
        );
        await _toHotelResults(tester);
        final explore = _scrollOf(tester, ExplorePage);
        final kept = explore.pixels;
        final results = _scrollOf(tester, HotelResultsPage);
        expect(results.maxScrollExtent, greaterThan(200));
        results.jumpTo(results.maxScrollExtent / 2);
        await tester.pumpAndSettle();
        expect(results.pixels, greaterThan(0));
        await _tapStatusBar(tester);
        expect(results.pixels, 0, reason: 'the first tap scrolls the results');
        expect(explore.pixels, kept, reason: 'Explore under them stays put');
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
    }
  });

  // -------------------------------------------------------------------------
  group('125 (8): the detail chrome arrives with the route', () {
    for (final reduced in [false, true]) {
      testWidgets(
        'the glass Back, the scrim and the sheet edge ride in with '
        'the photograph${reduced ? ' under reduced motion' : ''}',
        (tester) async {
          await _launchApp(tester, reduceMotion: reduced);
          final card = await _toHotelCard(tester);
          await tester.tap(card);
          await tester.pump();
          final route = _detailRoute(tester);
          if (reduced) {
            expect(
              MediaQuery.disableAnimationsOf(
                tester.element(find.byType(HomeShell)),
              ),
              isTrue,
            );
          }
          var midFlight = false;
          Rect? lastCarried;
          // Frame by frame until the route has arrived.
          for (var frame = 0; frame < 120; frame++) {
            final arriving = route.animation!.status.isAnimating;
            final backs = find
                .byTooltip('Back')
                .evaluate()
                .where(
                  (back) => _inFlight(back) || ModalRoute.of(back) == route,
                );
            final carried = backs.where(_inFlight).toList();
            final own = backs.where((back) => !_inFlight(back)).toList();
            final progress = route.animation!.value;
            if (arriving && progress > 0) {
              // While it flies, the photograph carries a Back, and the
              // page's own hands over to it: one Back in all, never doubled
              // and never missing.
              expect(carried, hasLength(1), reason: 'frame $frame');
              expect(own, hasLength(1), reason: 'frame $frame');
              final opacity = _paintedOpacity(carried.single);
              final carriedFade = tester
                  .widget<FadeTransition>(
                    find
                        .ancestor(
                          of: find.byWidget(carried.single.widget),
                          matching: find.byType(FadeTransition),
                        )
                        .first,
                  )
                  .opacity
                  .value;
              // PM decision 129 (15): on iOS the page's own Back, sliding
              // in under the photograph, stays hidden for the whole flight,
              // and the carried one holds the page's place, fading in early
              // (test/features/r8b_n_test.dart). Android is unchanged.
              final ios =
                  debugDefaultTargetPlatformOverride == TargetPlatform.iOS;
              if (ios) {
                expect(
                  DetailHeroChrome.shownOn(route).value,
                  0,
                  reason: 'frame $frame',
                );
              } else {
                expect(
                  carriedFade + DetailHeroChrome.shownOn(route).value,
                  closeTo(1, .001),
                  reason: 'frame $frame',
                );
              }
              if (progress >= .6) {
                expect(opacity, greaterThan(0), reason: 'frame $frame');
              }
              if (opacity > 0 && opacity < 1) {
                midFlight = true;
              }
              if (ios ? progress >= .4 : opacity > 0 && opacity < 1) {
                // The sheet's edge rides with it, at the same opacity (on
                // iOS it rides with the photograph, fading in later than
                // the held Back: over the last 60% of the flight).
                final edges = find.byWidgetPredicate(
                  (widget) =>
                      widget is DecoratedBox &&
                      widget.decoration is BoxDecoration &&
                      (widget.decoration as BoxDecoration).color ==
                          DjlColor.paper &&
                      (widget.decoration as BoxDecoration).borderRadius ==
                          const BorderRadius.vertical(
                            top: Radius.circular(DjlRadius.document),
                          ),
                );
                final carriedEdge = edges.evaluate().where(_inFlight).toList();
                expect(carriedEdge, hasLength(1), reason: 'frame $frame');
                if (ios) {
                  expect(
                    _paintedOpacity(carriedEdge.single),
                    closeTo(
                      const Interval(
                        .4,
                        1,
                        curve: DjlMotion.ease,
                      ).transform(progress),
                      .001,
                    ),
                    reason: 'frame $frame',
                  );
                } else {
                  expect(
                    _paintedOpacity(carriedEdge.single),
                    closeTo(opacity, .001),
                  );
                }
              }
              lastCarried = tester.getRect(
                find.byWidget(carried.single.widget),
              );
            } else if (!arriving) {
              break;
            }
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(midFlight, isTrue, reason: 'it fades in with the route');
          await tester.pumpAndSettle();
          // Landed: the page's own Back, at full opacity, where the carried
          // one ended.
          final own = find
              .byTooltip('Back')
              .evaluate()
              .where((back) => ModalRoute.of(back) == route);
          expect(own, hasLength(1));
          expect(_paintedOpacity(own.single), 1);
          expect(find.byTooltip('Back').evaluate().where(_inFlight), isEmpty);
          final landed = tester.getRect(find.byWidget(own.single.widget));
          expect(lastCarried, isNotNull);
          expect((lastCarried!.center - landed.center).distance, lessThan(4));
        },
        variant: reduced
            ? TargetPlatformVariant.only(TargetPlatform.iOS)
            : _bothPlatforms,
      );
    }
  });

  // -------------------------------------------------------------------------
  group('111 / 125 (8): text in a Hero flight uses the theme style', () {
    for (final reduced in [false, true]) {
      testWidgets(
        'the photo placeholder in flight${reduced ? ' (held and '
                  'crossfading under reduced motion)' : ''}',
        (tester) async {
          await _launchApp(tester, reduceMotion: reduced);
          final card = await _toHotelCard(tester);
          await tester.tap(card);
          await tester.pump();
          final route = _detailRoute(tester);
          var checked = 0;
          for (var frame = 0; frame < 60; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
            if (!route.animation!.status.isAnimating) break;
            final flying = find
                .byType(RichText)
                .evaluate()
                .where(_inFlight)
                .toList();
            for (final text in flying) {
              final paragraph = text.renderObject! as RenderParagraph;
              final style = paragraph.text.style!;
              final words = paragraph.text.toPlainText();
              expect(
                style.decoration,
                anyOf(isNull, TextDecoration.none),
                reason: '"$words" frame $frame',
              );
              expect(
                style.debugLabel,
                isNot(contains('fallback style')),
                reason: '"$words" frame $frame',
              );
              expect(
                style.debugLabel,
                contains('bodyMedium'),
                reason: '"$words" takes the theme\'s style',
              );
              checked++;
            }
          }
          expect(checked, greaterThan(0), reason: 'the placeholder flew');
          await tester.pumpAndSettle();
        },
        variant: reduced
            ? TargetPlatformVariant.only(TargetPlatform.iOS)
            : _bothPlatforms,
      );
    }
  });
}
