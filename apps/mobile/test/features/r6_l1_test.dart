// Round R6, lane L1: the receipt, the refund tracker and the cancellation
// (PM decisions 120 and 125, items 5 and 8, with 97 and 124 on the trips
// surfaces), on the golden devices' screens (iPhone 17 Pro 402 x 874 pt,
// the Android phone 411 x 914 dp) with Geist loaded.
//
// * Decision 120: the receipt's status header has one structure across
//   pending, confirmed, failed and cancelled: the "Updated hh:mm" line is
//   always laid out (from the moment the receipt opens), the progress rows
//   keep their count, and the title never moves between states, with
//   animations on and off, at 100% and 200%.
// * Decision 120: from the moment a trip is cancelled the refund tracker
//   carries its "Refunded" row (USD 0.00 until the refund settles): at
//   settle only the amount changes, so the tracker keeps its height and
//   the Cancellation card does not move.
// * Decision 120: the Cancellation document keeps its slot below the
//   ticket in every state, only its content changing; Booking details
//   strike their times as soon as the trip is cancelled, not when the
//   refund settles; the closing cancellation quote sheet stays frozen in
//   its confirmed state until its route is gone.
// * Decision 125 (5): a failed or timed-out refresh never stops the
//   pending refresh, and its notice with Retry stays until a read
//   succeeds; every receipt shows its progress rows.
// * Decisions 97, 124 and 125 (8) at AX5 (310%) on the iPhone and 200% on
//   Android: the progress rows wrap in their text column with their glyph
//   capped at 1.5x, no line starts with " · ", and the "Cancellation"
//   heading and the "Review cancellation" pill keep the 1.5x title cap and
//   never break inside a word.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/features/trips/presentation/widgets/cancellation_sheet.dart';
import 'package:djl_travel/features/trips/presentation/widgets/receipt_parts.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/icons.dart';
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

String _pct(double scale) => '${(scale * 100).round()}%';

/// The app as these tests drive it: the production router and the app's own
/// theme with its page transitions, and the reader's motion setting.
class _App extends StatelessWidget {
  const _App({
    required this.services,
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
}

/// Opens the receipt for [initial] on [device] at [scale] text, over a
/// plain page (as My Trips and checkout open it), with every read held by
/// [reads].
Future<void> _open(
  WidgetTester tester,
  _Device device,
  Trip initial, {
  required _Reads reads,
  double scale = 1,
  bool reduced = false,
  FakeTripsRepository? trips,
}) async {
  await tester.runAsync(loadBrandFonts);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = device.size;
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final session = await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    _App(
      services: testServices(
        session,
        trips: trips ?? FakeTripsRepository(onGet: reads.get),
      ),
      platform: device.platform,
      reduced: reduced,
      home: const Scaffold(body: Center(child: Text('Under the receipt'))),
    ),
  );
  AppNavigator.push(
    tester.element(find.text('Under the receipt')),
    ReceiptRoute(initial),
  );
  await tester.pumpAndSettle();
}

/// The top of the trip's title on screen.
double _titleTop(WidgetTester tester, String title) =>
    tester.getTopLeft(find.text(title)).dy;

/// The status header's height: from the top of the status row to the title.
double _header(WidgetTester tester, String title) =>
    _titleTop(tester, title) -
    tester.getTopLeft(find.byKey(const ValueKey('receipt-status-row'))).dy;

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

void main() {
  _headerTests();
  _trackerTests();
  _cancellationSlotTests();
  _strikeTests();
  _sheetFrozenTests();
  _refreshTests();
  _progressEverywhereTests();
  _largeTextTests();
}

// ---------------------------------------------------------------------------
// Item 1, decision 120: the receipt's status header keeps one structure.
// ---------------------------------------------------------------------------

void _headerTests() {
  group('decision 120: the status header keeps one structure', () {
    final pending = stayTrip(status: 'pending', paymentStatus: 'authorized');
    final cases = <(String, Trip, Trip)>[
      ('pending to confirmed', pending, stayTrip()),
      (
        'pending to failed',
        pending,
        stayTrip(status: 'declined', paymentStatus: 'voided'),
      ),
      (
        'confirmed to cancelled',
        stayTrip(),
        stayTrip(
          status: 'cancelled',
          refundStatus: 'pending',
          version: 2,
          cancellation: const {'tier': 'none'},
        ),
      ),
    ];
    for (final device in _devices) {
      for (final scale in const [1.0, 2.0]) {
        for (final reduced in const [false, true]) {
          for (final (name, from, to) in cases) {
            testWidgets('${device.name} at ${_pct(scale)}, animations '
                '${reduced ? 'off' : 'on'}: $name, the title and the header '
                'height do not change', (tester) async {
              final reads = _Reads();
              await _open(
                tester,
                device,
                from,
                reads: reads,
                scale: scale,
                reduced: reduced,
              );
              // The first read is still on its way: the receipt shows the
              // purchase response (or the trip My Trips read), and already
              // lays out the "Updated" line.
              expect(reads.held, hasLength(1));
              const title = 'The Harbourfront';
              final top = _titleTop(tester, title);
              final header = _header(tester, title);
              final updatedAtOpen = find
                  .textContaining('Updated')
                  .evaluate()
                  .length;

              reads.answer(to);
              await _frames(tester, 40, (frame) {
                expect(
                  _titleTop(tester, title),
                  top,
                  reason: 'frame $frame: the title moved',
                );
                expect(
                  _header(tester, title),
                  header,
                  reason: 'frame $frame: the header changed height',
                );
              });
              await tester.pumpAndSettle();
              expect(_titleTop(tester, title), top);
              expect(_header(tester, title), header);
              expect(updatedAtOpen, 1, reason: 'the Updated line at open');
              expect(find.textContaining('Updated'), findsOneWidget);
              expect(tester.takeException(), isNull);
            });
          }
        }
      }
    }
  });
}

// ---------------------------------------------------------------------------
// Item 2, decision 120: the refund tracker carries its Refunded row.
// ---------------------------------------------------------------------------

void _trackerTests() {
  group('decision 120: the refund tracker keeps its Refunded row', () {
    Trip cancelled({required String refund, int refundedMinor = 0}) => stayTrip(
      status: 'cancelled',
      refundStatus: refund,
      refundedMinor: refundedMinor,
      version: refund == 'settled' ? 3 : 2,
      cancellation: const {'tier': 'none'},
    );
    for (final device in _devices) {
      for (final scale in const [1.0, 2.0]) {
        for (final reduced in const [false, true]) {
          testWidgets('${device.name} at ${_pct(scale)}, animations '
              '${reduced ? 'off' : 'on'}: refund pending to settled, the '
              'tracker keeps its height and the Cancellation card stays', (
            tester,
          ) async {
            final reads = _Reads();
            final pending = cancelled(refund: 'pending');
            await _open(
              tester,
              device,
              pending,
              reads: reads,
              scale: scale,
              reduced: reduced,
            );
            reads.answer(pending);
            await tester.pumpAndSettle();
            final tracker = find.byType(RefundTracker);
            final card = find.text('Cancellation');
            await tester.scrollUntilVisible(
              card,
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
            final height = tester.getSize(tracker).height;
            final cardTop = tester.getTopLeft(card).dy;
            // The 4-second refresh of a pending refund reads it settled.
            await tester.pump(const Duration(seconds: 4));
            expect(reads.held, hasLength(2));
            reads.answer(cancelled(refund: 'settled', refundedMinor: 46100));
            await _frames(tester, 30, (frame) {
              expect(
                tester.getSize(tracker).height,
                height,
                reason: 'frame $frame: the tracker changed height',
              );
              expect(
                tester.getTopLeft(card).dy,
                cardTop,
                reason: 'frame $frame: the Cancellation card moved',
              );
            });
            await tester.pumpAndSettle();
            expect(tester.getSize(tracker).height, height);
            expect(tester.getTopLeft(card).dy, cardTop);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}

// ---------------------------------------------------------------------------
// Item 1, decision 120: the Cancellation document keeps its slot.
// ---------------------------------------------------------------------------

void _cancellationSlotTests() {
  group('decision 120: the Cancellation document keeps its slot', () {
    for (final device in _devices) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('${device.name} at ${_pct(scale)}: a pending stay already '
            'has its Cancellation document with the terms; confirmed, it '
            'stays where it was and only gains what cancelling costs', (
          tester,
        ) async {
          final reads = _Reads();
          await _open(
            tester,
            device,
            stayTrip(status: 'pending', paymentStatus: 'authorized'),
            reads: reads,
            scale: scale,
          );
          final heading = find.text('Cancellation');
          await tester.scrollUntilVisible(
            heading,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          final document = find.ancestor(
            of: heading,
            matching: find.byType(DjlDocument),
          );
          // The terms are in the Cancellation document, not on the ticket;
          // their units are bound where a line would split one (PM
          // decisions 93 and 124), so they are found with those read as
          // spaces.
          final terms = keptText(stayTrip().terms);
          expect(terms, findsOneWidget);
          expect(
            find.descendant(of: document.first, matching: terms),
            findsOneWidget,
          );
          expect(find.text('Review cancellation'), findsNothing);
          final top = tester.getTopLeft(heading).dy;

          reads.answer(stayTrip());
          await tester.pumpAndSettle();
          expect(heading, findsOneWidget);
          expect(tester.getTopLeft(heading).dy, top);
          expect(find.text('Cancelling now'), findsOneWidget);
          expect(
            find.descendant(
              of: find
                  .ancestor(of: heading, matching: find.byType(DjlDocument))
                  .first,
              matching: terms,
            ),
            findsOneWidget,
          );
        });
      }
    }
  });
}

// ---------------------------------------------------------------------------
// Items 3 and 4, decision 120: the cancellation, confirmed.
// ---------------------------------------------------------------------------

/// The trip the server answers a confirmed cancellation with: the
/// cancellation is on its way and the refund pending.
Trip _cancelling() => stayTrip(
  status: 'cancellation_pending',
  refundStatus: 'pending',
  version: 2,
  cancellation: const {'tier': 'none'},
);

/// Opens a confirmed stay's receipt whose cancellation the server confirms
/// with [_cancelling], and opens its quote sheet.
Future<void> _openQuote(
  WidgetTester tester,
  _Device device, {
  bool reduced = false,
  double scale = 1,
}) async {
  var current = stayTrip();
  await _open(
    tester,
    device,
    current,
    reads: _Reads(),
    reduced: reduced,
    scale: scale,
    trips: FakeTripsRepository(
      onGet: (_) async => current,
      onCancellationQuote: (_) async => stayQuote(),
      onCancel: (_, _) async => current = _cancelling(),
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
}

/// The refund the quote sheet states.
Finder _refund(String amount) => find.byWidgetPredicate(
  (widget) => widget is Amount && widget.text == amount,
  description: 'amount $amount',
);

void _strikeTests() {
  group('decision 120: Booking details strike their times when cancelled', () {
    for (final device in _devices) {
      testWidgets('${device.name}: confirmed, the cancellation strikes the '
          'times at once, before the refund settles', (tester) async {
        await _openQuote(tester, device);
        expect(
          tester.widget<HotelStay>(find.byType(HotelStay)).struck,
          isFalse,
        );
        await tester.tap(find.text('Confirm cancellation'));
        await tester.pumpAndSettle();
        expect(find.text('Cancellation pending'), findsWidgets);
        expect(find.byType(RefundTracker), findsOneWidget);
        expect(tester.widget<HotelStay>(find.byType(HotelStay)).struck, isTrue);
        final times = tester.widgetList<Text>(
          find.descendant(
            of: find.byType(HotelStay),
            matching: find.text('15:00'),
          ),
        );
        expect(times, isNotEmpty);
        for (final time in times) {
          expect(
            time.style?.decoration,
            TextDecoration.lineThrough,
            reason: 'the check-in time is struck',
          );
        }
      });
    }
  });
}

void _sheetFrozenTests() {
  group('decision 120: the closing quote sheet stays frozen', () {
    for (final device in _devices) {
      for (final reduced in const [false, true]) {
        testWidgets('${device.name}, animations ${reduced ? 'off' : 'on'}: '
            'confirmed, the sheet leaves with its quote and never shows '
            '"Review cancellation"', (tester) async {
          await _openQuote(tester, device, reduced: reduced);
          final sheet = find.byType(CancellationSheet);
          expect(sheet, findsOneWidget);
          expect(
            find.descendant(of: sheet, matching: _refund('USD 461.00')),
            findsOneWidget,
          );
          await tester.tap(find.text('Confirm cancellation'));
          var frames = 0;
          var closing = false;
          while (frames < 120) {
            await tester.pump(const Duration(milliseconds: 8));
            frames++;
            if (sheet.evaluate().isEmpty) break;
            final route = ModalRoute.of(tester.element(sheet))!;
            closing = closing || !route.isActive;
            expect(
              find.descendant(
                of: sheet,
                matching: find.text('Review cancellation'),
              ),
              findsNothing,
              reason: 'frame $frames: "Review cancellation" in the sheet',
            );
            expect(
              find.descendant(of: sheet, matching: _refund('USD 461.00')),
              findsOneWidget,
              reason: 'frame $frames: the quote left the sheet',
            );
            expect(
              find.descendant(
                of: sheet,
                matching: find.text('Confirm cancellation'),
              ),
              findsOneWidget,
              reason: 'frame $frames: the confirm left the sheet',
            );
          }
          expect(sheet, findsNothing, reason: 'the sheet route is gone');
          if (!reduced) expect(closing, isTrue);
          // The receipt under it already reads the cancelled trip.
          await tester.pumpAndSettle();
          expect(find.byType(RefundTracker), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('a refusal closes the sheet frozen too: no "Review '
        'cancellation" inside it while it leaves', (tester) async {
      var current = stayTrip();
      await _open(
        tester,
        _iPhone,
        current,
        reads: _Reads(),
        trips: FakeTripsRepository(
          onGet: (_) async => current,
          onCancellationQuote: (_) async => stayQuote(),
          onCancel: (_, _) async =>
              throw const TravelFailure('quote_expired', status: 409),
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
      await tester.tap(find.text('Confirm cancellation'));
      for (var frame = 0; frame < 80; frame++) {
        await tester.pump(const Duration(milliseconds: 8));
        if (sheet.evaluate().isEmpty) break;
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('Review cancellation'),
          ),
          findsNothing,
          reason: 'frame $frame',
        );
      }
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      // The refusal shows on the receipt, under its own Review cancellation.
      expect(find.text('Review cancellation'), findsOneWidget);
    });
  });
}

// ---------------------------------------------------------------------------
// Item 5, decision 125 (5): a failed refresh never stops the schedule.
// ---------------------------------------------------------------------------

void _refreshTests() {
  group(
    'decision 125 (5): a failed refresh never stops the pending refresh',
    () {
      const interrupted =
          'Connection interrupted. Check your connection and try again.';
      for (final device in _devices) {
        testWidgets('${device.name}: one timed-out read, then the 4-second '
            'refresh resumes; the notice with Retry stays until a read '
            'succeeds', (tester) async {
          final pending = _cancelling();
          final answers = <Completer<Trip>>[];
          var reads = 0;
          await _open(
            tester,
            device,
            pending,
            reads: _Reads(),
            trips: FakeTripsRepository(
              onGet: (_) {
                reads++;
                // The first read times out (the client gives up and maps it
                // to a lost connection); every later one is held.
                if (reads == 1) {
                  return Future.error(
                    const TravelFailure('offline', uncertain: true),
                  );
                }
                final answer = Completer<Trip>();
                answers.add(answer);
                return answer.future;
              },
            ),
          );
          expect(reads, 1);
          expect(find.text(interrupted), findsOneWidget);
          expect(find.widgetWithText(TextButton, 'Retry'), findsOneWidget);

          // The schedule goes on: the next read is sent 4 seconds later.
          await tester.pump(const Duration(seconds: 3));
          expect(reads, 1);
          await tester.pump(const Duration(seconds: 1));
          expect(reads, 2);
          // While it is on its way the notice, Retry included, stays.
          await tester.pump(const Duration(milliseconds: 100));
          expect(find.text(interrupted), findsOneWidget);
          expect(find.widgetWithText(TextButton, 'Retry'), findsOneWidget);

          answers.last.complete(pending);
          await tester.pump();
          await tester.pump();
          // The docked notice leaves with its exit fade (PM decision 127
          // (1)).
          await tester.pump();
          await tester.pump(DjlMotion.exit);
          expect(find.text(interrupted), findsNothing);

          // And it keeps going while the cancellation is pending.
          await tester.pump(const Duration(seconds: 4));
          expect(reads, 3);
          answers.last.complete(pending);
          await tester.pump();
        });
      }

      testWidgets('two failures in a row keep the notice and the schedule; '
          'the third read clears it', (tester) async {
        final pending = _cancelling();
        var reads = 0;
        await _open(
          tester,
          _android,
          pending,
          reads: _Reads(),
          trips: FakeTripsRepository(
            onGet: (_) async {
              reads++;
              if (reads <= 2) {
                throw const TravelFailure('offline', uncertain: true);
              }
              return pending;
            },
          ),
        );
        expect(find.text(interrupted), findsOneWidget);
        await tester.pump(const Duration(seconds: 4));
        await tester.pump();
        expect(reads, 2);
        expect(find.text(interrupted), findsOneWidget);
        await tester.pump(const Duration(seconds: 4));
        await tester.pump();
        expect(reads, 3);
        // The docked notice leaves with its exit fade (PM decision 127 (1)).
        await tester.pump();
        await tester.pump(DjlMotion.exit);
        expect(find.text(interrupted), findsNothing);
      });

      testWidgets('a Retry-After wait holds the reads, then the schedule '
          'resumes', (tester) async {
        final pending = _cancelling();
        var reads = 0;
        await _open(
          tester,
          _iPhone,
          pending,
          reads: _Reads(),
          trips: FakeTripsRepository(
            onGet: (_) async {
              reads++;
              if (reads == 1) {
                throw const TravelFailure(
                  'rate_limited',
                  status: 429,
                  retryAfter: Duration(seconds: 6),
                );
              }
              return pending;
            },
          ),
        );
        expect(reads, 1);
        // Nothing is sent while the server's wait runs.
        await tester.pump(const Duration(seconds: 4));
        expect(reads, 1);
        // After it, the pending refresh reads again on its schedule.
        for (var second = 0; second < 6; second++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(reads, 2);
        await tester.pump();
        expect(find.text('Too many attempts.'), findsNothing);
      });
    },
  );
}

// ---------------------------------------------------------------------------
// Item 6, decision 125 (5): every receipt shows its progress rows.
// ---------------------------------------------------------------------------

void _progressEverywhereTests() {
  group('decision 125 (5): every receipt shows its progress rows', () {
    final cases = <(String, Trip, String, String)>[
      ('confirmed', stayTrip(), 'Payment · Paid', 'Booking confirmed'),
      (
        'cancelled',
        stayTrip(
          status: 'cancelled',
          refundStatus: 'settled',
          refundedMinor: 46100,
          cancellation: const {'tier': 'none'},
        ),
        'Payment · Paid',
        'Booking cancelled',
      ),
      (
        'declined',
        stayTrip(status: 'declined', paymentStatus: 'declined'),
        'Payment · Declined',
        'Booking declined',
      ),
    ];
    for (final device in _devices) {
      for (final (name, trip, payment, booking) in cases) {
        testWidgets('${device.name}: a receipt opened $name shows both rows', (
          tester,
        ) async {
          final reads = _Reads();
          await _open(tester, device, trip, reads: reads);
          reads.answer(trip);
          await tester.pumpAndSettle();
          final progress = find.byType(PendingProgress);
          expect(progress, findsOneWidget);
          String plain(Text text) => (text.data ?? text.textSpan!.toPlainText())
              .replaceAll('\u00A0', ' ');
          final rows = [
            for (final text in tester.widgetList<Text>(
              find.descendant(of: progress, matching: find.byType(Text)),
            ))
              plain(text),
          ];
          expect(rows, [payment, booking]);
        });
      }
    }

    testWidgets('the receipt a pending purchase\'s retry opens shows its '
        'progress rows', (tester) async {
      await tester.runAsync(loadBrandFonts);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = _android.size;
      addTearDown(tester.view.reset);
      final transport = FakeTransport();
      final session = await sessionWithPendingPurchase(transport: transport);
      final trips = FakeTripsRepository(
        onList: (_) async => TripPage(items: [stayTrip()], nextCursor: null),
        onGet: (_) async => stayTrip(),
      );
      await tester.pumpWidget(
        _App(
          services: testServices(session, trips: trips),
          platform: TargetPlatform.android,
          reduced: false,
          home: Scaffold(
            body: TripsPage(
              session: session,
              repository: trips,
              displayed: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      transport.on('POST', '/v1/bookings', (_) => stayTrip().toJson());
      await tester.tap(find.text('Retry same purchase'));
      await tester.pumpAndSettle();
      expect(find.byType(ReceiptPage), findsOneWidget);
      expect(find.byType(PendingProgress), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(PendingProgress),
          matching: findTravelIcon(TravelIcons.included),
        ),
        findsNWidgets(2),
      );
    });
  });
}

// ---------------------------------------------------------------------------
// Item 7, decisions 97, 124 and 125 (8): the receipt at AX5 and 200%.
// ---------------------------------------------------------------------------

/// The paragraph that draws [finder]'s text.
RenderParagraph _paragraph(WidgetTester tester, Finder finder) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: finder, matching: find.byType(RichText)).first,
    );

void _largeTextTests() {
  group('decisions 97, 124 and 125 (8): the receipt at large text', () {
    final sizes = <(_Device, double)>[(_iPhone, 3.1), (_android, 2.0)];
    for (final (device, scale) in sizes) {
      final label = '${device.name} at ${_pct(scale)}';
      testWidgets('$label: the progress rows wrap in their text column, '
          'their glyphs stay at 1.5x, and no line starts with " · "', (
        tester,
      ) async {
        final reads = _Reads();
        final held = stayTrip(status: 'held', paymentStatus: 'not_started');
        await _open(tester, device, held, reads: reads, scale: scale);
        reads.answer(held);
        await tester.pumpAndSettle();
        final progress = find.byType(PendingProgress);
        final glyphs = find.descendant(
          of: progress,
          matching: find.byType(TravelIcon),
        );
        expect(glyphs, findsNWidgets(2));
        final words = find.descendant(
          of: progress,
          matching: find.byType(RichText),
        );
        expect(words, findsNWidgets(2));
        for (var row = 0; row < 2; row++) {
          final glyph = tester.getRect(glyphs.at(row));
          // The 16 pt glyph grows to 24 pt at most (decision 97).
          expect(glyph.width, lessThanOrEqualTo(24.01), reason: 'row $row');
          expect(glyph.height, lessThanOrEqualTo(24.01), reason: 'row $row');
          // Every line of the words starts right of the glyph.
          final text = tester.getRect(words.at(row));
          expect(
            text.left,
            greaterThan(glyph.right),
            reason: 'row $row wraps under its glyph',
          );
          // Centred on the first line.
          final paragraph = tester.renderObject<RenderParagraph>(words.at(row));
          final first = paragraph
              .getBoxesForSelection(
                const TextSelection(baseOffset: 0, extentOffset: 1),
              )
              .first;
          final lineMiddle = text.top + (first.top + first.bottom) / 2;
          expect(
            (glyph.center.dy - lineMiddle).abs(),
            lessThan(2),
            reason: 'row $row glyph on its first line',
          );
          expect(splitWords(paragraph), isEmpty, reason: 'row $row');
        }
        expect(linesStartingWithDot(), isEmpty);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$label: "Review cancellation" and the "Cancellation" '
          'heading keep the 1.5x title cap and break inside no word', (
        tester,
      ) async {
        final reads = _Reads();
        await _open(tester, device, stayTrip(), reads: reads, scale: scale);
        reads.answer(stayTrip());
        await tester.pumpAndSettle();
        final pill = find.text('Review cancellation');
        await tester.scrollUntilVisible(
          pill,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final heading = find.text('Cancellation');
        await tester.scrollUntilVisible(
          heading,
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        for (final finder in [heading, pill]) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(of: finder, matching: find.byType(RichText)).first,
          );
          // The heading never renders smaller than the labels it
          // introduces, so past the cap it grows with them, and no further
          // (PM decision 134 (1)).
          final element = tester.element(finder);
          final cap = finder == heading
              ? SectionHead.capFor(
                  MediaQuery.textScalerOf(element),
                  DjlType.of(element).section,
                  receiptSectionLabels(DjlType.of(element)),
                )
              : titleTextScaleCap;
          expect(
            paragraph.textScaler.scale(10) / 10,
            lessThanOrEqualTo(cap + .001),
            reason: '$finder',
          );
          expect(splitWords(paragraph), isEmpty, reason: '$finder');
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('$label: a cancelled receipt\'s "Cancellation" heading '
          'is one whole word', (tester) async {
        final reads = _Reads();
        final cancelled = stayTrip(
          status: 'cancelled',
          refundStatus: 'pending',
          cancellation: const {'tier': 'none'},
        );
        await _open(tester, device, cancelled, reads: reads, scale: scale);
        reads.answer(cancelled);
        await tester.pumpAndSettle();
        final heading = find.text('Cancellation');
        await tester.scrollUntilVisible(
          heading,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final paragraph = _paragraph(tester, heading);
        // Past the cap the heading grows with the labels it introduces,
        // and no further (PM decision 134 (1)).
        final element = tester.element(heading);
        expect(
          paragraph.textScaler.scale(10) / 10,
          lessThanOrEqualTo(
            SectionHead.capFor(
                  MediaQuery.textScalerOf(element),
                  DjlType.of(element).section,
                  receiptSectionLabels(DjlType.of(element)),
                ) +
                .001,
          ),
        );
        expect(drawnLines(paragraph), ['Cancellation']);
        // The Refunded row of a pending refund reads the server's amount.
        expect(find.text('Refunded'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
