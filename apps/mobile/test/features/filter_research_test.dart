import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/app/travel_app.dart' show HomeShell;
import 'package:djl_travel/features/home/presentation/widgets/home_stay_form.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/shared/widgets/filter_refresh.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/car_search_driver.dart';
import '../support/drivers/flight_search_driver.dart';
import '../support/drivers/hotel_search_driver.dart';
import '../support/drivers/search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart' as finders;
import '../support/fixtures.dart';

/// PM decision 30: a filter chip that searches again ("Refundable only" on
/// hotels and flights, "Free cancellation only" on cars, each sent to the
/// server as refundable=true) keeps the previous results and the filter row
/// on screen while it runs, marked as updating; a failed re-search keeps
/// them, puts the chip back and offers Retry under the filter row; a server
/// refusal of the filter puts the chip back without Retry. A brand-new
/// search from the form that fails still clears the results.
///
/// PM decision 46: the chip keeps its exact place on screen through all of
/// that, and on iOS VoiceOver is told "Updating results", the failure and
/// the new count (Android reads the live regions). PM decision 47: every
/// page honours Retry-After on a 429 as the cars page does.

const _deadline = '2027-02-05T15:00:00.000Z';

Map<String, dynamic> _tier(String tier) => {
  'tier': tier,
  'feeMinor': tier == 'free' ? 0 : 2500,
  'deadlineAt': tier == 'free' ? _deadline : '2027-02-06T21:00:00.000Z',
};

Offer _stay(String id, String tier) => Offer.fromJson({
  ...hotelOffer.toJson(),
  'id': id,
  'title': 'Synthetic Stay $id',
  'details': {...hotelOffer.details, 'cancellation': _tier(tier)},
});

Offer _fare(String id, String tier) => Offer.fromJson({
  ...flightOffer.toJson(),
  'id': id,
  'title': 'Synthetic Air $id',
  'details': {...flightOffer.details, 'cancellation': _tier(tier)},
});

/// The failures a filter re-search may meet, and whether each offers Retry.
final _transient = <(String, Object)>[
  ('a lost connection', const TravelFailure('offline', uncertain: true)),
  (
    'a timeout',
    TravelFailure.fromResponse(504, {
      'error': {'code': 'GATEWAY_TIMEOUT', 'message': 'x'},
    }),
  ),
  (
    'a 5xx',
    TravelFailure.fromResponse(500, {
      'error': {'code': 'INTERNAL', 'message': 'x'},
    }),
  ),
];

final _refused = TravelFailure.fromResponse(400, {
  'error': {'code': 'INVALID_REQUEST', 'message': 'x', 'field': 'refundable'},
});

/// A 429 from the API's rate limit, with or without Retry-After (seconds).
TravelFailure _rateLimited([String? retryAfter]) =>
    TravelFailure.fromResponse(429, {
      'error': {'code': 'RATE_LIMITED', 'message': 'x'},
    }, retryAfter: retryAfter);

/// Records what the app asks the platform's screen reader to announce
/// (SemanticsService.sendAnnouncement), for the decision 46 iOS checks.
List<String> _recordAnnouncements() {
  final announcements = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockDecodedMessageHandler(SystemChannels.accessibility, (
    message,
  ) async {
    if (message is Map && message['type'] == 'announce') {
      announcements.add((message['data'] as Map)['message'] as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockDecodedMessageHandler(
      SystemChannels.accessibility,
      null,
    ),
  );
  return announcements;
}

/// The chip is where it was: the same top-left corner and height. A
/// FilterChip is wider while selected (its checkmark), so whole rects are
/// compared only between states with the same selection.
void _expectSamePlace(Rect actual, Rect expected, String state) {
  expect(actual.topLeft, expected.topLeft, reason: state);
  expect(actual.height, expected.height, reason: state);
}

/// Runs [body] as on [platform] (debugDefaultTargetPlatformOverride), and
/// resets the override before the test ends, as the framework requires.
Future<void> _onPlatform(
  TargetPlatform platform,
  Future<void> Function() body,
) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

/// A car the server drops under refundable=true (a prepaid rate).
final _prepaidCar = carOfferWith(
  id: 'car-prepaid',
  title: 'Prepaid Compact',
  totalMinor: 9900,
  refundable: false,
);

/// The cars screen's clock: 2027-01-07 09:00 in Toronto.
final _carNow = DateTime.utc(2027, 1, 7, 14);

/// Activates the Retry [button] with Enter, as a keyboard or switch-access
/// user does, after moving focus through the control labelled [via] and then
/// onto the button (independent review). A tap leaves focus on the chip, and
/// Flutter hands focus back to the last focused control when Retry goes
/// away, so only a path that leaves the chip first lets a check that focus
/// is on the chip afterwards fail.
Future<void> _activateWithFocus(
  WidgetTester tester,
  Finder button, {
  required String via,
}) async {
  for (final label in [
    find.text(via),
    find.descendant(of: button, matching: find.byType(Text)),
  ]) {
    final focus = Focus.of(tester.element(label))..requestFocus();
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue, reason: 'focus moved');
  }
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
}

/// One page that has a filter chip searching again, described for the
/// shared tests below.
class _Page {
  const _Page({
    required this.name,
    required this.chipLabel,
    required this.pump,
    required this.answer,
    required this.answerFor,
    required this.searches,
    required this.lastRefundable,
    required this.allCount,
    required this.refundableCount,
    required this.dropped,
    required this.searchLabel,
    required this.driver,
    required this.focusVia,
  });

  final String name;
  final String chipLabel;
  final Future<void> Function(WidgetTester tester) pump;

  /// Makes the next searches answer with [result] (a list or a failure).
  final void Function(FutureOr<List<Offer>> Function(bool refundable) result)
  answer;

  /// What the server answers for refundable on this page.
  final Future<List<Offer>> Function(bool refundable) answerFor;
  final int Function() searches;
  final bool Function() lastRefundable;
  final String allCount;
  final String refundableCount;

  /// A result listed without the filter and dropped by the server with it.
  final String dropped;
  final String searchLabel;

  /// Reaches the search ticket from the results.
  final SearchDriver driver;

  /// A control on the results, other than the chip, that focus passes
  /// through on its way to Retry.
  final String focusVia;
}

void main() {
  late FakeHotelsRepository hotels;
  late FakeFlightsRepository flights;
  late FakeCarsRepository cars;
  FutureOr<List<Offer>> Function(bool refundable)? next;

  void size(WidgetTester tester, {double height = 2400}) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(420, height);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
  }

  final pages = [
    _Page(
      name: 'hotels',
      chipLabel: 'Refundable only',
      answerFor: (refundable) async => [
        _stay('free', 'free'),
        if (!refundable) _stay('late', 'late'),
      ],
      pump: (tester) async {
        size(tester);
        next = (refundable) => [
          _stay('free', 'free'),
          if (!refundable) _stay('late', 'late'),
        ];
        hotels = FakeHotelsRepository(
          (search) async => await next!(search.refundable),
        );
        await tester.pumpWidget(
          TestApp(
            services: testServices(await testSession(), hotels: hotels),
            home: Scaffold(
              body: HotelsPage(
                repository: hotels,
                clock: () => DateTime(2027, 1, 7, 9),
              ),
            ),
          ),
        );
        await hotelSearch.enterDestination(tester, 'Belize');
        await tester.tap(find.text('Search hotels'));
        await tester.pumpAndSettle();
      },
      answer: (result) => next = result,
      searches: () => hotels.searches.length,
      lastRefundable: () => hotels.searches.last.refundable,
      allCount: '2 stays',
      refundableCount: '1 stay',
      dropped: 'Synthetic Stay late',
      searchLabel: 'Search hotels',
      driver: hotelSearch,
      focusVia: 'Lowest total',
    ),
    _Page(
      name: 'flights',
      chipLabel: 'Refundable only',
      answerFor: (refundable) async => [
        _fare('free', 'free'),
        if (!refundable) _fare('late', 'late'),
      ],
      pump: (tester) async {
        size(tester);
        next = (refundable) => [
          _fare('free', 'free'),
          if (!refundable) _fare('late', 'late'),
        ];
        flights = FakeFlightsRepository(
          (search) async => await next!(search.refundable),
        );
        await tester.pumpWidget(
          TestApp(
            services: testServices(await testSession(), flights: flights),
            home: Scaffold(
              body: FlightsPage(
                repository: flights,
                clock: () => DateTime(2027, 1, 7, 9),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Search flights'));
        await tester.pumpAndSettle();
      },
      answer: (result) => next = result,
      searches: () => flights.searches.length,
      lastRefundable: () => flights.searches.last.refundable,
      allCount: '2 fares',
      refundableCount: '1 fare',
      dropped: 'Synthetic Air late',
      searchLabel: 'Search flights',
      driver: flightSearch,
      focusVia: 'Lowest total',
    ),
    _Page(
      name: 'cars',
      chipLabel: 'Free cancellation only',
      answerFor: (refundable) async => [carOffer, if (!refundable) _prepaidCar],
      pump: (tester) async {
        size(tester, height: 3200);
        next = (refundable) => [carOffer, if (!refundable) _prepaidCar];
        cars = FakeCarsRepository(
          (request) async => await next!(request.refundable),
        );
        final services = testServices(
          await testSession(),
          cars: cars,
          today: _carNow,
        );
        await tester.pumpWidget(
          TestApp(
            services: services,
            home: Scaffold(
              body: CarsPage(repository: cars, clock: services.clock),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Search cars'));
        await tester.pumpAndSettle();
      },
      answer: (result) => next = result,
      searches: () => cars.searches.length,
      lastRefundable: () => cars.searches.last.refundable,
      allCount: '2 cars',
      refundableCount: '1 car',
      dropped: 'Prepaid Compact',
      searchLabel: 'Search cars',
      driver: carSearch,
      focusVia: 'Sort',
    ),
  ];

  final retry = finders.action('Retry', kind: finders.ActionKind.quiet);

  test('refusesFilterSearch: only a definite 4xx is a refusal', () {
    expect(refusesFilterSearch(_refused), isTrue);
    expect(
      refusesFilterSearch(
        TravelFailure.fromResponse(422, {
          'error': {'code': 'VALIDATION_ERROR', 'message': 'x'},
        }),
      ),
      isTrue,
    );
    for (final (_, problem) in _transient) {
      expect(refusesFilterSearch(problem), isFalse);
    }
    for (final status in [408, 429]) {
      expect(
        refusesFilterSearch(TravelFailure.fromResponse(status, const {})),
        isFalse,
      );
    }
    expect(refusesFilterSearch(StateError('x')), isFalse);
  });

  for (final page in pages) {
    group('${page.name} page', () {
      final chip = finders.chip(page.chipLabel);

      FocusNode focusChip(WidgetTester tester) {
        final node = Focus.of(tester.element(find.text(page.chipLabel)));
        node.requestFocus();
        return node;
      }

      testWidgets('while "${page.chipLabel}" searches again the list, count '
          'and chip stay, marked as updating', (tester) async {
        final semantics = tester.ensureSemantics();
        await page.pump(tester);
        final node = focusChip(tester);
        await tester.pump();
        final element = tester.element(chip);
        final chipAt = tester.getTopLeft(chip);
        final droppedAt = tester.getTopLeft(find.text(page.dropped));

        final waiting = Completer<List<Offer>>();
        page.answer((_) => waiting.future);
        await tester.tap(chip);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        // The previous results stay, in place, with their count.
        expect(find.text(page.allCount), findsOneWidget);
        expect(find.text(page.dropped), findsOneWidget);
        expect(tester.getTopLeft(find.text(page.dropped)), droppedAt);
        expect(tester.getTopLeft(chip), chipAt);
        // Marked as updating: dimmed, not tappable, labelled politely.
        expect(find.bySemanticsLabel(updatingResultsLabel), findsOneWidget);
        expect(
          tester.getSemantics(find.bySemanticsLabel(updatingResultsLabel)),
          containsSemantics(isLiveRegion: true),
        );
        final updating = tester.widget<UpdatingResults>(
          find.byType(UpdatingResults),
        );
        expect(updating.updating, isTrue);
        expect(
          tester
              .widget<AnimatedOpacity>(
                find.descendant(
                  of: find.byType(UpdatingResults),
                  matching: find.byType(AnimatedOpacity),
                ),
              )
              .opacity,
          lessThan(1),
        );
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        // The chip is the same element, selected and still focused.
        expect(tester.element(chip), same(element));
        expect(tester.widget<FilterChip>(chip).selected, isTrue);
        expect(node.hasPrimaryFocus, isTrue);

        waiting.complete(await page.answerFor(true));
        await tester.pumpAndSettle();
        expect(find.text(page.refundableCount), findsOneWidget);
        expect(find.text(page.dropped), findsNothing);
        expect(find.bySemanticsLabel(updatingResultsLabel), findsNothing);
        expect(node.hasPrimaryFocus, isTrue);
        expect(tester.element(chip), same(element));
        semantics.dispose();
      });

      for (final (label, problem) in _transient) {
        testWidgets('$label keeps the results, reverts the chip and offers '
            'Retry, which works', (tester) async {
          await page.pump(tester);
          final node = focusChip(tester);
          await tester.pump();
          final element = tester.element(chip);

          page.answer((_) => Future.error(problem));
          await tester.tap(chip);
          await tester.pumpAndSettle();

          expect(page.searches(), 2);
          expect(page.lastRefundable(), isTrue);
          // Results and filters kept; the chip says what the list shows.
          expect(find.text(page.allCount), findsOneWidget);
          expect(find.text(page.dropped), findsOneWidget);
          expect(tester.widget<FilterChip>(chip).selected, isFalse);
          expect(tester.element(chip), same(element));
          expect(node.hasPrimaryFocus, isTrue);
          expect(find.text(errorMessage(problem)), findsOneWidget);
          expect(retry, findsOneWidget);
          // The failure sits under the filter row, so the chip above it
          // never moves (PM decision 46).
          expect(
            tester.getTopLeft(find.text(errorMessage(problem))).dy,
            greaterThan(tester.getBottomLeft(chip).dy),
          );
          expect(
            tester.getTopLeft(retry).dy,
            greaterThan(tester.getBottomLeft(chip).dy),
          );
          expect(tester.getSize(retry).height, greaterThanOrEqualTo(48));

          // Retry asks for the filter again, and focus returns to the chip.
          // A keyboard or switch user activates Retry with focus on it, so
          // focus starts on Retry here (independent review: a tap leaves
          // focus on the chip, so the check below could never fail).
          page.answer(page.answerFor);
          await _activateWithFocus(tester, retry, via: page.focusVia);
          await tester.pumpAndSettle();
          expect(page.searches(), 3);
          expect(page.lastRefundable(), isTrue);
          expect(tester.widget<FilterChip>(chip).selected, isTrue);
          expect(find.text(page.refundableCount), findsOneWidget);
          expect(find.text(page.dropped), findsNothing);
          expect(find.text(errorMessage(problem)), findsNothing);
          expect(retry, findsNothing);
          expect(node.hasPrimaryFocus, isTrue);
        });
      }

      testWidgets('turning the filter off that fails puts it back on', (
        tester,
      ) async {
        await page.pump(tester);
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(find.text(page.refundableCount), findsOneWidget);

        page.answer((_) => Future.error(_transient.first.$2));
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(page.lastRefundable(), isFalse);
        expect(tester.widget<FilterChip>(chip).selected, isTrue);
        expect(find.text(page.refundableCount), findsOneWidget);
        expect(retry, findsOneWidget);
      });

      testWidgets('a server refusal of the filter reverts the chip and keeps '
          'the results, without Retry', (tester) async {
        await page.pump(tester);
        final node = focusChip(tester);
        await tester.pump();
        page.answer((_) => Future.error(_refused));
        await tester.tap(chip);
        await tester.pumpAndSettle();

        expect(tester.widget<FilterChip>(chip).selected, isFalse);
        expect(find.text(page.allCount), findsOneWidget);
        expect(find.text(page.dropped), findsOneWidget);
        expect(find.text(_refused.message), findsOneWidget);
        expect(retry, findsNothing);
        expect(node.hasPrimaryFocus, isTrue);

        // The next toggle clears the refusal and searches again.
        page.answer(page.answerFor);
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(find.text(_refused.message), findsNothing);
        expect(find.text(page.refundableCount), findsOneWidget);
      });

      testWidgets('a brand-new search from the form that fails still clears '
          'the results and shows its error', (tester) async {
        await page.pump(tester);
        page.answer((_) => Future.error(_transient.first.$2));
        await page.driver.openTicket(tester);
        await tester.tap(find.text(page.searchLabel));
        await tester.pumpAndSettle();
        expect(find.text(page.allCount), findsNothing);
        expect(find.text(page.dropped), findsNothing);
        expect(chip, findsNothing);
        expect(retry, findsNothing);
        expect(find.text(errorMessage(_transient.first.$2)), findsOneWidget);
      });

      // PM decision 46: the chip the traveler tapped keeps its exact place
      // on screen before the tap, while the re-search runs, after it fails
      // (the failure is under the filter row, Retry-After countdown
      // included) and after Retry, for every kind of failure.
      for (final (label, problem, offersRetry) in <(String, Object, bool)>[
        ('a lost connection', _transient.first.$2, true),
        ('a 5xx', _transient.last.$2, true),
        ('a 429 with Retry-After', _rateLimited('3'), true),
        ('a 429 without Retry-After', _rateLimited(), true),
        ('a server refusal', _refused, false),
      ]) {
        testWidgets('after $label the chip stays exactly where it was before '
            'the tap, while updating, after the failure and after Retry', (
          tester,
        ) async {
          await page.pump(tester);
          // Focus stays on the chip throughout (Retry hands it back), so its
          // focus outline is the same in every state compared.
          final node = focusChip(tester);
          await tester.pumpAndSettle();
          final before = tester.getRect(chip);
          expect(tester.widget<FilterChip>(chip).selected, isFalse);

          final waiting = Completer<List<Offer>>();
          page.answer((_) => waiting.future);
          await tester.tap(chip);
          await tester.pump();
          // Past the chip's own selection animation (its checkmark).
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.bySemanticsLabel(updatingResultsLabel), findsOneWidget);
          final updating = tester.getRect(chip);
          _expectSamePlace(updating, before, 'while updating');

          waiting.completeError(problem);
          await tester.pump();
          // Past the chip's own selection animation (its checkmark).
          await tester.pump(const Duration(milliseconds: 500));
          final message = errorMessage(problem);
          expect(find.text(message), findsOneWidget);
          // Unselected again, so the whole rect is the one before the tap.
          expect(tester.getRect(chip), before, reason: 'after the failure');
          final notice = find.ancestor(
            of: find.text(message),
            matching: find.byType(FilterSearchFailure),
          );
          expect(
            tester.getTopLeft(notice).dy,
            greaterThanOrEqualTo(before.bottom),
          );

          if (!offersRetry) {
            expect(retry, findsNothing);
            // The next toggle clears the refusal; the chip still stays.
            page.answer(page.answerFor);
            await tester.tap(chip);
            await tester.pumpAndSettle();
            expect(find.text(page.refundableCount), findsOneWidget);
            expect(tester.getRect(chip), updating, reason: 'after toggling');
            return;
          }
          if (problem is TravelFailure && problem.retryAfter != null) {
            expect(tester.widget<TextButton>(retry).onPressed, isNull);
            await tester.pump(const Duration(seconds: 1));
            expect(tester.getRect(chip), before, reason: 'during the wait');
            await tester.pump(const Duration(seconds: 3));
          }
          expect(tester.widget<TextButton>(retry).onPressed, isNotNull);
          expect(tester.getRect(chip), before, reason: 'Retry offered');

          final again = Completer<List<Offer>>();
          page.answer((_) => again.future);
          await tester.tap(retry);
          await tester.pump();
          // Past the chip's own selection animation (its checkmark).
          await tester.pump(const Duration(milliseconds: 500));
          expect(retry, findsNothing);
          // Selected again, so the whole rect is the one while updating.
          expect(tester.getRect(chip), updating, reason: 'Retry updating');

          again.complete(await page.answerFor(true));
          await tester.pumpAndSettle();
          expect(find.text(page.refundableCount), findsOneWidget);
          expect(tester.widget<FilterChip>(chip).selected, isTrue);
          expect(tester.getRect(chip), updating, reason: 'after Retry');
          // PM decision 134 (1): a touch Retry gives focus back to the page.
          expect(node.hasPrimaryFocus, isFalse);
        });
      }

      // PM decision 47: a 429 on the filter re-search honours Retry-After
      // as the cars page does: Retry, the chip and Search wait for it, with
      // the cars copy, and Retry works once it has passed.
      testWidgets('a 429 with Retry-After holds Retry, the chip and Search '
          'with the countdown, then Retry works', (tester) async {
        await page.pump(tester);
        final node = focusChip(tester);
        await tester.pump();
        page.answer((_) => Future.error(_rateLimited('3')));
        await tester.tap(chip);
        await tester.pump();
        await tester.pump();

        expect(page.searches(), 2);
        expect(tester.widget<FilterChip>(chip).selected, isFalse);
        expect(find.text(page.allCount), findsOneWidget);
        expect(find.text(page.dropped), findsOneWidget);
        // PM decision 53: with Retry-After the notice is only
        // "Too many attempts."; the countdown gives the time.
        expect(find.text('Too many attempts.'), findsOneWidget);
        expect(retry, findsOneWidget);
        expect(tester.widget<TextButton>(retry).onPressed, isNull);
        // The one visible countdown sits with the failed filter, and it is
        // the announcing copy.
        final countdown = find.text('Try again in 3 seconds.');
        expect(countdown, findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(FilterSearchFailure),
            matching: countdown,
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(FilterSearchFailure),
            matching: find.byKey(const ValueKey('retry-wait')),
          ),
          findsOneWidget,
        );
        final search = find.ancestor(
          of: find.text(page.searchLabel),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        );
        await page.driver.openTicket(tester, settle: false);
        expect(tester.widget<ButtonStyleButton>(search).onPressed, isNull);
        await page.driver.closeTicket(tester, settle: false);
        expect(node.hasPrimaryFocus, isTrue);

        // A toggle during the wait sends nothing and leaves the chip.
        await tester.tap(chip);
        await tester.pump();
        expect(page.searches(), 2);
        expect(tester.widget<FilterChip>(chip).selected, isFalse);

        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Try again in 2 seconds.'), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        expect(find.textContaining('Try again in'), findsNothing);
        expect(tester.widget<TextButton>(retry).onPressed, isNotNull);
        await page.driver.openTicket(tester, settle: false);
        expect(tester.widget<ButtonStyleButton>(search).onPressed, isNotNull);
        await page.driver.closeTicket(tester, settle: false);

        page.answer(page.answerFor);
        await _activateWithFocus(tester, retry, via: page.focusVia);
        await tester.pumpAndSettle();
        expect(page.searches(), 3);
        expect(page.lastRefundable(), isTrue);
        expect(tester.widget<FilterChip>(chip).selected, isTrue);
        expect(find.text(page.refundableCount), findsOneWidget);
        expect(retry, findsNothing);
        expect(node.hasPrimaryFocus, isTrue);
      });

      testWidgets('a 429 without Retry-After offers Retry at once', (
        tester,
      ) async {
        await page.pump(tester);
        page.answer((_) => Future.error(_rateLimited()));
        await tester.tap(chip);
        await tester.pumpAndSettle();

        expect(
          find.text('Too many attempts. Wait a few minutes, then try again.'),
          findsOneWidget,
        );
        expect(find.textContaining('Try again in'), findsNothing);
        expect(tester.widget<TextButton>(retry).onPressed, isNotNull);

        page.answer(page.answerFor);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(page.searches(), 3);
        expect(find.text(page.refundableCount), findsOneWidget);
        expect(retry, findsNothing);
      });

      testWidgets('a 429 with Retry-After on a new search from the form '
          'holds Search with the countdown beside it', (tester) async {
        await page.pump(tester);
        page.answer((_) => Future.error(_rateLimited('2')));
        await page.driver.openTicket(tester);
        await tester.ensureVisible(find.text(page.searchLabel));
        await tester.tap(find.text(page.searchLabel));
        await tester.pump();
        await tester.pump();
        final search = find.ancestor(
          of: find.text(page.searchLabel),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        );
        expect(find.text(page.allCount), findsNothing);
        expect(chip, findsNothing);
        expect(finders.keptText('Try again in 2 seconds.'), findsOneWidget);
        expect(
          tester.getTopLeft(finders.keptText('Try again in 2 seconds.')).dy,
          greaterThan(tester.getBottomLeft(search).dy),
        );
        expect(tester.widget<ButtonStyleButton>(search).onPressed, isNull);
        await tester.tap(find.text(page.searchLabel));
        await tester.pump();
        expect(page.searches(), 2);

        await tester.pump(const Duration(seconds: 2));
        expect(find.textContaining('Try again in'), findsNothing);
        expect(tester.widget<ButtonStyleButton>(search).onPressed, isNotNull);
        page.answer(page.answerFor);
        await tester.tap(find.text(page.searchLabel));
        await tester.pumpAndSettle();
        expect(page.searches(), 3);
        expect(find.text(page.allCount), findsOneWidget);
      });

      // PM decision 46: VoiceOver does not read Flutter live regions, so on
      // iOS the re-search's states are announced; Android's TalkBack reads
      // the live regions and is sent nothing, so it never hears them twice.
      for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
        final ios = platform == TargetPlatform.iOS;

        testWidgets('$platform: "Updating results" and the new count reach '
            'the screen reader once', (tester) async {
          final announcements = _recordAnnouncements();
          await _onPlatform(platform, () async {
            final semantics = tester.ensureSemantics();
            await page.pump(tester);
            // A new search from the form is read by the count's live region
            // on both platforms; only filter re-searches are announced.
            expect(announcements, isEmpty);

            final waiting = Completer<List<Offer>>();
            page.answer((_) => waiting.future);
            await tester.tap(chip);
            await tester.pump();
            expect(
              announcements,
              ios ? [updatingResultsLabel] : isEmpty,
              reason: 'while updating',
            );
            expect(
              tester.getSemantics(find.bySemanticsLabel(updatingResultsLabel)),
              containsSemantics(isLiveRegion: true),
            );

            waiting.complete(await page.answerFor(true));
            await tester.pumpAndSettle();
            expect(
              announcements,
              ios ? [updatingResultsLabel, page.refundableCount] : isEmpty,
            );
            // Android reads the count's live region instead.
            expect(
              tester.getSemantics(find.text(page.refundableCount)),
              containsSemantics(isLiveRegion: true),
            );
            semantics.dispose();
          });
        });

        testWidgets('$platform: a failure, then Retry, reach the screen '
            'reader once', (tester) async {
          final announcements = _recordAnnouncements();
          await _onPlatform(platform, () async {
            final semantics = tester.ensureSemantics();
            await page.pump(tester);
            final problem = _transient.first.$2;
            final failing = Completer<List<Offer>>();
            page.answer((_) => failing.future);
            await tester.tap(chip);
            await tester.pump();
            failing.completeError(problem);
            await tester.pumpAndSettle();
            final message = errorMessage(problem);
            expect(
              announcements,
              ios ? [updatingResultsLabel, message] : isEmpty,
            );
            expect(
              tester.getSemantics(find.text(message)),
              containsSemantics(isLiveRegion: true),
            );

            final retried = Completer<List<Offer>>();
            page.answer((_) => retried.future);
            await tester.tap(retry);
            await tester.pump();
            retried.complete(await page.answerFor(true));
            await tester.pumpAndSettle();
            expect(
              announcements,
              ios
                  ? [
                      updatingResultsLabel,
                      message,
                      updatingResultsLabel,
                      page.refundableCount,
                    ]
                  : isEmpty,
            );
            semantics.dispose();
          });
        });

        testWidgets('$platform: an answer that arrives before the next frame '
            'is announced without a stale "Updating results"', (tester) async {
          final announcements = _recordAnnouncements();
          await _onPlatform(platform, () async {
            await page.pump(tester);
            await tester.tap(chip);
            await tester.pumpAndSettle();
            expect(announcements, ios ? [page.refundableCount] : isEmpty);
          });
        });

        testWidgets('$platform: a Retry-After failure is announced with its '
            'countdown', (tester) async {
          final announcements = _recordAnnouncements();
          await _onPlatform(platform, () async {
            await page.pump(tester);
            final failing = Completer<List<Offer>>();
            page.answer((_) => failing.future);
            await tester.tap(chip);
            await tester.pump();
            failing.completeError(_rateLimited('3'));
            await tester.pump();
            await tester.pump();
            expect(
              announcements,
              ios
                  ? [
                      updatingResultsLabel,
                      'Too many attempts. Try again in 3 seconds.',
                    ]
                  : isEmpty,
            );
            await tester.pump(const Duration(seconds: 4));
          });
        });
      }
    });
  }

  // PM decision 46, iOS half: a page the traveler has left is out of the
  // semantics tree, so TalkBack reads none of its live regions; VoiceOver is
  // not told about its re-search either. PM decision 72: the late answer is
  // still kept, so the results show it when the traveler is back on them,
  // without a new search.
  testWidgets('iOS: a re-search answered after the traveler switched product '
      'or opened a screen above is kept and not announced', (tester) async {
    final announcements = _recordAnnouncements();
    await _onPlatform(TargetPlatform.iOS, () async {
      size(tester);
      var answer = Completer<List<Offer>>()
        ..complete([_stay('free', 'free'), _stay('late', 'late')]);
      final repository = FakeHotelsRepository((_) => answer.future);
      final services = testServices(await testSession(), hotels: repository);
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: HomeShell(services: services),
        ),
      );
      await tester.pumpAndSettle();
      await hotelSearch.enterDestination(tester, 'Belize');
      await tester.tap(find.text('Search hotels'));
      await tester.pumpAndSettle();
      final chip = finders.chip('Refundable only');

      // Switched to Flights before the answer.
      answer = Completer();
      await tester.tap(chip);
      await tester.pump();
      expect(announcements, [updatingResultsLabel]);
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(finders.vertical('Flights'));
      await tester.pump();
      answer.complete([_stay('free', 'free')]);
      await tester.pumpAndSettle();
      expect(announcements, [updatingResultsLabel]);
      await tester.tap(finders.vertical('Hotels'));
      await tester.pumpAndSettle();
      // Back on the results without a new search: they list the late
      // answer, filtered, and nothing more was said.
      final sent = repository.searches.length;
      final form = find.byType(HomeStayForm);
      unawaited(
        AppNavigator.push(
          tester.element(form),
          HotelResultsRoute(tester.widget<HomeStayForm>(form).searches.hotels),
        ),
      );
      await tester.pumpAndSettle();
      expect(repository.searches, hasLength(sent));
      expect(find.text('1 stay'), findsOneWidget);
      expect(tester.widget<FilterChip>(chip).selected, isTrue);
      expect(announcements, [updatingResultsLabel]);

      // A screen opened above before the answer (a failure this time).
      answer = Completer();
      await tester.tap(chip);
      await tester.pump();
      expect(announcements, [updatingResultsLabel, updatingResultsLabel]);
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Above')),
              ),
            ),
      );
      await tester.pumpAndSettle();
      answer.completeError(_transient.first.$2);
      await tester.pumpAndSettle();
      expect(announcements, [updatingResultsLabel, updatingResultsLabel]);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(find.text(errorMessage(_transient.first.$2)), findsOneWidget);
      expect(announcements, [updatingResultsLabel, updatingResultsLabel]);

      // On the page again, the next re-search is announced as before.
      answer = Completer()..complete([_stay('free', 'free')]);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(announcements.last, '1 stay');
    });
  });

  group('cars page, "Free cancellation only" specifics', () {
    final free = finders.chip('Free cancellation only');
    final retryButton = finders.action('Retry', kind: finders.ActionKind.quiet);

    Future<CarsPage> pumpCars(
      WidgetTester tester,
      FakeCarsRepository repository, {
      DateTime Function()? clock,
    }) async {
      size(tester, height: 3200);
      cars = repository;
      final services = testServices(
        await testSession(),
        cars: repository,
        today: _carNow,
      );
      final page = CarsPage(
        repository: repository,
        clock: clock ?? services.clock,
      );
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(body: page),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search cars'));
      await tester.pumpAndSettle();
      return page;
    }

    testWidgets('the chip is sent as refundable=true and the listed cars '
        'follow the value they were searched with', (tester) async {
      final waiting = Completer<List<Offer>>();
      var round = 0;
      await pumpCars(
        tester,
        FakeCarsRepository((request) async {
          if (round++ == 0) return [carOffer, _prepaidCar];
          return waiting.future;
        }),
      );
      expect(cars.searches.single.refundable, isFalse);
      expect(
        cars.searches.single.toQuery().keys,
        isNot(contains('refundable')),
      );

      await tester.ensureVisible(free);
      await tester.tap(free);
      await tester.pump();
      expect(cars.searches, hasLength(2));
      expect(cars.searches.last.refundable, isTrue);
      expect(cars.searches.last.toQuery()['refundable'], 'true');
      // The device re-check follows the listed search, not the chip: the
      // prepaid car stays listed (dimmed) until the server answers.
      expect(tester.widget<FilterChip>(free).selected, isTrue);
      expect(find.text('Prepaid Compact'), findsOneWidget);
      expect(find.text('2 cars'), findsOneWidget);

      waiting.complete([carOffer]);
      await tester.pumpAndSettle();
      expect(find.text('1 car'), findsOneWidget);
      expect(find.text('Prepaid Compact'), findsNothing);

      // A new search from the form keeps the chip and sends it again.
      round = 0;
      await carSearch.openTicket(tester);
      await tester.ensureVisible(find.text('Search cars'));
      await tester.tap(find.text('Search cars'));
      await tester.pumpAndSettle();
      expect(cars.searches.last.refundable, isTrue);
      // The server kept a prepaid rate (an older server): the device check
      // of the listed free search still leaves it out.
      expect(find.text('Prepaid Compact'), findsNothing);
      expect(find.text('1 car'), findsOneWidget);
    });

    testWidgets('a Retry-After answer holds Retry with a countdown; the '
        'chip ignores toggles meanwhile, then Retry works', (tester) async {
      var round = 0;
      await pumpCars(
        tester,
        FakeCarsRepository((request) async {
          round++;
          if (round == 2) {
            throw TravelFailure.fromResponse(429, {
              'error': {'code': 'RATE_LIMITED', 'message': 'x'},
            }, retryAfter: '3');
          }
          return [carOffer, if (!request.refundable) _prepaidCar];
        }),
      );
      await tester.ensureVisible(free);
      final node = Focus.of(tester.element(find.text('Free cancellation only')))
        ..requestFocus();
      await tester.pump();
      await tester.tap(free);
      await tester.pump();
      await tester.pump();

      expect(tester.widget<FilterChip>(free).selected, isFalse);
      expect(find.text('2 cars'), findsOneWidget);
      expect(find.text('Prepaid Compact'), findsOneWidget);
      expect(node.hasPrimaryFocus, isTrue);
      expect(retryButton, findsOneWidget);
      expect(tester.widget<TextButton>(retryButton).onPressed, isNull);
      expect(find.text('Try again in 3 seconds.'), findsWidgets);
      // The announcing copy of the wait sits with the failed filter.
      expect(
        find.descendant(
          of: find.byType(FilterSearchFailure),
          matching: find.text('Try again in 3 seconds.'),
        ),
        findsOneWidget,
      );

      // A toggle during the wait sends nothing and leaves the chip as it is.
      await tester.tap(free);
      await tester.pump();
      expect(cars.searches, hasLength(2));
      expect(tester.widget<FilterChip>(free).selected, isFalse);

      await tester.pump(const Duration(seconds: 4));
      expect(tester.widget<TextButton>(retryButton).onPressed, isNotNull);
      // Activated from the keyboard with focus on Retry, so the check below
      // proves focus comes back to the finders.chip (independent review).
      await _activateWithFocus(tester, retryButton, via: 'Sort');
      await tester.pumpAndSettle();
      expect(cars.searches, hasLength(3));
      expect(cars.searches.last.refundable, isTrue);
      expect(tester.widget<FilterChip>(free).selected, isTrue);
      expect(find.text('1 car'), findsOneWidget);
      expect(retryButton, findsNothing);
      expect(node.hasPrimaryFocus, isTrue);
    });

    testWidgets('after a failed re-search, Show more keeps paging the listed '
        'search', (tester) async {
      var failNext = false;
      await pumpCars(
        tester,
        FakeCarsRepository(null, (request, cursor) async {
          if (failNext) {
            failNext = false;
            throw const TravelFailure('offline', uncertain: true);
          }
          if (cursor == null) {
            return OfferPage(
              items: [carOffer, _prepaidCar],
              nextCursor: 'synthetic-page-2',
            );
          }
          return OfferPage(
            items: [carOfferWith(id: 'car-second', title: 'Second Page Car')],
            nextCursor: null,
          );
        }),
      );
      failNext = true;
      await tester.ensureVisible(free);
      await tester.tap(free);
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(free).selected, isFalse);
      expect(find.text('Show more cars'), findsOneWidget);

      await tester.ensureVisible(find.text('Show more cars'));
      await tester.tap(find.text('Show more cars'));
      await tester.pumpAndSettle();
      expect(cars.cursors, [null, null, 'synthetic-page-2']);
      expect(cars.searches.last.refundable, isFalse);
      expect(find.text('Second Page Car'), findsOneWidget);
      expect(find.text('3 cars'), findsOneWidget);
      // Loading the next page clears the failed filter's message.
      expect(retryButton, findsNothing);
    });

    testWidgets('a re-search started while Show more loads drops that late '
        'page', (tester) async {
      final late = Completer<OfferPage>();
      await pumpCars(
        tester,
        FakeCarsRepository(null, (request, cursor) async {
          if (cursor != null) return late.future;
          return OfferPage(
            items: [carOffer, if (!request.refundable) _prepaidCar],
            nextCursor: request.refundable ? null : 'synthetic-page-2',
          );
        }),
      );
      await tester.ensureVisible(find.text('Show more cars'));
      await tester.tap(find.text('Show more cars'));
      await tester.pump();
      expect(find.bySemanticsLabel('Loading more cars'), findsOneWidget);

      await tester.ensureVisible(free);
      await tester.tap(free);
      await tester.pumpAndSettle();
      expect(find.text('1 car'), findsOneWidget);
      late.complete(
        OfferPage(
          items: [carOfferWith(id: 'car-late', title: 'Late Page Car')],
          nextCursor: null,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Late Page Car'), findsNothing);
      expect(find.text('1 car'), findsOneWidget);
      expect(find.text('Show more cars'), findsNothing);
    });

    testWidgets('when the entered pick-up has become past, the toggle sends '
        'nothing and the chip goes back', (tester) async {
      var now = _carNow;
      await pumpCars(
        tester,
        FakeCarsRepository(
          (request) async => [carOffer, if (!request.refundable) _prepaidCar],
        ),
        clock: () => now,
      );
      expect(cars.searches, hasLength(1));
      // The default pick-up is 30 days ahead; the page stays open longer.
      now = now.add(const Duration(days: 40));
      await tester.ensureVisible(free);
      await tester.tap(free);
      await tester.pumpAndSettle();
      expect(cars.searches, hasLength(1));
      expect(tester.widget<FilterChip>(free).selected, isFalse);
      expect(find.text('2 cars'), findsOneWidget);
      expect(find.text('Prepaid Compact'), findsOneWidget);
      expect(retryButton, findsNothing);
    });
  });

  // PM decision 46 at accessibility text sizes (independent review): the
  // Search button read "Searching …" while a filter re-search ran, and at
  // large text that longer label wrapped onto another line, so the taller
  // button pushed the chip the traveler had just tapped down the screen
  // (32 to 50 pt). A filter re-search now keeps the label; a search from the
  // form still says "Searching …". The hotels Guests field also overflowed
  // at these sizes.
  group('at large text sizes', () {
    for (final (scale, width) in const [(3.1, 375.0), (2.6, 360.0)]) {
      for (final name in const ['hotels', 'flights', 'cars']) {
        testWidgets('$name at ${scale}x, $width pt wide: the chip stays put '
            'while updating, after the failure and after Retry, and only a '
            'search from the form says "Searching"', (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 9000);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          // Two results either way, so the count heading above the chip
          // reads the same in every state (a new count may wrap differently
          // at these sizes, which is not what is measured here).
          List<Offer> listFor(bool refundable) => switch (name) {
            'hotels' => [
              _stay('free', 'free'),
              refundable ? _stay('free-2', 'free') : _stay('late', 'late'),
            ],
            'flights' => [
              _fare('free', 'free'),
              refundable ? _fare('free-2', 'free') : _fare('late', 'late'),
            ],
            _ => [
              carOffer,
              refundable
                  ? carOfferWith(id: 'car-free-2', title: 'Free Compact')
                  : _prepaidCar,
            ],
          };
          Completer<List<Offer>>? held;
          var searches = 0;
          Future<List<Offer>> answer(bool refundable) async {
            searches++;
            return held?.future ?? listFor(refundable);
          }

          final hotels = FakeHotelsRepository((s) => answer(s.refundable));
          final flights = FakeFlightsRepository((s) => answer(s.refundable));
          final carsRepository = FakeCarsRepository(
            (r) => answer(r.refundable),
          );
          final services = testServices(
            await testSession(),
            hotels: hotels,
            flights: flights,
            cars: carsRepository,
            today: _carNow,
          );
          final page =
              switch (name) {
                    'hotels' => HotelsPage(
                      repository: hotels,
                      clock: () => DateTime(2027, 1, 7, 9),
                    ),
                    'flights' => FlightsPage(
                      repository: flights,
                      clock: () => DateTime(2027, 1, 7, 9),
                    ),
                    _ => CarsPage(
                      repository: carsRepository,
                      clock: services.clock,
                    ),
                  }
                  as Widget;
          await tester.pumpWidget(
            TestApp(
              services: services,
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: Scaffold(body: page),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          if (name == 'hotels') {
            await hotelSearch.enterDestination(tester, 'Belize');
          }
          final idle = 'Search $name';
          final busy = 'Searching $name';
          final searchButton = find.ancestor(
            of: find.text(idle),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          );

          // Allowed: a search from the form says "Searching …".
          held = Completer();
          await tester.tap(find.text(idle));
          await tester.pump();
          expect(find.text(busy), findsOneWidget);
          held.complete(listFor(false));
          held = null;
          await tester.pumpAndSettle();
          expect(searches, 1);

          final chipLabel = name == 'cars'
              ? 'Free cancellation only'
              : 'Refundable only';
          final chip = finders.chip(chipLabel);
          // Focus stays on the chip throughout (Retry hands it back), so its
          // focus outline is the same in every state compared.
          final node = Focus.of(tester.element(find.text(chipLabel)))
            ..requestFocus();
          await tester.pumpAndSettle();
          final before = tester.getRect(chip);
          final driver = switch (name) {
            'hotels' => hotelSearch as SearchDriver,
            'flights' => flightSearch,
            _ => carSearch,
          };
          await driver.openTicket(tester, settle: false);
          final searchHeight = tester.getSize(searchButton).height;
          await driver.closeTicket(tester, settle: false);

          held = Completer();
          await tester.tap(chip);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.bySemanticsLabel(updatingResultsLabel), findsOneWidget);
          // Denied: the filter re-search does not relabel Search, which keeps
          // its height, so the chip keeps its place.
          await driver.openTicket(tester, settle: false);
          expect(find.text(busy), findsNothing);
          expect(
            tester.widget<ButtonStyleButton>(searchButton).onPressed,
            isNull,
          );
          expect(tester.getSize(searchButton).height, searchHeight);
          await driver.closeTicket(tester, settle: false);
          final updating = tester.getRect(chip);
          _expectSamePlace(updating, before, 'while updating');

          held.completeError(_transient.first.$2);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.text(errorMessage(_transient.first.$2)), findsOneWidget);
          expect(tester.getRect(chip), before, reason: 'after the failure');

          held = Completer();
          final retryButton = finders.action(
            'Retry',
            kind: finders.ActionKind.quiet,
          );
          await tester.tap(retryButton);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.text(busy), findsNothing);
          expect(tester.getRect(chip), updating, reason: 'Retry updating');

          held.complete(listFor(true));
          held = null;
          await tester.pumpAndSettle();
          expect(searches, 3);
          expect(tester.widget<FilterChip>(chip).selected, isTrue);
          expect(tester.getRect(chip), updating, reason: 'after Retry');
          // PM decision 134 (1): a touch Retry gives focus back to the page.
          expect(node.hasPrimaryFocus, isFalse);
          await driver.openTicket(tester);
          expect(find.text(idle), findsOneWidget);
        });
      }
    }
  });
}
