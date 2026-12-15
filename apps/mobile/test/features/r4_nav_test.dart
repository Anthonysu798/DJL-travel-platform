// Round 4 navigation and motion fixes (PM decisions 102, 104, 105 and
// 111; finish review F1, F2 and F17; motion review MF1, MF2, MF6 and MF7).
//
// * Back history (F1, MF1, decision 105): hotel, fare and vehicle detail sit
//   above their results. The Android predictive Back preview and commit,
//   its cancel, the system Back, the iOS back control and the iOS edge
//   swipe all return to the results with the opened card in view, and
//   Explore's own stack never takes Back while something covers it or
//   another section is shown.
// * Reduce Motion (F2, MF2, decision 104): read from MediaQuery or from the
//   platform's accessibility features on both platforms; iOS pushes fade in
//   place, the shared photo never flies, and the vertical-switch pill, the
//   tab capsule and the chip check change instantly.
// * Sheets (MF6, F17 Android, decision 105): the predictive Back previews a
//   modal sheet (scale toward 0.9, small drop), springs back on cancel and
//   dismisses on commit; no scale under reduced motion.
// * Status bar (F17 iOS, decision 111): tapping it scrolls the shown root
//   page to the top.
// * Landing (MF7): the category pill rides in with the photograph.
// * Recents hook (decision 102): AppNavigator.open reports when a pushed
//   page has finished arriving.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/account/presentation/pages/travel_support_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/cupertino.dart' show CupertinoRouteTransitionMixin;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/section_results.dart';
import '../support/drivers/flight_search_driver.dart';
import '../support/drivers/hotel_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

// ---------------------------------------------------------------------------
// Helpers

/// Sends one Android predictive Back event, as the engine does.
Future<void> _gesture(
  WidgetTester tester,
  String method, [
  Map<String, Object?>? arguments,
]) async {
  final message = const StandardMethodCodec().encodeMethodCall(
    MethodCall(method, arguments),
  );
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/backgesture',
    message,
    (_) {},
  );
}

Future<void> _startBack(WidgetTester tester, {bool button = false}) =>
    _gesture(tester, 'startBackGesture', {
      'touchOffset': button ? null : [5.0, 400.0],
      'progress': 0.0,
      'swipeEdge': 0,
    });

Future<void> _dragBack(WidgetTester tester, double progress) =>
    _gesture(tester, 'updateBackGestureProgress', {
      'touchOffset': [5.0 + 300 * progress, 400.0],
      'progress': progress,
      'swipeEdge': 0,
    });

Future<void> _commitBack(WidgetTester tester) =>
    _gesture(tester, 'commitBackGesture');

Future<void> _cancelBack(WidgetTester tester) =>
    _gesture(tester, 'cancelBackGesture');

/// A phone in portrait.
void _phone(WidgetTester tester, {Size size = const Size(412, 915)}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

/// The whole app on a phone.
Future<void> _launch(
  WidgetTester tester, {
  Size size = const Size(412, 915),
  String? signedInAs,
  List<Offer>? stays,
}) async {
  _phone(tester, size: size);
  final services = testServices(
    await testSession(signedInAs: signedInAs),
    hotels: stays == null
        ? null
        : FakeHotelsRepository((_) => Future.value(stays)),
  );
  await tester.pumpWidget(TravelApp(services: services));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// One kind of detail and the results it opens from.
class _Kind {
  const _Kind({
    required this.name,
    required this.results,
    required this.title,
    required this.card,
    required this.ticket,
    required this.search,
  });

  final String name;
  final Type results;

  /// The detail's landmark ("Hotel details").
  final String title;

  /// The result card's offer title.
  final String card;

  /// The ticket's landmark on Explore ("Find a stay").
  final String ticket;
  final Future<void> Function(WidgetTester tester) search;

  /// Searches and opens the first result's detail.
  Future<void> openDetail(WidgetTester tester) async {
    await search(tester);
    expect(find.byType(results), findsOneWidget);
    await _tap(tester, resultCard(card));
    expect(find.text(title), findsOneWidget);
  }
}

final _kinds = [
  _Kind(
    name: 'hotel detail',
    results: HotelResultsPage,
    title: 'Hotel details',
    card: hotelOffer.title,
    ticket: 'Search hotels',
    search: (tester) async {
      await hotelSearch.enterDestination(tester, 'Belize');
      await hotelSearch.search(tester);
    },
  ),
  _Kind(
    name: 'fare detail',
    results: FlightResultsPage,
    title: 'Fare details',
    card: flightOffer.title,
    ticket: 'Search flights',
    search: (tester) async {
      await _tap(tester, vertical('Flights'));
      await _tap(tester, find.text('Search flights'));
    },
  ),
  _Kind(
    name: 'vehicle detail',
    results: CarResultsPage,
    title: 'Rental details',
    card: carOffer.title,
    ticket: 'Search cars',
    search: (tester) async {
      await _tap(tester, vertical('Cars'));
      await _tap(tester, find.text('Search cars'));
    },
  ),
];

/// The results are the page shown, with [kind]'s opened card on screen.
void _expectOnResults(WidgetTester tester, _Kind kind, Size screen) {
  expect(find.text(kind.title), findsNothing);
  expect(find.byType(kind.results), findsOneWidget);
  expect(find.text(kind.ticket), findsNothing);
  final card = tester.getRect(resultCard(kind.card));
  expect(card.top, lessThan(screen.height));
  expect(card.bottom, greaterThan(0));
}

/// Pushes [route] from a button on [platform] with the app's transitions.
Future<void> _pushHost(
  WidgetTester tester, {
  required TargetPlatform platform,
  required Route<void> route,
  bool reduceThroughMediaQuery = false,
}) async {
  _phone(tester, size: const Size(402, 874));
  await tester.pumpWidget(
    MaterialApp(
      theme: travelAppTheme(platform: platform),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(disableAnimations: reduceThroughMediaQuery),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(route),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pump();
}

const _page = ValueKey('pushed-page');

MaterialPageRoute<void> _pageRoute() => MaterialPageRoute<void>(
  builder: (_) => const Scaffold(body: SizedBox.expand(key: _page)),
);

/// The opacity of the nearest fade over the pushed page, or null.
double? _pageOpacity(WidgetTester tester) {
  final fades = find.ancestor(
    of: find.byKey(_page),
    matching: find.byType(FadeTransition),
  );
  if (fades.evaluate().isEmpty) return null;
  return tester.widget<FadeTransition>(fades.first).opacity.value;
}

/// The two ways a reader asks for reduced motion (PM decision 104).
enum _Source { mediaQuery, platform }

/// Applies [source]'s reduce-motion setting for this test.
void _reduce(WidgetTester tester, _Source source) {
  if (source == _Source.platform) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
}

void main() {
  // -------------------------------------------------------------------------
  group('F1 and MF1: detail sits above its results in Back history', () {
    for (final kind in _kinds) {
      testWidgets('Android: the predictive Back preview shows ${kind.name}\'s '
          'results under it, and the commit lands on them with the card in '
          'view', (tester) async {
        await _launch(tester);
        await kind.openDetail(tester);

        await _startBack(tester);
        await tester.pump();
        await _dragBack(tester, .35);
        await tester.pump();
        // Mid-gesture the preview reveals the results, never Explore.
        expect(find.text(kind.title), findsOneWidget);
        expect(find.byType(kind.results), findsOneWidget);
        expect(find.text(kind.ticket), findsNothing);
        await _dragBack(tester, .7);
        await tester.pump();
        expect(find.byType(kind.results), findsOneWidget);
        expect(find.text(kind.ticket), findsNothing);

        await _commitBack(tester);
        await tester.pumpAndSettle();
        _expectOnResults(tester, kind, const Size(412, 915));
        // Home results remain above the section bar until Back.
        expect(find.byType(DjlTabBar), findsNothing);
      });

      testWidgets('Android: a cancelled predictive Back keeps ${kind.name} '
          'open over its results, and the system Back then returns to them', (
        tester,
      ) async {
        await _launch(tester);
        await kind.openDetail(tester);

        await _startBack(tester);
        await tester.pump();
        await _dragBack(tester, .5);
        await tester.pump();
        await _cancelBack(tester);
        await tester.pumpAndSettle();
        expect(find.text(kind.title), findsOneWidget);
        expect(find.byType(kind.results, skipOffstage: false), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        _expectOnResults(tester, kind, const Size(412, 915));
      });
    }

    testWidgets('Android: the system Back from detail returns to the results, '
        'a second Back to the ticket', (tester) async {
      await _launch(tester);
      await _kinds.first.openDetail(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      _expectOnResults(tester, _kinds.first, const Size(412, 915));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsNothing);
      expect(find.text('Search hotels'), findsOneWidget);
    });

    for (final kind in _kinds) {
      testWidgets('iOS: the back control and the edge swipe from '
          '${kind.name} return to its results', (tester) async {
        await _launch(tester);
        await kind.openDetail(tester);
        await tester.tap(backControl());
        await tester.pumpAndSettle();
        _expectOnResults(tester, kind, const Size(412, 915));

        await _tap(tester, resultCard(kind.card));
        expect(find.text(kind.title), findsOneWidget);
        await tester.dragFrom(const Offset(4, 500), const Offset(320, 0));
        await tester.pumpAndSettle();
        _expectOnResults(tester, kind, const Size(412, 915));
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
    }

    testWidgets('denied: a sheet over the results takes the predictive Back '
        'alone; the results stay', (tester) async {
      await _launch(tester);
      await _kinds.first.search(tester);
      await hotelSearch.openTicket(tester);
      expect(find.byType(DjlSheetBackPreview), findsOneWidget);

      await _startBack(tester);
      await tester.pump();
      await _dragBack(tester, .5);
      await tester.pump();
      await _commitBack(tester);
      await tester.pumpAndSettle();
      expect(find.byType(DjlSheetBackPreview), findsNothing);
      expect(find.byType(HotelResultsPage), findsOneWidget);
      expect(find.text('Search hotels'), findsNothing);
    });

    testWidgets('denied: with another section shown, the predictive Back '
        'never closes Explore\'s hidden results', (tester) async {
      // The gesture falls back to the system Back, which leaves the app from
      // a section's root.
      final exits = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          exits.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _launch(tester);
      await openSectionStays(tester);
      await tester.tap(tab('My Trips'));
      await tester.pumpAndSettle();

      await _startBack(tester);
      await tester.pump();
      await _dragBack(tester, .6);
      await tester.pump();
      await _commitBack(tester);
      await tester.pumpAndSettle();
      expect(exits, contains('SystemNavigator.pop'));

      await tester.tap(tab('Explore'));
      await tester.pumpAndSettle();
      expect(find.byType(HotelResultsPage), findsOneWidget);
    });

    testWidgets('Explore\'s stack holds Back while it is covered or hidden, '
        'and lets it go when it is on top again', (tester) async {
      await _launch(tester);
      await openSectionStays(tester);
      RoutePopDisposition results() => ModalRoute.of(
        tester.element(find.byType(HotelResultsPage, skipOffstage: false)),
      )!.popDisposition;
      expect(results(), RoutePopDisposition.pop);

      await _tap(tester, resultCard(hotelOffer.title));
      expect(results(), RoutePopDisposition.doNotPop);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(results(), RoutePopDisposition.pop);

      await tester.tap(tab('Profile'));
      await tester.pumpAndSettle();
      expect(results(), RoutePopDisposition.doNotPop);
      await tester.tap(tab('Explore'));
      await tester.pumpAndSettle();
      expect(results(), RoutePopDisposition.pop);

      // Back inside the shown stack still closes the results.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('guide-search')), findsOneWidget);

      // Explore's own first page is never held: from a section's root the
      // system Back stays the platform's (it leaves the app).
      await tester.tap(tab('My Trips'));
      await tester.pumpAndSettle();
      expect(
        ModalRoute.of(
          tester.element(find.byType(ExplorePage, skipOffstage: false)),
        )!.popDisposition,
        RoutePopDisposition.bubble,
      );
    });
  });

  testWidgets('the hold follows routes replaced or removed in Explore\'s '
      'stack', (tester) async {
    await _launch(tester);
    await openSectionStays(tester);
    final results = tester.element(find.byType(HotelResultsPage));
    final navigator = Navigator.of(results);
    final replacement = MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('Replaced results')),
    );
    navigator.replace(oldRoute: ModalRoute.of(results)!, newRoute: replacement);
    await tester.pumpAndSettle();
    expect(find.text('Replaced results'), findsOneWidget);
    expect(replacement.popDisposition, RoutePopDisposition.pop);
    await tester.tap(tab('Profile'));
    await tester.pumpAndSettle();
    expect(replacement.popDisposition, RoutePopDisposition.doNotPop);
    await tester.tap(tab('Explore'));
    await tester.pumpAndSettle();

    navigator.removeRoute(replacement);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('guide-search')), findsOneWidget);
    // A removed route no longer follows the hold.
    await tester.tap(tab('Profile'));
    await tester.pumpAndSettle();
    expect(replacement.popDisposition, isNot(RoutePopDisposition.doNotPop));
  });

  // -------------------------------------------------------------------------
  group('F2 and MF2: one reduce-motion reading', () {
    for (final source in [null, ..._Source.values]) {
      testWidgets('DjlMotion reads ${source?.name ?? 'no request'}', (
        tester,
      ) async {
        if (source != null) _reduce(tester, source);
        late bool reduced;
        late Duration state;
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              disableAnimations: source == _Source.mediaQuery,
            ),
            child: Builder(
              builder: (context) {
                reduced = DjlMotion.reduced(context);
                state = DjlMotion.of(context, DjlMotion.state);
                return const SizedBox();
              },
            ),
          ),
        );
        expect(reduced, source != null);
        expect(state, source == null ? DjlMotion.state : Duration.zero);
      });
    }

    testWidgets('the app follows Reduce Motion turned on and off while it '
        'runs', (tester) async {
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(),
            child: DjlMotionScope(
              child: Builder(
                builder: (context) => Text(
                  '${MediaQuery.disableAnimationsOf(context)} '
                  '${DjlMotion.reduced(context)}',
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('false false'), findsOneWidget);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      await tester.pump();
      expect(find.text('true true'), findsOneWidget);
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tester.pump();
      expect(find.text('false false'), findsOneWidget);
    });

    for (final source in _Source.values) {
      testWidgets('iOS, ${source.name}: a push fades in place with no slide, '
          'over the platform duration', (tester) async {
        _reduce(tester, source);
        final route = _pageRoute();
        await _pushHost(
          tester,
          platform: TargetPlatform.iOS,
          route: route,
          reduceThroughMediaQuery: source == _Source.mediaQuery,
        );
        expect(
          route.transitionDuration,
          CupertinoRouteTransitionMixin.kTransitionDuration,
        );
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.getTopLeft(find.byKey(_page)).dx, 0);
        expect(_pageOpacity(tester), inExclusiveRange(0, 1));
        await tester.pumpAndSettle();
        expect(_pageOpacity(tester), 1);

        // The edge swipe stays live: the page fades with the finger, in
        // place, and leaves on release.
        final swipe = await tester.startGesture(const Offset(5, 300));
        await swipe.moveBy(const Offset(40, 0));
        await swipe.moveBy(const Offset(260, 0));
        await tester.pump();
        expect(tester.getTopLeft(find.byKey(_page)).dx, 0);
        expect(_pageOpacity(tester), inExclusiveRange(0, 1));
        await swipe.up();
        await tester.pumpAndSettle();
        expect(find.byKey(_page), findsNothing);
        expect(find.text('Open'), findsOneWidget);
      });

      testWidgets('Android, ${source.name}: a push cuts in at once', (
        tester,
      ) async {
        _reduce(tester, source);
        await _pushHost(
          tester,
          platform: TargetPlatform.android,
          route: _pageRoute(),
          reduceThroughMediaQuery: source == _Source.mediaQuery,
        );
        await tester.pump(const Duration(milliseconds: 1));
        expect(_pageOpacity(tester), isNull);
        expect(tester.getTopLeft(find.byKey(_page)).dx, 0);
        await tester.pumpAndSettle();
        expect(find.byKey(_page), findsOneWidget);
      });
    }

    testWidgets('denied: with motion on, an iOS push slides in', (
      tester,
    ) async {
      await _pushHost(
        tester,
        platform: TargetPlatform.iOS,
        route: _pageRoute(),
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getTopLeft(find.byKey(_page)).dx, greaterThan(0));
      expect(_pageOpacity(tester), isNull);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(_page)).dx, 0);
    });

    testWidgets('the iOS builder holds the page under a different route still '
        'under reduced motion', (tester) async {
      final delegated =
          djlPageTransitions.builders[TargetPlatform.iOS]!.delegatedTransition!;
      const child = SizedBox(key: ValueKey('under'));
      for (final reduce in [true, false]) {
        Widget? drawn;
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Builder(
                builder: (context) {
                  drawn = delegated(
                    context,
                    kAlwaysCompleteAnimation,
                    const AlwaysStoppedAnimation(.5),
                    false,
                    child,
                  );
                  return const SizedBox();
                },
              ),
            ),
          ),
        );
        if (reduce) {
          expect(identical(drawn, child), isTrue);
        } else {
          expect(drawn, isA<SlideTransition>());
        }
      }
      // Android keeps its platform's own (no cut changes it).
      expect(
        djlPageTransitions
            .builders[TargetPlatform.android]!
            .delegatedTransition,
        const PredictiveBackPageTransitionsBuilder().delegatedTransition,
      );
    });

    // The shared photo never flies under reduced motion: it holds its
    // destination and crossfades in 150 ms (mobile.md 4.6).
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      for (final source in _Source.values) {
        testWidgets('$platform, ${source.name}: the card-to-detail photo '
            'stays at its destination and crossfades in 150 ms', (
          tester,
        ) async {
          _reduce(tester, source);
          final nav = GlobalKey<NavigatorState>();
          await tester.pumpWidget(
            MaterialApp(
              navigatorKey: nav,
              theme: travelAppTheme(platform: platform),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: source == _Source.mediaQuery),
                child: child!,
              ),
              home: const Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: PhotoHero(
                    tag: 'photo',
                    child: SizedBox(
                      key: ValueKey('card'),
                      width: 40,
                      height: 20,
                    ),
                  ),
                ),
              ),
            ),
          );
          unawaited(
            nav.currentState!.push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(
                  body: Align(
                    alignment: Alignment.bottomRight,
                    child: PhotoHero(
                      tag: 'photo',
                      child: SizedBox(
                        key: ValueKey('detail'),
                        width: 80,
                        height: 80,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          final destination = tester.getRect(
            find.byKey(const ValueKey('detail'), skipOffstage: false).last,
          );
          for (final ms in [20, 60, 100]) {
            await tester.pump(const Duration(milliseconds: 40));
            // No movement: every drawing of the photo is at its destination.
            for (final element
                in find.byKey(const ValueKey('detail')).evaluate()) {
              final box = element.renderObject! as RenderBox;
              expect(
                box.localToGlobal(Offset.zero) & box.size,
                destination,
                reason: 'at $ms ms',
              );
            }
          }
          await tester.pump(const Duration(milliseconds: 60));
          // Done by 150 ms: the detail's photo shows in full.
          final shown = find.ancestor(
            of: find.byKey(const ValueKey('detail')).first,
            matching: find.byType(FadeTransition),
          );
          expect(
            tester.widgetList<FadeTransition>(shown).first.opacity.value,
            1,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      for (final source in [null, ..._Source.values]) {
        testWidgets('$platform, ${source?.name ?? 'motion on'}: the '
            'vertical-switch pill, the tab capsule and the chip check '
            '${source == null ? 'slide' : 'change at once'}', (tester) async {
          if (source != null) _reduce(tester, source);
          final expected = source == null ? DjlMotion.state : Duration.zero;
          await tester.pumpWidget(
            MaterialApp(
              theme: travelAppTheme(platform: platform),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: source == _Source.mediaQuery),
                child: child!,
              ),
              home: Scaffold(
                body: Column(
                  children: [
                    VerticalSwitch(
                      choices: const [
                        VerticalChoice('Hotels', TravelIcons.hotel),
                        VerticalChoice('Flights', TravelIcons.flight),
                        VerticalChoice('Cars', TravelIcons.car),
                      ],
                      selected: 1,
                      onSelected: (_) {},
                    ),
                    DjlChip(
                      label: 'Refundable only',
                      selected: true,
                      onSelected: (_) {},
                    ),
                  ],
                ),
                bottomNavigationBar: DjlTabBar(
                  selected: DjlSection.trips,
                  onSelected: (_) {},
                  style: DjlTabBarStyle.floating,
                ),
              ),
            ),
          );
          expect(
            tester
                .widget<AnimatedPositionedDirectional>(
                  find.descendant(
                    of: find.byType(VerticalSwitch),
                    matching: find.byType(AnimatedPositionedDirectional),
                  ),
                )
                .duration,
            expected,
          );
          // The section bar's selection indicator, on both platforms.
          expect(
            tester
                .widget<AnimatedPositionedDirectional>(
                  find.descendant(
                    of: find.byType(DjlTabBar),
                    matching: find.byType(AnimatedPositionedDirectional),
                  ),
                )
                .duration,
            expected,
          );
          expect(
            tester
                .widget<AnimatedPadding>(
                  find.descendant(
                    of: find.byType(DjlChip),
                    matching: find.byType(AnimatedPadding),
                  ),
                )
                .duration,
            expected,
          );
          expect(
            tester
                .widget<TweenAnimationBuilder<double>>(
                  find.descendant(
                    of: find.byType(DjlChip),
                    matching: find.byType(TweenAnimationBuilder<double>),
                  ),
                )
                .duration,
            expected,
          );
        });
      }
    }

    testWidgets('iOS Reduce Motion from the platform: Explore\'s ticket '
        'changes vertical with no crossfade', (tester) async {
      _reduce(tester, _Source.platform);
      await _launch(tester);
      final markers = find.descendant(
        of: find.byKey(const ValueKey('home-ticket')),
        matching: find.byType(AnimatedContainer),
      );
      expect(markers, findsWidgets);
      for (final marker in tester.widgetList<AnimatedContainer>(markers)) {
        expect(marker.duration, Duration.zero);
      }
      await tester.tap(vertical('Flights'));
      await tester.pump();
      // The new ticket is the only one on stage at once.
      expect(find.text('Search flights'), findsOneWidget);
      expect(find.text('Search hotels'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });

  // -------------------------------------------------------------------------
  group('MF6 and F17 Android: sheets preview the predictive Back', () {
    Future<void> openSheet(
      WidgetTester tester, {
      bool holdsBack = false,
      bool reduceThroughMediaQuery = false,
    }) async {
      _phone(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: travelAppTheme(platform: TargetPlatform.android),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reduceThroughMediaQuery),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showTaskSheet<void>(
                  context,
                  title: 'Dates',
                  builder: (_) => PopScope(
                    canPop: !holdsBack,
                    child: const Text('Sheet body'),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Sheet body'), findsOneWidget);
    }

    Rect sheet(WidgetTester tester) => tester.getRect(find.byType(BottomSheet));

    testWidgets('the sheet shrinks toward 0.9 and drops while the gesture is '
        'held, springs back on cancel and closes on commit', (tester) async {
      await openSheet(tester);
      final rest = sheet(tester);

      await _startBack(tester);
      await tester.pump();
      await _dragBack(tester, .5);
      await tester.pump();
      final held = sheet(tester);
      expect(held.width, moreOrLessEquals(rest.width * .95, epsilon: .5));
      expect(held.height, moreOrLessEquals(rest.height * .95, epsilon: .5));
      expect(held.center.dx, moreOrLessEquals(rest.center.dx, epsilon: .5));
      expect(
        held.bottom,
        moreOrLessEquals(rest.bottom + rest.height * .04, epsilon: .5),
      );
      await _dragBack(tester, 1);
      await tester.pump();
      expect(
        sheet(tester).width,
        moreOrLessEquals(rest.width * .9, epsilon: .5),
      );

      await _cancelBack(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      // On its way back, eased.
      final returning = sheet(tester).width;
      expect(returning, greaterThan(rest.width * .9));
      expect(returning, lessThan(rest.width));
      await tester.pumpAndSettle();
      expect(sheet(tester), rest);

      await _startBack(tester);
      await tester.pump();
      await _dragBack(tester, .6);
      await tester.pump();
      await _commitBack(tester);
      await tester.pumpAndSettle();
      expect(find.text('Sheet body'), findsNothing);
      expect(find.text('Open'), findsOneWidget);
    });

    for (final source in _Source.values) {
      testWidgets('${source.name}: under reduced motion the sheet only drops, '
          'and a cancel puts it back at once', (tester) async {
        _reduce(tester, source);
        await openSheet(
          tester,
          reduceThroughMediaQuery: source == _Source.mediaQuery,
        );
        final rest = sheet(tester);
        await _startBack(tester);
        await tester.pump();
        await _dragBack(tester, .5);
        await tester.pump();
        final held = sheet(tester);
        expect(held.size, rest.size);
        expect(
          held.top,
          moreOrLessEquals(rest.top + rest.height * .04, epsilon: .5),
        );
        await _cancelBack(tester);
        await tester.pump();
        expect(sheet(tester), rest);
        await tester.pumpAndSettle();
      });
    }

    testWidgets('denied: a sheet that holds Back neither previews nor closes', (
      tester,
    ) async {
      await openSheet(tester, holdsBack: true);
      final rest = sheet(tester);
      await _startBack(tester);
      await tester.pump();
      await _dragBack(tester, .5);
      await tester.pump();
      expect(sheet(tester), rest);
      await _commitBack(tester);
      await tester.pumpAndSettle();
      expect(find.text('Sheet body'), findsOneWidget);
    });

    testWidgets('denied: the Back button (no gesture) closes the sheet without '
        'a preview', (tester) async {
      await openSheet(tester);
      final rest = sheet(tester);
      await _startBack(tester, button: true);
      await tester.pump();
      expect(sheet(tester), rest);
      await _commitBack(tester);
      await tester.pumpAndSettle();
      expect(find.text('Sheet body'), findsNothing);
    });

    testWidgets('a sheet that starts holding Back during the gesture stays '
        'and settles back; the preview measures a page with no sheet', (
      tester,
    ) async {
      final hold = ValueNotifier(false);
      addTearDown(hold.dispose);
      const page = ValueKey('held-page');
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDjlModalSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => ValueListenableBuilder<bool>(
                  valueListenable: hold,
                  builder: (context, held, _) => PopScope(
                    canPop: !held,
                    child: const SizedBox(key: page, height: 300),
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final rest = tester.getRect(find.byKey(page));
      await _startBack(tester);
      await tester.pump();
      await _dragBack(tester, .5);
      await tester.pump();
      expect(tester.getRect(find.byKey(page)).top, greaterThan(rest.top));
      hold.value = true;
      await tester.pump();
      await _commitBack(tester);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(page)), rest);

      // Around a page with no bottom sheet it drops by a share of the page.
      await tester.pumpWidget(
        const MaterialApp(
          key: ValueKey('page only'),
          home: DjlSheetBackPreview(child: SizedBox.expand(key: page)),
        ),
      );
      await _startBack(tester);
      await tester.pump();
      await _dragBack(tester, 1);
      await tester.pump();
      expect(
        tester.getRect(find.byKey(page)).bottom,
        moreOrLessEquals(600 + 600 * DjlSheetBackPreview.drop, epsilon: .5),
      );
      await _cancelBack(tester);
      await tester.pumpAndSettle();
    });

    testWidgets('the price details sheet and the flight passengers sheet '
        'preview it too', (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: travelAppTheme(platform: TargetPlatform.android),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    showPriceDetailsSheet(context, const Text('Ledger')),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        find.ancestor(
          of: find.text('Ledger'),
          matching: find.byType(DjlSheetBackPreview),
        ),
        findsOneWidget,
      );

      await _launch(tester);
      await _tap(tester, vertical('Flights'));
      await flightSearch.openParty(tester);
      expect(find.byType(DjlSheetBackPreview), findsOneWidget);
      await _startBack(tester);
      await tester.pump();
      await _dragBack(tester, .5);
      await tester.pump();
      await _commitBack(tester);
      await tester.pumpAndSettle();
      expect(find.byType(DjlSheetBackPreview), findsNothing);
      expect(find.text('Search flights'), findsOneWidget);
    });
  });

  // -------------------------------------------------------------------------
  group('F17 iOS: the status bar tap scrolls the root page to the top', () {
    // Short enough, with large text, for every root page to scroll.
    const size = Size(402, 520);

    Future<void> launchWithStatusBar(WidgetTester tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _launch(tester, size: size, signedInAs: 'traveler_A');
      tester.view.padding = const FakeViewPadding(top: 47);
      await tester.pumpAndSettle();
    }

    ScrollPosition position(WidgetTester tester, Type page) => tester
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

    Future<void> tapStatusBar(WidgetTester tester) async {
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Explore, My Trips and Account each return to their top',
      (tester) async {
        await launchWithStatusBar(tester);
        final pages = {
          DjlSection.explore: ExplorePage,
          DjlSection.trips: TripsPage,
          DjlSection.account: AccountPage,
        };
        for (final MapEntry(key: section, value: page) in pages.entries) {
          await tester.tap(tab(section.label));
          await tester.pumpAndSettle();
          final scroll = position(tester, page);
          expect(scroll.maxScrollExtent, greaterThan(40), reason: '$page');
          scroll.jumpTo(40);
          await tester.pump();
          await tapStatusBar(tester);
          expect(position(tester, page).pixels, 0, reason: '$page');
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets('denied: over Explore\'s results the tap leaves the Explore '
        'page under them where it was', (tester) async {
      await launchWithStatusBar(tester);
      await tester.tap(tab('Explore'));
      await tester.pumpAndSettle();
      final explore = position(tester, ExplorePage);
      explore.jumpTo(80);
      await tester.pump();
      await openSectionStays(tester);
      final kept = position(tester, ExplorePage).pixels;
      expect(kept, greaterThan(0));
      await tapStatusBar(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(position(tester, ExplorePage).pixels, kept);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });

  // -------------------------------------------------------------------------
  group('MF7: the category pill lands with the photograph', () {
    Future<(GlobalKey<NavigatorState>, PageRoute<void>)> pair(
      WidgetTester tester, {
      required bool landing,
    }) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          theme: travelAppTheme(platform: TargetPlatform.android),
          home: const Scaffold(
            body: Align(
              alignment: Alignment(0, .6),
              child: PhotoHero(
                tag: 'photo',
                child: SizedBox(width: 160, height: 80),
              ),
            ),
          ),
        ),
      );
      Widget pill = const Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text('Waterfront'),
      );
      if (landing) pill = PhotoHeroLanding(tag: 'photo', child: pill);
      final detail = MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PhotoHero(tag: 'photo', child: SizedBox(height: 200)),
                pill,
              ],
            ),
          ),
        ),
      );
      unawaited(nav.currentState!.push(detail));
      await tester.pump();
      return (nav, detail);
    }

    /// The opacity of the nearest fade around the [index]th "Waterfront".
    double pillOpacity(WidgetTester tester, int index) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.text('Waterfront').at(index),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    testWidgets('the flight carries the pill under the photo in place of the '
        'page\'s own, fading in, and hands back to the page as it lands', (
      tester,
    ) async {
      final (nav, detail) = await pair(tester, landing: true);
      final total = detail.transitionDuration;
      await tester.pump(total * .2);
      // Early on the carried pill has not faded in, and the page's own is
      // hidden under the sweep of the photo.
      expect(find.text('Waterfront'), findsNWidgets(2));
      expect(pillOpacity(tester, 0), 0);
      expect(pillOpacity(tester, 1), 0);
      await tester.pump(total * .45);
      expect(pillOpacity(tester, 1), inExclusiveRange(0, 1));
      expect(pillOpacity(tester, 0), 0);
      // Near the end the carried pill sits on the page's own.
      await tester.pump(total * .35 - const Duration(milliseconds: 16));
      final real = tester.getRect(find.text('Waterfront').first);
      final carried = tester.getRect(find.text('Waterfront').last);
      expect((carried.topLeft - real.topLeft).distance, lessThan(3));
      await tester.pumpAndSettle();
      // Landed: the page's own pill, shown, and no copy.
      expect(find.text('Waterfront'), findsOneWidget);
      expect(pillOpacity(tester, 0), 1);

      // On the way back it leaves with the photo and fades out early.
      nav.currentState!.pop();
      await tester.pump();
      await tester.pump(total * .2);
      expect(find.text('Waterfront'), findsNWidgets(2));
      expect(pillOpacity(tester, 0), 0);
      expect(pillOpacity(tester, 1), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(find.text('Waterfront'), findsNothing);
    });

    testWidgets('denied: a page with no landing flies the photo alone', (
      tester,
    ) async {
      await pair(tester, landing: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Waterfront'), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('the hotel detail\'s category pill rides in from the result '
        'card', (tester) async {
      final stay = Offer.fromJson({
        ...hotelOffer.toJson(),
        'details': {...hotelOffer.details, 'category': 'waterfront'},
      });
      await _launch(tester, stays: [stay]);
      await hotelSearch.enterDestination(tester, 'Belize');
      await hotelSearch.search(tester);
      await tester.ensureVisible(resultCard(stay.title));
      await tester.pumpAndSettle();
      await tester.tap(resultCard(stay.title));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('Waterfront'), findsNWidgets(2));
      expect(pillOpacity(tester, 0), 0);
      await tester.pumpAndSettle();
      expect(find.text('Waterfront'), findsOneWidget);
      expect(pillOpacity(tester, 0), 1);
      expect(find.byType(PhotoHeroLanding), findsOneWidget);
    });
  });

  // -------------------------------------------------------------------------
  group('decision 102: a pushed page reports when it has arrived', () {
    Future<BuildContext> host(WidgetTester tester) async {
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession()),
          home: const Scaffold(body: SizedBox.expand()),
        ),
      );
      return tester.element(find.byType(SizedBox).first);
    }

    testWidgets('shown completes once the push has finished, closed once the '
        'page closes', (tester) async {
      final context = await host(tester);
      final opened = AppNavigator.open(context, const TravelSupportRoute());
      var shown = false;
      var closed = false;
      unawaited(opened.shown.then((value) => shown = value));
      unawaited(opened.closed.then((_) => closed = true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(shown, isFalse);
      expect(find.byType(TravelSupportPage), findsOneWidget);
      await tester.pumpAndSettle();
      expect(shown, isTrue);
      expect(closed, isFalse);
      // A page that has already arrived reports it at once.
      expect(
        await AppNavigator.shownOf(
          ModalRoute.of(tester.element(find.byType(TravelSupportPage)))!,
        ),
        isTrue,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(closed, isTrue);
    });

    testWidgets('denied: a page closed before it arrived reports false', (
      tester,
    ) async {
      final context = await host(tester);
      final opened = AppNavigator.open(context, const TravelSupportRoute());
      bool? shown;
      unawaited(opened.shown.then((value) => shown = value));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(shown, isFalse);
      // A route on no navigator is not shown.
      expect(await AppNavigator.shownOf(_pageRoute()), isFalse);
    });
  });
}
