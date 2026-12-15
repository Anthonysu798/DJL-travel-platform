// Round R7 (PM decision 127, items 1, 6 and 8, with decisions 120 and 125
// (5) still in force), on the golden devices' screens (iPhone 17 Pro 402 x
// 874 pt, the Android phone 411 x 914 dp) with Geist loaded:
//
// * Item 1: the receipt's refresh failure notice docks at the bottom over
//   the page, inset by the page margins above the home indicator or the
//   navigation bar. The title, the ledger and everything under them stay
//   where they are while it enters, shows and leaves, with animations on
//   and off, at 100% and 200% on both platforms and at iOS AX5 (310%). The
//   page gains room under its end so Booking help scrolls clear of it, and
//   gives the room back without moving under the reader. It is announced
//   once, read after the page, and keeps its 44 pt / 48 dp Retry. A
//   receipt without a failure has no docked notice and no extra room; the
//   cancellation request's notice stays in place.
// * Decision 125 (5): the pending refresh keeps its schedule while the
//   notice shows, and the notice leaves only when a read succeeds.
// * Item 6: on flight results a first-search failure sits under the same
//   reserved updating slot as on hotels and cars.
// * Item 8: once the closing quote sheet's route is gone, nothing on the
//   receipt moves.
//
// The docked notice is found by its key's value (receipt_parts.dart's
// receiptRefreshNoticeKey), so this file also runs against the R6 build
// for the failing-first log.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/features/trips/presentation/widgets/cancellation_sheet.dart';
import 'package:djl_travel/features/trips/presentation/widgets/receipt_parts.dart';
import 'package:djl_travel/shared/widgets/filter_refresh.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/text_scan.dart';
import 'trips/trip_fixtures.dart';

/// A golden device's screen: logical size, safe areas and platform.
class _Device {
  const _Device(this.name, this.size, this.top, this.bottom, this.platform);

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;

  bool get ios => platform == TargetPlatform.iOS;

  /// The least Retry target on this platform.
  double get target => ios ? DjlSpace.targetIos : DjlSpace.targetAndroid;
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

/// The sizes the receipt rules are read at: 100% and 200% on both
/// platforms, and AX5 (310%) on the iPhone.
const _sizes = <(_Device, double)>[
  (_iPhone, 1),
  (_iPhone, 2),
  (_iPhone, 3.1),
  (_android, 1),
  (_android, 2),
];

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => 'animations ${reduced ? 'off' : 'on'}';

DateTime _now() => DateTime(2027, 1, 7, 9);

const _offline = TravelFailure('offline', uncertain: true);
const _interrupted =
    'Connection interrupted. Check your connection and try again.';
const _rateLimited = TravelFailure(
  'rate_limited',
  status: 429,
  retryAfter: Duration(seconds: 6),
);
const _tooMany = 'Too many attempts.';

/// A 503 from the travel partner with Retry-After: the longest refresh
/// failure, its sentence and its countdown.
const _partnerWaiting = TravelFailure(
  'provider_unavailable',
  status: 503,
  uncertain: true,
  retryAfter: Duration(seconds: 30),
);

/// The docked notice, by the value of receiptRefreshNoticeKey.
const _dockKey = ValueKey('receipt-refresh-notice');

/// The most of the screen's height the docked notice takes (DockedNotice
/// .share; the PM's "for example 40%").
const _share = .4;

/// The app as these tests drive it: the production router and the app's own
/// theme with its page transitions, and the reader's motion setting.
class _App extends StatelessWidget {
  const _App({
    required this.services,
    super.key,
    required this.home,
    required this.platform,
    required this.reduced,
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

/// The reads of a receipt, each held until the test answers it.
class _Reads {
  final held = <Completer<Trip>>[];

  Future<Trip> get(String id) {
    final read = Completer<Trip>();
    held.add(read);
    return read.future;
  }

  /// Answers the latest read with [trip].
  void answer(Trip trip) => held.last.complete(trip);

  /// Fails the latest read with [problem].
  void fail(Object problem) => held.last.completeError(problem);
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

/// Opens [route] on [device] at [scale] text over a plain page, with
/// [services].
Future<void> _push(
  WidgetTester tester,
  _Device device,
  AppServices services,
  AppRoute<Object?> route, {
  double scale = 1,
  bool reduced = false,
}) async {
  await tester.runAsync(loadBrandFonts);
  _view(tester, device, scale);
  await tester.pumpWidget(
    _App(
      // A fresh app for each push, so the page under it is on screen.
      key: UniqueKey(),
      services: services,
      platform: device.platform,
      reduced: reduced,
      home: const Scaffold(body: Center(child: Text('Under the page'))),
    ),
  );
  AppNavigator.push(tester.element(find.text('Under the page')), route);
  await tester.pumpAndSettle();
}

/// Opens the receipt for [initial] on [device], every read answered by
/// [trips] (held by a fresh [_Reads] when null).
Future<void> _open(
  WidgetTester tester,
  _Device device,
  Trip initial, {
  _Reads? reads,
  double scale = 1,
  bool reduced = false,
  FakeTripsRepository? trips,
}) async {
  final session = await testSession(signedInAs: 'traveler_A');
  await _push(
    tester,
    device,
    testServices(
      session,
      trips: trips ?? FakeTripsRepository(onGet: (reads ?? _Reads()).get),
    ),
    ReceiptRoute(initial),
    scale: scale,
    reduced: reduced,
  );
}

/// Pumps [frames] frames of 16 ms, checking [check] after each.
Future<void> _frames(
  WidgetTester tester,
  int frames,
  void Function(int frame) check,
) async {
  for (var frame = 0; frame < frames; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
    check(frame);
  }
}

Finder get _dock => find.byKey(_dockKey);

/// The notice docked at the bottom of the receipt.
Finder get _docked =>
    find.descendant(of: _dock, matching: find.byType(InlineNotice));

Finder get _title => find.text('The Harbourfront');

/// The ledger: the ticket's money stub.
Finder get _ledger => find.byType(ReceiptStub);

/// The ticket document the title sits in.
Finder get _ticket =>
    find.ancestor(of: _title, matching: find.byType(DjlDocument)).first;

/// The Cancellation document.
Finder get _cancellation => find
    .ancestor(of: find.text('Cancellation'), matching: find.byType(DjlDocument))
    .first;

Finder get _retry => find.widgetWithText(TextButton, 'Retry');

double _top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

/// The receipt page's own scroll position.
ScrollPosition _page(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position;

/// The room under the receipt's last content: its bottom padding past the
/// usual end (32 pt) and the bottom safe inset.
double _room(WidgetTester tester, _Device device) {
  final padding =
      tester.widget<ListView>(find.byType(ListView)).padding! as EdgeInsets;
  return padding.bottom - DjlSpace.xxl - device.bottom;
}

/// The docked notice's box on screen.
Rect _dockRect(WidgetTester tester) => tester.getRect(_dock);

/// The opacity the docked notice is drawn at.
double _opacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find.descendant(of: _dock, matching: find.byType(FadeTransition)).first,
    )
    .opacity
    .value;

/// The trip a pending purchase's receipt opens with: payment authorized,
/// confirmation pending (refreshed every 4 seconds).
Trip _pending() => stayTrip(status: 'pending', paymentStatus: 'authorized');

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  _dockTests();
  _placementTests();
  _deniedTests();
  _readerTests();
  _scheduleTests();
  _roomTests();
  _sheetGoneTests();
  _flightSlotTests();
}

// ---------------------------------------------------------------------------
// Item 1: the notice docks, and nothing above it moves.
// ---------------------------------------------------------------------------

void _dockTests() {
  group(
    'decision 127 (1): the refresh failure notice never moves the page',
    () {
      for (final (device, scale) in _sizes) {
        for (final reduced in const [false, true]) {
          testWidgets('${device.name} at ${_pct(scale)}, ${_motion(reduced)}: '
              'the title and the ledger stay where the receipt without a '
              'failure has them, through the notice\'s entry and its exit', (
            tester,
          ) async {
            final reads = _Reads();
            await _open(
              tester,
              device,
              stayTrip(),
              reads: reads,
              scale: scale,
              reduced: reduced,
            );
            // The first read is on its way: the receipt without a failure.
            expect(_docked, findsNothing);
            final title = _top(tester, _title);
            final ledger = _top(tester, _ledger);
            void still(String when) {
              expect(_top(tester, _title), title, reason: '$when: the title');
              expect(
                _top(tester, _ledger),
                ledger,
                reason: '$when: the ledger',
              );
            }

            reads.fail(_offline);
            await _frames(
              tester,
              30,
              (frame) => still('entering, frame $frame'),
            );
            await tester.pumpAndSettle();
            still('docked');
            expect(_docked, findsOneWidget);
            expect(
              find.descendant(of: _dock, matching: find.text(_interrupted)),
              findsOneWidget,
            );
            expect(_opacity(tester), 1);

            // Retry; the read succeeds and the notice leaves.
            await tester.ensureVisible(_retry);
            await tester.pumpAndSettle();
            final retried = _top(tester, _title);
            await tester.tap(_retry);
            await tester.pump();
            expect(reads.held, hasLength(2));
            reads.answer(stayTrip());
            await _frames(tester, 30, (frame) {
              expect(
                _top(tester, _title),
                retried,
                reason: 'leaving, frame $frame: the title',
              );
            });
            await tester.pumpAndSettle();
            expect(_docked, findsNothing);
            expect(find.text(_interrupted), findsNothing);
            expect(_top(tester, _title), retried);
            expect(tester.takeException(), isNull);
          });
        }
      }

      for (final device in _devices) {
        for (final reduced in const [false, true]) {
          testWidgets('${device.name}, ${_motion(reduced)}: scrolled to the '
              'end, the room the notice brings moves nothing above the '
              'reader', (tester) async {
            final reads = _Reads();
            await _open(
              tester,
              device,
              stayTrip(),
              reads: reads,
              reduced: reduced,
            );
            final page = _page(tester);
            page.jumpTo(page.maxScrollExtent);
            await tester.pumpAndSettle();
            final help = _top(tester, find.byType(BookingHelp));
            final cancellation = _top(tester, _cancellation);
            final pixels = page.pixels;
            reads.fail(_offline);
            await _frames(tester, 30, (frame) {
              expect(
                _top(tester, find.byType(BookingHelp)),
                help,
                reason: 'frame $frame: Booking help moved',
              );
              expect(
                _top(tester, _cancellation),
                cancellation,
                reason: 'frame $frame: the Cancellation document moved',
              );
            });
            await tester.pumpAndSettle();
            expect(page.pixels, pixels);
            expect(_top(tester, find.byType(BookingHelp)), help);
            expect(_docked, findsOneWidget);
          });
        }
      }

      for (final device in _devices) {
        for (final reduced in const [false, true]) {
          testWidgets('${device.name}, ${_motion(reduced)}: it enters with the '
              'notice rise and fade and leaves with a softer fade (cuts with '
              'animations off)', (tester) async {
            final reads = _Reads();
            await _open(
              tester,
              device,
              stayTrip(),
              reads: reads,
              reduced: reduced,
            );
            double rise() => tester
                .widget<Transform>(
                  find
                      .descendant(of: _dock, matching: find.byType(Transform))
                      .first,
                )
                .transform
                .getTranslation()
                .y;
            reads.fail(_offline);
            await tester.pump();
            await tester.pump();
            if (reduced) {
              expect(_opacity(tester), 1);
              expect(rise(), 0);
            } else {
              await tester.pump(const Duration(milliseconds: 40));
              expect(_opacity(tester), inExclusiveRange(0, 1));
              expect(rise(), inExclusiveRange(0, DjlMotion.rise));
              await tester.pump(DjlMotion.errorIn);
              expect(_opacity(tester), 1);
              expect(rise(), 0);
            }
            await tester.tap(_retry);
            await tester.pump();
            reads.answer(stayTrip());
            await tester.pump();
            await tester.pump();
            if (reduced) {
              expect(_docked, findsNothing);
            } else {
              await tester.pump(const Duration(milliseconds: 70));
              expect(_docked, findsOneWidget);
              expect(_opacity(tester), inExclusiveRange(0, 1));
              // Inert while it leaves: no Retry to tap, nothing to read.
              expect(_retry.hitTestable(), findsNothing);
              await tester.pump(DjlMotion.exit);
              expect(_docked, findsNothing);
            }
          });
        }
      }

      testWidgets('a failure, a success and a failure again while it leaves '
          'leave it fully shown, never stuck half-visible', (tester) async {
        final reads = _Reads();
        await _open(tester, _iPhone, stayTrip(), reads: reads);
        reads.fail(_offline);
        await tester.pumpAndSettle();
        expect(_opacity(tester), 1);
        await tester.tap(_retry);
        await tester.pump();
        reads.answer(stayTrip());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 60));
        // Mid-exit: fading, and inert.
        expect(_opacity(tester), inExclusiveRange(0, 1));
        expect(_retry.hitTestable(), findsNothing);
        // Refresh status reads again; it fails.
        await tester.tap(find.text('Refresh status'));
        await tester.pump();
        expect(reads.held, hasLength(3));
        reads.fail(_offline);
        await tester.pumpAndSettle();
        expect(_docked, findsOneWidget);
        expect(_opacity(tester), 1);
        expect(_retry.hitTestable(), findsOneWidget);
        // And a success after it takes it away for good.
        await tester.tap(_retry);
        await tester.pump();
        reads.answer(stayTrip());
        await tester.pumpAndSettle();
        expect(_docked, findsNothing);
      });

      for (final device in _devices) {
        testWidgets('${device.name}: the cancellation request\'s refusal stays '
            'in place under "Review cancellation", not docked', (tester) async {
          await _open(
            tester,
            device,
            stayTrip(),
            trips: FakeTripsRepository(
              onGet: (_) async => stayTrip(),
              onCancellationQuote: (_) async =>
                  throw const TravelFailure('not_cancellable', status: 409),
            ),
          );
          await tester.scrollUntilVisible(
            find.text('Review cancellation'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Review cancellation'));
          await tester.pumpAndSettle();
          final notice = find.byType(InlineNotice);
          expect(notice, findsOneWidget);
          expect(
            find.descendant(of: _cancellation, matching: notice),
            findsOneWidget,
          );
          expect(_docked, findsNothing);
          expect(
            _top(tester, notice),
            greaterThan(
              tester.getBottomLeft(find.text('Review cancellation')).dy,
            ),
          );
        });
      }
    },
  );
}

// ---------------------------------------------------------------------------
// Item 1: where it docks, its room, its size and its Retry.
// ---------------------------------------------------------------------------

void _placementTests() {
  group('decision 127 (1): the docked notice\'s place and room', () {
    for (final (device, scale) in _sizes) {
      testWidgets('${device.name} at ${_pct(scale)}: inset by the page '
          'margins above the bottom safe inset, inside the viewport, at most '
          '40% of the screen; Booking help scrolls clear of it; Retry keeps '
          'its target; its lines keep the text rules', (tester) async {
        final reads = _Reads();
        await _open(tester, device, stayTrip(), reads: reads, scale: scale);
        reads.fail(_rateLimited);
        await tester.pumpAndSettle();
        expect(_docked, findsOneWidget);
        final dock = _dockRect(tester);
        final ticket = tester.getRect(_ticket);
        // The page's document margins.
        expect(dock.left, ticket.left);
        expect(dock.right, ticket.right);
        // Above the home indicator or the navigation bar, under the bar.
        expect(
          dock.bottom,
          lessThanOrEqualTo(device.size.height - device.bottom),
        );
        expect(
          dock.top,
          greaterThanOrEqualTo(tester.getBottomLeft(find.byType(DjlNavBar)).dy),
        );
        expect(dock.height, lessThanOrEqualTo(device.size.height * _share));
        // The page gains the notice's room under its end.
        expect(_room(tester, device), greaterThanOrEqualTo(dock.height));

        // Its text keeps the rules (decisions 93, 112, 124): no line starts
        // with " · ", no unit split, no word broken.
        final paragraphs = find
            .descendant(of: _dock, matching: find.byType(RichText))
            .evaluate()
            .map((element) => element.renderObject! as RenderParagraph);
        expect(paragraphs, isNotEmpty);
        for (final paragraph in paragraphs) {
          expect(paragraphDefects(paragraph), isEmpty);
          // "6 seconds" is one unit too.
          final text = paragraph.text.toPlainText();
          final lineOf = drawnLineOf(paragraph);
          for (final unit in RegExp(
            r'\d+[  ](?:seconds?|minutes?)',
          ).allMatches(text)) {
            expect(
              lineOf[unit.start],
              lineOf[unit.end - 1],
              reason: '"${unit[0]}" split in "$text"',
            );
          }
        }

        // Retry is reachable (inside the notice's own scroll at large
        // text) and keeps its platform's target.
        await tester.ensureVisible(_retry);
        await tester.pumpAndSettle();
        final retry = tester.getSize(_retry);
        expect(retry.width, greaterThanOrEqualTo(device.target));
        expect(retry.height, greaterThanOrEqualTo(device.target));
        expect(_retry.hitTestable(), findsOneWidget);
        // Held while the Retry-After wait runs, as before.
        expect(tester.widget<TextButton>(_retry).onPressed, isNull);

        // The last content scrolls clear of it, closed and open.
        final page = _page(tester);
        page.jumpTo(page.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byType(BookingHelp)).bottom,
          lessThanOrEqualTo(_dockRect(tester).top),
        );
        await tester.tap(find.text('Booking help'));
        await tester.pumpAndSettle();
        page.jumpTo(page.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byType(BookingHelp)).bottom,
          lessThanOrEqualTo(_dockRect(tester).top),
        );
        for (var second = 0; second < 7; second++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('iOS at AX5: a sentence taller than its cap scrolls inside '
        'the notice, which keeps the page a usable area', (tester) async {
      final reads = _Reads();
      await _open(tester, _iPhone, stayTrip(), reads: reads, scale: 3.1);
      reads.fail(_partnerWaiting);
      await tester.pumpAndSettle();
      final dock = _dockRect(tester);
      expect(
        dock.height,
        moreOrLessEquals(_iPhone.size.height * _share, epsilon: 1),
      );
      final inner = tester
          .state<ScrollableState>(
            find.descendant(of: _dock, matching: find.byType(Scrollable)),
          )
          .position;
      expect(inner.maxScrollExtent, greaterThan(0));
      // The page keeps a usable area between its bar and the notice.
      final bar = tester.getBottomLeft(find.byType(DjlNavBar)).dy;
      expect(dock.top - bar, greaterThan(_iPhone.size.height * .4));
      // The rest of the notice, its countdown and Retry, scroll into it.
      await tester.ensureVisible(_retry);
      await tester.pumpAndSettle();
      expect(inner.pixels, greaterThan(0));
      expect(_retry.hitTestable(), findsOneWidget);
      expect(tester.getRect(_retry).bottom, lessThanOrEqualTo(dock.bottom));
      // Its lines keep the text rules, "30 seconds" whole.
      for (final paragraph
          in find
              .descendant(of: _dock, matching: find.byType(RichText))
              .evaluate()
              .map((element) => element.renderObject! as RenderParagraph)) {
        expect(paragraphDefects(paragraph), isEmpty);
      }
      expect(
        find.descendant(
          of: _dock,
          matching: keptText('Try again in 30 seconds.'),
        ),
        findsOneWidget,
      );
      for (var second = 0; second < 31; second++) {
        await tester.pump(const Duration(seconds: 1));
      }
    });
  });
}

// ---------------------------------------------------------------------------
// Item 1, denied: no failure, no notice and no room.
// ---------------------------------------------------------------------------

void _deniedTests() {
  group('decision 127 (1): a receipt without a failure', () {
    for (final (device, scale) in _sizes) {
      testWidgets('${device.name} at ${_pct(scale)}: no docked notice and no '
          'extra room under the page', (tester) async {
        await _open(
          tester,
          device,
          stayTrip(),
          scale: scale,
          trips: FakeTripsRepository(onGet: (_) async => stayTrip()),
        );
        expect(find.byType(InlineNotice), findsNothing);
        expect(_docked, findsNothing);
        if (_dock.evaluate().isNotEmpty) {
          expect(tester.getSize(_dock), Size.zero);
        }
        expect(_room(tester, device), 0);
      });
    }
  });
}

// ---------------------------------------------------------------------------
// Item 1: screen readers: announced once, read after the page.
// ---------------------------------------------------------------------------

void _readerTests() {
  group('decision 127 (1): the docked notice to a screen reader', () {
    for (final device in _devices) {
      testWidgets('${device.name}: announced once when it appears (iOS '
          'through an announcement, TalkBack through its polite live '
          'region), never on the countdown\'s ticks', (tester) async {
        final semantics = tester.ensureSemantics();
        final reads = _Reads();
        await _open(tester, device, stayTrip(), reads: reads);
        tester.takeAnnouncements();
        reads.fail(_rateLimited);
        await tester.pumpAndSettle();
        final said = tester.takeAnnouncements().map((a) => a.message).toList();
        expect(said, device.ios ? [_tooMany] : isEmpty);
        // The sentence is the notice's polite live region; the countdown's
        // node keeps its fixed label, so a tick is never announced.
        final sentence = tester.getSemantics(
          find.descendant(of: _dock, matching: find.text(_tooMany)),
        );
        expect(
          sentence.getSemanticsData().flagsCollection.isLiveRegion,
          isTrue,
        );
        expect(sentence.label, _tooMany);
        final wait = find.descendant(
          of: _dock,
          matching: find.bySemanticsLabel('Retry paused'),
        );
        expect(wait, findsOneWidget);
        final value = tester.getSemantics(wait).value;
        for (var second = 0; second < 3; second++) {
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeAnnouncements(), isEmpty, reason: 'tick $second');
          expect(tester.getSemantics(wait).label, 'Retry paused');
          expect(
            tester
                .getSemantics(
                  find.descendant(of: _dock, matching: find.text(_tooMany)),
                )
                .label,
            _tooMany,
          );
        }
        expect(tester.getSemantics(wait).value, isNot(value));
        for (var second = 0; second < 4; second++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(tester.takeAnnouncements(), isEmpty);
        semantics.dispose();
      });

      testWidgets('${device.name}: read after the page, Retry last, with '
          'its label', (tester) async {
        final semantics = tester.ensureSemantics();
        final reads = _Reads();
        await _open(tester, device, stayTrip(), reads: reads);
        reads.fail(_offline);
        await tester.pumpAndSettle();
        final order = tester.semantics
            .simulatedAccessibilityTraversal()
            .toList();
        final sentence = tester.getSemantics(
          find.descendant(of: _dock, matching: find.text(_interrupted)),
        );
        final retry = tester.getSemantics(_retry);
        final title = tester.getSemantics(_title);
        final reference = tester.getSemantics(find.text('Booking reference'));
        expect(order, contains(sentence));
        expect(order.indexOf(title), lessThan(order.indexOf(sentence)));
        expect(order.indexOf(reference), lessThan(order.indexOf(sentence)));
        expect(order.indexOf(sentence), lessThan(order.indexOf(retry)));
        // Nothing of the page is read after the notice.
        expect(order.last, retry);
        expect(order.indexOf(retry) - order.indexOf(sentence), 1);
        expect(retry.label, 'Retry');
        expect(retry.getSemanticsData().flagsCollection.isButton, isTrue);
        semantics.dispose();
      });
    }
  });
}

// ---------------------------------------------------------------------------
// Decision 125 (5) with the docked notice.
// ---------------------------------------------------------------------------

void _scheduleTests() {
  group('decision 125 (5) with the docked notice', () {
    for (final device in _devices) {
      for (final reduced in const [false, true]) {
        testWidgets('${device.name}, ${_motion(reduced)}: after a failed '
            'refresh the next scheduled read still runs; the notice stays, '
            'unannounced again, until a read succeeds', (tester) async {
          final semantics = tester.ensureSemantics();
          final reads = _Reads();
          await _open(
            tester,
            device,
            _pending(),
            reads: reads,
            reduced: reduced,
          );
          tester.takeAnnouncements();
          reads.fail(_offline);
          await tester.pump();
          await tester.pump();
          expect(_docked, findsOneWidget);
          final title = _top(tester, _title);
          expect(
            tester.takeAnnouncements().map((a) => a.message),
            device.ios ? [_interrupted] : isEmpty,
          );

          // The schedule goes on: the next read 4 seconds later.
          await tester.pump(const Duration(seconds: 4));
          expect(reads.held, hasLength(2));
          expect(_docked, findsOneWidget);
          expect(_retry, findsOneWidget);
          reads.fail(_offline);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(_docked, findsOneWidget);
          expect(tester.takeAnnouncements(), isEmpty);

          await tester.pump(const Duration(seconds: 4));
          expect(reads.held, hasLength(3));
          expect(_docked, findsOneWidget);
          reads.answer(_pending());
          await tester.pump();
          await tester.pump();
          // It leaves with its exit (a cut with animations off).
          await tester.pump(DjlMotion.exit);
          expect(_docked, findsNothing);
          expect(_top(tester, _title), title);

          // And the schedule keeps going.
          await tester.pump(const Duration(seconds: 4));
          expect(reads.held, hasLength(4));
          reads.answer(_pending());
          await tester.pump();
          semantics.dispose();
        });
      }
    }
  });
}

// ---------------------------------------------------------------------------
// Item 1: the room is given back without moving the page.
// ---------------------------------------------------------------------------

void _roomTests() {
  group('decision 127 (1): the room the notice leaves behind', () {
    for (final device in _devices) {
      for (final reduced in const [false, true]) {
        testWidgets('${device.name}, ${_motion(reduced)}: at the end of the '
            'page, the page does not move when the notice leaves; the room '
            'goes as the reader scrolls up', (tester) async {
          final reads = _Reads();
          await _open(
            tester,
            device,
            stayTrip(),
            reads: reads,
            reduced: reduced,
          );
          reads.fail(_offline);
          await tester.pumpAndSettle();
          final room = _room(tester, device);
          expect(room, greaterThan(0));
          final page = _page(tester);
          page.jumpTo(page.maxScrollExtent);
          await tester.pumpAndSettle();
          final help = _top(tester, find.byType(BookingHelp));
          await tester.tap(_retry);
          await tester.pump();
          reads.answer(stayTrip());
          await _frames(tester, 30, (frame) {
            expect(
              _top(tester, find.byType(BookingHelp)),
              help,
              reason: 'frame $frame: Booking help moved',
            );
          });
          await tester.pumpAndSettle();
          expect(_docked, findsNothing);
          expect(_top(tester, find.byType(BookingHelp)), help);
          expect(_room(tester, device), greaterThan(0));

          // Scrolling up gives the room back; nothing jumps meanwhile.
          await tester.drag(
            find.byType(Scrollable).first,
            Offset(0, room + 200),
          );
          await tester.pumpAndSettle();
          expect(_room(tester, device), 0);
          final settled = _top(tester, _cancellation);
          await tester.pump(const Duration(milliseconds: 100));
          expect(_top(tester, _cancellation), settled);
        });
      }

      testWidgets('${device.name}: at the top of the page, the room goes with '
          'the notice', (tester) async {
        final reads = _Reads();
        await _open(tester, device, stayTrip(), reads: reads);
        reads.fail(_offline);
        await tester.pumpAndSettle();
        expect(_room(tester, device), greaterThan(0));
        final title = _top(tester, _title);
        await tester.tap(_retry);
        await tester.pump();
        reads.answer(stayTrip());
        await tester.pumpAndSettle();
        expect(_docked, findsNothing);
        expect(_room(tester, device), 0);
        expect(_top(tester, _title), title);
      });
    }
  });
}

// ---------------------------------------------------------------------------
// Item 8: nothing moves once the closing quote sheet is gone.
// ---------------------------------------------------------------------------

void _sheetGoneTests() {
  group('decision 127 (8): nothing on the receipt moves after the closing '
      'quote sheet is gone', () {
    for (final device in _devices) {
      for (final scale in const [1.0, 2.0]) {
        for (final reduced in const [false, true]) {
          testWidgets('${device.name} at ${_pct(scale)}, ${_motion(reduced)}: '
              'from the frame the quote route is gone, the Cancellation '
              'document, the ledger and the refund tracker keep their '
              'positions', (tester) async {
            var current = stayTrip();
            await _open(
              tester,
              device,
              current,
              scale: scale,
              reduced: reduced,
              trips: FakeTripsRepository(
                onGet: (_) async => current,
                onCancellationQuote: (_) async => stayQuote(),
                onCancel: (_, _) async => current = stayTrip(
                  status: 'cancellation_pending',
                  refundStatus: 'pending',
                  version: 2,
                  cancellation: const {'tier': 'none'},
                ),
              ),
            );
            await tester.scrollUntilVisible(
              find.text('Review cancellation'),
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
            await tester.tap(find.text('Review cancellation'));
            await tester.pumpAndSettle();
            final sheet = find.byType(CancellationSheet);
            expect(sheet, findsOneWidget);
            // From 150% the sheet's actions end its scroll (decision 100).
            await tester.ensureVisible(find.text('Confirm cancellation'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Confirm cancellation'));
            var frames = 0;
            while (sheet.evaluate().isNotEmpty && frames < 200) {
              await tester.pump(const Duration(milliseconds: 8));
              frames++;
            }
            expect(sheet, findsNothing, reason: 'the quote route is gone');
            final tracker = find.byType(RefundTracker, skipOffstage: false);
            final ledger = find.byType(ReceiptStub, skipOffstage: false);
            final document = find
                .ancestor(
                  of: find.text('Cancellation', skipOffstage: false),
                  matching: find.byType(DjlDocument, skipOffstage: false),
                )
                .first;
            expect(tracker, findsOneWidget);
            final at = (
              tracker: tester.getRect(tracker),
              ledger: tester.getRect(ledger),
              document: tester.getTopLeft(document),
            );
            void still(String when) {
              expect(tester.getRect(tracker), at.tracker, reason: when);
              expect(tester.getRect(ledger), at.ledger, reason: when);
              expect(tester.getTopLeft(document), at.document, reason: when);
            }

            await _frames(tester, 60, (frame) => still('frame $frame'));
            await tester.pumpAndSettle();
            still('settled');
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}

// ---------------------------------------------------------------------------
// Item 6: flight results space a first-search failure as hotels and cars.
// ---------------------------------------------------------------------------

/// The distance from the bottom of the results' chip row ([filters]) to the
/// top of a failed first search's notice, on [device] at [scale].
Future<double> _noticeOffset(
  WidgetTester tester,
  _Device device,
  double scale,
  String vertical,
) async {
  final session = await testSession();
  final services = testServices(
    session,
    hotels: FakeHotelsRepository((_) async => throw _offline),
    flights: FakeFlightsRepository((_) async => throw _offline),
    cars: FakeCarsRepository((_) async => throw _offline),
  );
  final AppRoute<void> route;
  final Key filters;
  switch (vertical) {
    case 'hotels':
      final search =
          HotelSearchController(repository: services.hotels, clock: _now)
            ..setDestination('Toronto')
            ..chooseRange(
              checkIn: DateTime(2027, 1, 9),
              checkOut: DateTime(2027, 1, 11),
            );
      addTearDown(search.dispose);
      await search.search();
      route = HotelResultsRoute(search);
      filters = const ValueKey('hotel-filters');
    case 'flights':
      final search = FlightSearchController(
        repository: services.flights,
        clock: _now,
      )..chooseDates(depart: DateTime(2027, 1, 10));
      addTearDown(search.dispose);
      await search.search();
      route = FlightResultsRoute(search);
      filters = const ValueKey('flight-filters');
    default:
      final search = CarSearchController(repository: services.cars, clock: _now)
        ..chooseDate(pickup: true, selection: DateTime(2027, 1, 9))
        ..chooseDate(pickup: false, selection: DateTime(2027, 1, 12));
      addTearDown(search.dispose);
      await search.search();
      route = CarResultsRoute(search);
      filters = const ValueKey('car-filters');
  }
  await _push(tester, device, services, route, scale: scale);
  final notice = find.byType(InlineNotice);
  expect(notice, findsOneWidget, reason: '$vertical: the failure notice');
  expect(find.text(_interrupted), findsOneWidget);
  return _top(tester, notice) - tester.getBottomLeft(find.byKey(filters)).dy;
}

void _flightSlotTests() {
  group('decision 127 (6): a first-search failure spaced alike', () {
    for (final (device, scale) in _sizes) {
      testWidgets('${device.name} at ${_pct(scale)}: on flight results the '
          'notice sits under the reserved updating slot, as far below the '
          'chips as on hotel and car results', (tester) async {
        final hotels = await _noticeOffset(tester, device, scale, 'hotels');
        final cars = await _noticeOffset(tester, device, scale, 'cars');
        final flights = await _noticeOffset(tester, device, scale, 'flights');
        expect(hotels, cars);
        expect(flights, hotels);
        // The reserved slot (2 pt) between two 12 pt gaps.
        expect(flights, DjlSpace.sm + 2 + DjlSpace.sm);
        // The slot is the same widget the hotel and car results reserve.
        expect(
          find.byWidgetPredicate(
            (widget) => widget is UpdatingLine && !widget.updating,
          ),
          findsOneWidget,
        );
      });
    }
  });
}
