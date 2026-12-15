// Round R8b, lane T: trips and receipts (PM decision 129, items 9 to 12).
//
// (9) My Trips keeps every loaded page through a reload: the return from a
//     receipt, Refresh, pull to refresh and Retry.
// (10) The receipt has one polite live region, the status row; on Android
//     My Trips reads its title before "Refresh trips"; the confirmed check
//     draws once in 200 ms (crossfade only under reduced motion).
// (11) An expiring cancellation quote keeps its tier block's room; cancelled
//     and cancellation-pending receipts hide the forward-looking terms.
// (12) At large text the refund tracker's Refunded value keeps the layout
//     of the settled amount from the moment of cancellation.
//
// Each test runs on iOS and Android at the sizes its surface is read at.
// Synthetic data only; the test clock is Thu, Jan 7, 2027 at 09:00.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/features/trips/presentation/widgets/receipt_parts.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import '../support/finders.dart' show keptText;
import 'trips/trip_fixtures.dart';

/// A phone: logical size, safe areas and platform.
class _Device {
  const _Device(this.name, this.size, this.top, this.bottom, this.platform);

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;

  bool get ios => platform == TargetPlatform.iOS;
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

/// The app as the tests drive it: the production router and theme, and the
/// reader's motion setting.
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
void _view(
  WidgetTester tester,
  _Device device,
  double scale, {
  double? height,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = height == null
      ? device.size
      : Size(device.size.width, height);
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Opens the receipt for [initial] on [device] over a plain page.
Future<void> _receipt(
  WidgetTester tester,
  _Device device,
  Trip initial, {
  required FakeTripsRepository trips,
  double scale = 1,
  bool reduced = false,
  double? height,
}) async {
  await tester.runAsync(loadBrandFonts);
  _view(tester, device, scale, height: height);
  final session = await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    _App(
      key: UniqueKey(),
      services: testServices(session, trips: trips),
      platform: device.platform,
      reduced: reduced,
      home: const Scaffold(body: Center(child: Text('Under the page'))),
    ),
  );
  AppNavigator.push(
    tester.element(find.text('Under the page')),
    ReceiptRoute(initial),
  );
  await tester.pumpAndSettle();
}

// ---------------------------------------------------------------------------
// (9) My Trips keeps every loaded page.

const _late = 'Late Booking Lodge';

Trip _lateTrip() => stayTrip(
  id: 'SYN-LATE',
  title: _late,
  startDate: '2027-01-09',
  endDate: '2027-01-11',
);

/// Two pages of trips: the first with The Harbourfront and Synthetic Air
/// 101, the second with the late lodge and, with [more], a cursor to a third
/// page. Every first-page read after [failAfter] reads fails once.
FakeTripsRepository _pages({bool more = false, int? failAfter}) {
  var firstReads = 0;
  return FakeTripsRepository(
    onList: (cursor) async {
      if (cursor == null) {
        firstReads++;
        if (failAfter != null && firstReads == failAfter + 1) {
          throw const TravelFailure('offline', uncertain: true);
        }
        return TripPage(items: [stayTrip(), fareTrip()], nextCursor: 'p2');
      }
      if (cursor == 'p2') {
        return TripPage(items: [_lateTrip()], nextCursor: more ? 'p3' : null);
      }
      return const TripPage(items: [], nextCursor: null);
    },
  );
}

Future<TravelerSession> _trips(
  WidgetTester tester,
  _Device device,
  FakeTripsRepository trips, {
  double scale = 1,
}) async {
  await tester.runAsync(loadBrandFonts);
  _view(tester, device, scale, height: 2400);
  final session = await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    _App(
      services: testServices(session, trips: trips),
      platform: device.platform,
      // Under the status bar, as the shell sets each section.
      home: Scaffold(
        body: SafeArea(
          bottom: false,
          child: TripsPage(
            session: session,
            repository: trips,
            displayed: true,
            showDemoProfiles: true,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return session;
}

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

/// The late lodge is listed once, in "Upcoming" between The Harbourfront
/// and Synthetic Air 101, and "Load more trips" shows only when [more].
void _keptInGroup(WidgetTester tester, {required bool more}) {
  expect(find.text(_late), findsOneWidget);
  expect(find.text('The Harbourfront'), findsOneWidget);
  // A filter chip has the same name as the upcoming group. Check
  // specifically the accessible section heading above the ordered items.
  final heading = find.descendant(
    of: find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.header == true,
    ),
    matching: find.text('Upcoming'),
  );
  expect(heading, findsOneWidget);
  expect(
    tester.getTopLeft(heading).dy,
    lessThan(_top(tester, 'The Harbourfront')),
  );
  expect(_top(tester, 'The Harbourfront'), lessThan(_top(tester, _late)));
  expect(_top(tester, _late), lessThan(_top(tester, 'Synthetic Air 101')));
  expect(find.text('Load more trips'), more ? findsOneWidget : findsNothing);
}

Future<void> _loadMore(WidgetTester tester) async {
  await tester.tap(find.text('Load more trips'));
  await tester.pumpAndSettle();
}

Future<void> _refresh(WidgetTester tester, _Device device) async {
  await tester.tap(
    device.ios
        ? find.byWidgetPredicate(
            (w) => w is FrostedCircle && w.label == 'Refresh trips',
          )
        : find.byTooltip('Refresh trips'),
  );
  await tester.pumpAndSettle();
}

// ---------------------------------------------------------------------------
// (10) Live regions, reading order, the check draw.

/// The reads of a receipt, each held until the test answers it.
class _Reads {
  final held = <Completer<Trip>>[];

  Future<Trip> get(String id) {
    final read = Completer<Trip>();
    held.add(read);
    return read.future;
  }

  void answer(Trip trip) => held.last.complete(trip);
}

/// How much of the status pill's check is drawn: its glyph's visible share
/// of its width (1 for a check drawn whole, 0 before the draw starts), or
/// null when the pill shows no check.
double? _checkDrawn(WidgetTester tester) {
  final pill = find.descendant(
    of: find.byKey(receiptStatusKey),
    matching: find.byType(StatusPill),
  );
  final glyph = find.descendant(
    of: pill.last,
    matching: find.byType(LineGlyph),
  );
  if (glyph.evaluate().isEmpty) return null;
  final clip = find.ancestor(of: glyph, matching: find.byType(ClipRect));
  final inPill = find.descendant(of: pill.last, matching: clip);
  if (inPill.evaluate().isEmpty) return 1;
  final widget = tester.widget<ClipRect>(inPill.first);
  final box = tester.renderObject<RenderBox>(inPill.first);
  final clipper = widget.clipper;
  if (clipper == null || widget.clipBehavior == Clip.none) return 1;
  return clipper.getClip(box.size).width / box.size.width;
}

// ---------------------------------------------------------------------------
// (12) The refund tracker's Refunded value.

/// Where the 'USD' code and the figure of [amount] sit on screen.
({Rect code, Rect figure}) _amountBoxes(WidgetTester tester, String amount) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(amount));
  final split = amount.indexOf(' ');
  Rect box(int start, int end) {
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: end),
    );
    final local = boxes
        .map((b) => b.toRect())
        .reduce((a, b) => a.expandToInclude(b));
    return local.shift(paragraph.localToGlobal(Offset.zero));
  }

  return (code: box(0, split), figure: box(split + 1, amount.length));
}

Trip _cancelledStay({required String refundStatus, int refundedMinor = 0}) =>
    stayTrip(
      status: 'cancelled',
      paymentStatus: refundStatus == 'settled' ? 'refunded' : 'captured',
      refundStatus: refundStatus,
      refundedMinor: refundedMinor,
      cancellation: null,
    );

void main() {
  group('(9) My Trips keeps every loaded page through a reload', () {
    for (final device in _devices) {
      testWidgets('${device.name}: Load more, open a page-two trip, Back: '
          'the trip keeps its group and Load more stays gone', (tester) async {
        final trips = _pages();
        await _trips(tester, device, trips);
        expect(find.text(_late), findsNothing);
        await _loadMore(tester);
        _keptInGroup(tester, more: false);
        await tester.tap(find.text(_late));
        await tester.pumpAndSettle();
        expect(find.text('Trip receipt'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        // The reload read both pages again, in order, once each.
        expect(trips.cursors, [null, 'p2', null, 'p2']);
        _keptInGroup(tester, more: false);
      });

      testWidgets('${device.name}: Refresh and pull to refresh keep page two; '
          'Load more stays while the server has more', (tester) async {
        final trips = _pages(more: true);
        await _trips(tester, device, trips);
        await _loadMore(tester);
        _keptInGroup(tester, more: true);
        await _refresh(tester, device);
        expect(trips.cursors, [null, 'p2', null, 'p2']);
        _keptInGroup(tester, more: true);
        await tester.fling(find.text('My Trips'), const Offset(0, 900), 1200);
        await tester.pumpAndSettle();
        expect(trips.cursors, [null, 'p2', null, 'p2', null, 'p2']);
        _keptInGroup(tester, more: true);
        // Allowed: the third page still loads after the reloads.
        await _loadMore(tester);
        expect(trips.cursors.last, 'p3');
        _keptInGroup(tester, more: false);
      });

      testWidgets('${device.name}: an account that signs in after another '
          'reads its own first page only (round R8 review)', (tester) async {
        final trips = _pages();
        final session = await _trips(tester, device, trips);
        await _loadMore(tester);
        expect(trips.cursors, [null, 'p2']);
        await session.signOut();
        await tester.pumpAndSettle();
        expect(await session.signIn('traveler_A'), isTrue);
        await tester.pumpAndSettle();
        // Denied: the previous account's two pages are not read for it.
        expect(trips.cursors, [null, 'p2', null]);
        expect(find.text(_late), findsNothing);
        // Allowed: its own second page stays behind Load more.
        expect(find.text('Load more trips'), findsOneWidget);
        await _loadMore(tester);
        expect(trips.cursors, [null, 'p2', null, 'p2']);
        _keptInGroup(tester, more: false);
      });

      testWidgets('${device.name}: a failed reload keeps the loaded pages; '
          'Retry reads them all again', (tester) async {
        // The second first-page read (the Refresh) fails.
        final trips = _pages(failAfter: 1);
        await _trips(tester, device, trips);
        await _loadMore(tester);
        await _refresh(tester, device);
        // Denied: the list is not cut back to page one while it fails.
        expect(find.text('Retry'), findsOneWidget);
        _keptInGroup(tester, more: false);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Retry'), findsNothing);
        expect(trips.cursors, [null, 'p2', null, null, 'p2']);
        _keptInGroup(tester, more: false);
      });
    }
  });

  group('(10) one live region on the receipt; My Trips reading order; '
      'the confirmed check', () {
    for (final device in _devices) {
      for (final scale in [1.0, 2.0, if (device.ios) 3.1]) {
        testWidgets('${device.name} at ${_pct(scale)}: a pending receipt has '
            'one polite live region, the status row', (tester) async {
          final semantics = tester.ensureSemantics();
          final pending = stayTrip(status: 'pending', paymentStatus: 'pending');
          await _receipt(
            tester,
            device,
            pending,
            scale: scale,
            height: 3000,
            trips: FakeTripsRepository(onGet: (_) async => pending),
          );
          final live = find.semantics
              .byFlag(SemanticsFlag.isLiveRegion)
              .evaluate()
              .toList();
          expect(live, hasLength(1));
          expect(
            live.single,
            tester.getSemantics(find.byKey(receiptStatusKey)),
          );
          expect(live.single.label, 'Booking confirmation pending');
          // The progress rows are still read, after the status.
          expect(find.bySemanticsLabel(RegExp(r'^Payment · ')), findsOneWidget);
          // Booking help open: its paragraph is quiet copy, read in order.
          await tester.scrollUntilVisible(
            find.text('Booking help'),
            200,
            scrollable: find.byType(Scrollable).last,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Booking help'));
          await tester.pumpAndSettle();
          final help = tester.getSemantics(find.text(BookingHelp.paragraph));
          expect(help.label, BookingHelp.paragraph);
          expect(help.getSemanticsData().flagsCollection.isLiveRegion, isFalse);
          expect(
            find.semantics
                .byFlag(SemanticsFlag.isLiveRegion)
                .evaluate()
                .where((node) => node != live.single),
            isEmpty,
          );
          semantics.dispose();
        });
      }

      testWidgets('${device.name}: My Trips reads its title, then Refresh '
          'trips, then the trips', (tester) async {
        final semantics = tester.ensureSemantics();
        await _trips(tester, device, _pages());
        final order = tester.semantics
            .simulatedAccessibilityTraversal()
            .toList();
        int indexOf(bool Function(SemanticsNode node) test) =>
            order.indexWhere(test);
        final title = indexOf(
          (n) =>
              n.label == 'My Trips' &&
              n.getSemanticsData().flagsCollection.isHeader,
        );
        final refresh = indexOf(
          (n) =>
              (n.label == 'Refresh trips' || n.tooltip == 'Refresh trips') &&
              n.getSemanticsData().flagsCollection.isButton,
        );
        final firstTrip = indexOf((n) => n.label.startsWith('View trip:'));
        expect(title, isNonNegative);
        expect(refresh, isNonNegative);
        expect(title, lessThan(refresh));
        expect(refresh, lessThan(firstTrip));
        // The title is read once, as the page's heading.
        expect(
          order.where(
            (n) =>
                n.label == 'My Trips' ||
                (n.label.isEmpty &&
                    n.getSemanticsData().flagsCollection.isHeader),
          ),
          hasLength(1),
        );
        semantics.dispose();
      });

      for (final reduced in [false, true]) {
        testWidgets(
          '${device.name}, animations ${reduced ? 'off' : 'on'}: a '
          'booking confirmed while the receipt is open '
          '${reduced ? 'only crossfades' : 'draws its check once in 200 ms'}',
          (tester) async {
            final reads = _Reads();
            final pending = stayTrip(
              status: 'pending',
              paymentStatus: 'pending',
            );
            await _receipt(
              tester,
              device,
              pending,
              reduced: reduced,
              height: 2400,
              trips: FakeTripsRepository(onGet: reads.get),
            );
            reads.answer(pending);
            await tester.pumpAndSettle();
            expect(_checkDrawn(tester), isNull);
            await tester.tap(find.text('Refresh status'));
            await tester.pump();
            reads.answer(stayTrip());
            await tester.pump();
            final drawn = <double>[];
            for (var frame = 0; frame < 30; frame++) {
              await tester.pump(const Duration(milliseconds: 16));
              final value = _checkDrawn(tester);
              if (value != null) drawn.add(value);
            }
            expect(drawn, isNotEmpty);
            expect(drawn.last, 1);
            if (reduced) {
              // Denied: no draw, the check is whole at every frame.
              expect(drawn.every((v) => v == 1), isTrue, reason: '$drawn');
            } else {
              // Allowed: the check grows from nothing to whole, never back.
              expect(drawn.first, lessThan(.05), reason: '$drawn');
              expect(drawn.where((v) => v > 0 && v < 1), isNotEmpty);
              for (var i = 1; i < drawn.length; i++) {
                expect(drawn[i], greaterThanOrEqualTo(drawn[i - 1]));
              }
              // In 200 ms from the pill's arrival at the crossfade's half:
              // whole by 300 ms after the change, not before 250 ms.
              final whole = drawn.indexWhere((v) => v == 1);
              final firstFrame = 30 - drawn.length;
              final wholeAt = (firstFrame + whole + 1) * 16;
              expect(wholeAt, inInclusiveRange(250, 320));
            }
            // Once: a refresh that reads the same confirmed booking draws
            // nothing again.
            await tester.tap(find.text('Refresh status'));
            await tester.pump();
            reads.answer(stayTrip());
            for (var frame = 0; frame < 20; frame++) {
              await tester.pump(const Duration(milliseconds: 16));
              expect(_checkDrawn(tester), 1);
            }
          },
        );
      }

      testWidgets('${device.name}: a receipt that opens confirmed shows its '
          'check whole from the first frame', (tester) async {
        final reads = _Reads();
        await tester.runAsync(loadBrandFonts);
        _view(tester, device, 1, height: 2400);
        final session = await testSession(signedInAs: 'traveler_A');
        await tester.pumpWidget(
          _App(
            services: testServices(
              session,
              trips: FakeTripsRepository(onGet: reads.get),
            ),
            platform: device.platform,
            home: const Scaffold(body: Center(child: Text('Under the page'))),
          ),
        );
        AppNavigator.push(
          tester.element(find.text('Under the page')),
          ReceiptRoute(stayTrip()),
        );
        for (var frame = 0; frame < 40; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          if (find.byKey(receiptStatusKey).evaluate().isNotEmpty) {
            expect(_checkDrawn(tester), 1);
          }
        }
        reads.answer(stayTrip());
        await tester.pumpAndSettle();
        expect(_checkDrawn(tester), 1);
      });
    }
  });

  group('(11) quote expiry keeps the sheet still; cancelled receipts drop '
      'the forward-looking terms', () {
    const terms =
        'Cancel before the deadline for a refund less a USD 25.00 fee.';
    for (final device in _devices) {
      for (final scale in [1.0, 2.0, if (device.ios) 3.1]) {
        testWidgets('${device.name} at ${_pct(scale)}: an expiring quote '
            'mutes its tier sentence in place; the stamp and the rows above '
            'it never move', (tester) async {
          await _receipt(
            tester,
            device,
            stayTrip(),
            scale: scale,
            trips: FakeTripsRepository(
              onGet: (_) async => stayTrip(),
              onCancellationQuote: (_) async =>
                  stayQuote(expiresAt: '2027-01-07T14:10:00.000Z'),
            ),
          );
          await tester.scrollUntilVisible(
            find.text('Review cancellation'),
            200,
            scrollable: find.byType(Scrollable).last,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Review cancellation'));
          await tester.pumpAndSettle();
          final sheet = find.byType(BottomSheet);
          Finder inSheet(Finder finder) =>
              find.descendant(of: sheet, matching: finder);
          final stamp = inSheet(find.text('Quote expires'));
          final total = inSheet(find.text('Refund to original payment'));
          final sentence = inSheet(find.byType(TierLine));
          expect(sentence, findsOneWidget);
          final words = tester.widget<TierLine>(sentence).text;
          final stampBefore = tester.getTopLeft(stamp);
          final totalBefore = tester.getTopLeft(total);
          final blockBefore = tester.getRect(inSheet(find.byType(TierBlock)));
          final sheetBefore = tester.getRect(sheet);
          await tester.pump(const Duration(minutes: 15));
          await tester.pump();
          expect(inSheet(find.text('Confirm cancellation')), findsNothing);
          expect(
            inSheet(find.textContaining('This cancellation quote expired')),
            findsOneWidget,
          );
          // Allowed: the sentence stays, muted, in its block's room.
          final muted = inSheet(
            find.byKey(const ValueKey('cancellation-quote-muted-tier')),
          );
          expect(muted, findsOneWidget);
          expect(inSheet(find.byType(TierBlock)), findsNothing);
          expect(
            find.descendant(of: muted, matching: keptText(words)),
            findsOneWidget,
          );
          final mutedText = tester.widget<Text>(
            find.descendant(of: muted, matching: keptText(words)),
          );
          final color =
              mutedText.style?.color ?? mutedText.textSpan?.style?.color;
          expect(color, DjlColor.secondary);
          expect(tester.getRect(muted).top, blockBefore.top);
          expect(
            tester.getRect(muted).height,
            lessThanOrEqualTo(blockBefore.height + .01),
          );
          // Denied: nothing in the sheet moves, nor the sheet itself.
          expect(tester.getRect(sheet), sheetBefore);
          expect(tester.getTopLeft(stamp), stampBefore);
          expect(tester.getTopLeft(total), totalBefore);
        });
      }

      for (final status in ['cancelled', 'cancellation_pending']) {
        testWidgets('${device.name}: a $status receipt hides the generic '
            'terms', (tester) async {
          final trip = stayTrip(status: status, cancellation: null);
          await _receipt(
            tester,
            device,
            trip,
            height: 3000,
            trips: FakeTripsRepository(onGet: (_) async => trip),
          );
          expect(find.text('Cancellation'), findsOneWidget);
          expect(keptText(terms), findsNothing);
        });
      }

      for (final status in ['pending', 'held', 'declined']) {
        testWidgets('${device.name}: a $status receipt keeps the generic '
            'terms as its record', (tester) async {
          final trip = stayTrip(status: status, paymentStatus: 'pending');
          await _receipt(
            tester,
            device,
            trip,
            height: 3000,
            trips: FakeTripsRepository(onGet: (_) async => trip),
          );
          expect(keptText(terms), findsOneWidget);
        });
      }
    }
  });

  group('(12) the Refunded value keeps the settled layout from the moment of '
      'cancellation', () {
    for (final (device, scale) in [
      (_iPhone, 1.0),
      (_iPhone, 2.0),
      (_iPhone, 3.1),
      (_android, 1.0),
      (_android, 2.0),
    ]) {
      testWidgets('${device.name} at ${_pct(scale)}: from USD 0.00 to USD '
          '461.00 the code and the figure keep their lines', (tester) async {
        final reads = _Reads();
        final pending = _cancelledStay(refundStatus: 'pending');
        await _receipt(
          tester,
          device,
          pending,
          scale: scale,
          height: 4000,
          trips: FakeTripsRepository(onGet: reads.get),
        );
        reads.answer(pending);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('USD 0.00'));
        await tester.pumpAndSettle();
        final tracker = find.byType(RefundTracker);
        final trackerTop = tester.getTopLeft(tracker).dy;
        final before = _amountBoxes(tester, 'USD 0.00');
        final height = tester.getSize(tracker).height;
        // The refund settles: the 4 s refresh reads it.
        await tester.pump(const Duration(seconds: 4));
        reads.answer(
          _cancelledStay(refundStatus: 'settled', refundedMinor: 46100),
        );
        await tester.pumpAndSettle();
        expect(find.text('USD 461.00'), findsOneWidget);
        expect(tester.getTopLeft(tracker).dy, trackerTop);
        expect(tester.getSize(tracker).height, height);
        final after = _amountBoxes(tester, 'USD 461.00');
        // The code and the figure keep their lines; across them, the
        // amount keeps its anchor: its start under the label (one line or
        // stacked), its end beside it.
        expect(after.code.top, before.code.top);
        expect(after.code.bottom, before.code.bottom);
        expect(after.figure.top, before.figure.top);
        expect(after.figure.bottom, before.figure.bottom);
        final label = tester.getRect(
          find.descendant(of: tracker, matching: find.text('Refunded')),
        );
        final beside = after.code.left > label.right;
        if (beside) {
          expect(after.figure.right, before.figure.right);
        } else {
          expect(after.code.left, before.code.left);
          final stacked = after.figure.top >= after.code.bottom - .5;
          if (stacked) expect(after.figure.left, before.figure.left);
        }
      });
    }
  });
}
