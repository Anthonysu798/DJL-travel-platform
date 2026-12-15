// The trip receipt, the cancellation quote sheet, cancelled in place and the
// refund tracker (docs/design/mobile.md 6.11 and 6.13).
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/features/trips/presentation/widgets/receipt_parts.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/finders.dart' show keptText, stampValue;
import '../../support/icons.dart';
import 'trip_fixtures.dart';

void _tall(WidgetTester tester, {double width = 420, double height = 2000}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

/// Opens the receipt for [initial] over a plain screen, as My Trips opens
/// it, so Back has somewhere to go.
Future<FakeTripsRepository> _open(
  WidgetTester tester,
  Trip initial, {
  FakeTripsRepository? trips,
  TargetPlatform? platform,
}) async {
  final repository =
      trips ??
      FakeTripsRepository(
        onGet: (_) async => initial,
        onCancellationQuote: (_) async => stayQuote(),
      );
  final session = await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    TestApp(
      services: testServices(session, trips: repository),
      platform: platform,
      home: const Scaffold(body: Center(child: Text('Under the receipt'))),
    ),
  );
  AppNavigator.push(
    tester.element(find.text('Under the receipt')),
    ReceiptRoute(initial),
  );
  await tester.pumpAndSettle();
  return repository;
}

Future<void> _review(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Review cancellation'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Review cancellation'));
  await tester.pumpAndSettle();
}

Finder _pill(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate(
    (widget) => widget is FilledButton || widget is OutlinedButton,
  ),
);

VoidCallback? _onPressed(WidgetTester tester, String label) =>
    tester.widget<ButtonStyleButton>(_pill(label).last).onPressed;

/// The booking reference with its copy action.
const _referenceRow = ValueKey('booking-reference-row');

RenderFitRow _row(WidgetTester tester) =>
    tester.renderObject<RenderFitRow>(find.byKey(_referenceRow));

/// Records clipboard writes and haptics sent to the platform.
({List<String> copied, List<Object?> haptics}) _platform(WidgetTester tester) {
  final copied = <String>[];
  final haptics = <Object?>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return (copied: copied, haptics: haptics);
}

void main() {
  group('the issued ticket', () {
    testWidgets('a confirmed booking: status with a check, the last update, '
        'the reference and the money stub', (tester) async {
      _tall(tester);
      await _open(tester, stayTrip());
      final pill = tester.widget<StatusPill>(
        find.widgetWithText(StatusPill, 'Booking confirmed'),
      );
      expect(pill.tone, DjlTone.success);
      expect(pill.icon, same(TravelIcons.check));
      expect(find.text('Updated 09:00'), findsOneWidget);
      expect(find.text('Trip receipt'), findsOneWidget);
      expect(find.text('The Harbourfront'), findsOneWidget);
      expect(keptText('Lake View King · Toronto'), findsOneWidget);
      expect(find.text('Booking reference'), findsOneWidget);
      expect(find.text('SYN-7Q4K-28MX'), findsOneWidget);
      expect(find.text('Booking details'), findsOneWidget);
      expect(find.text('Traveler'), findsOneWidget);
      expect(find.text('Sample Traveler'), findsOneWidget);
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('Accepted total'), findsOneWidget);
      expect(find.text('USD 486.00'), findsOneWidget);
      expect(find.text('Cancellation'), findsOneWidget);
      expect(find.text('Cancelling now'), findsOneWidget);
      expect(
        keptText('USD 25.00 fee until Thu, Jan 7, 2027 · 15:00 (Toronto time)'),
        findsOneWidget,
      );
      expect(find.byType(PendingProgress), findsOneWidget);
      expect(find.byType(RefundTracker), findsNothing);
    });

    testWidgets('pending: an amber pill and the two-row progress, no tier '
        'line until confirmed', (tester) async {
      _tall(tester);
      final pending = stayTrip(status: 'pending', paymentStatus: 'authorized');
      await _open(tester, pending);
      expect(
        tester
            .widget<StatusPill>(
              find.widgetWithText(StatusPill, 'Booking confirmation pending'),
            )
            .tone,
        DjlTone.warning,
      );
      expect(find.byType(PendingProgress), findsOneWidget);
      expect(keptText('Payment · Authorized'), findsOneWidget);
      expect(statusPillFinder('Booking confirmation pending'), findsOneWidget);
      expect(find.text('Cancelling now'), findsNothing);
      expect(find.text('Review cancellation'), findsNothing);
      // The Cancellation document keeps its slot (PM decision 120), with
      // the terms as the record.
      expect(find.text('Cancellation'), findsOneWidget);
      expect(
        find.text(
          'Cancel before the deadline for a refund less a USD 25.00 fee.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('held: the review status, the payment still pending', (
      tester,
    ) async {
      _tall(tester);
      await _open(
        tester,
        stayTrip(status: 'held', paymentStatus: 'not_started'),
      );
      expect(find.text('Booking under review'), findsOneWidget);
      expect(keptText('Payment · Pending'), findsOneWidget);
      expect(
        find.textContaining('Booking confirmation pending'),
        findsOneWidget,
      );
    });

    for (final (status, words) in [
      ('declined', 'Booking declined'),
      ('recovery_required', 'Booking needs attention'),
    ]) {
      testWidgets('$status reads in the Error tone', (tester) async {
        _tall(tester);
        await _open(tester, stayTrip(status: status));
        expect(
          tester
              .widget<StatusPill>(find.widgetWithText(StatusPill, words))
              .tone,
          DjlTone.error,
        );
        expect(find.text('Review cancellation'), findsNothing);
      });
    }

    testWidgets('a stay with a property fee shows the pay-now, property and '
        'stay-total trio', (tester) async {
      _tall(tester);
      await _open(tester, stayTrip(extra: const {'propertyFeeMinor': 1500}));
      expect(find.text('Accepted online total'), findsOneWidget);
      expect(find.text('Pay at property'), findsOneWidget);
      expect(find.text('USD 15.00'), findsOneWidget);
      expect(find.text('Stay total'), findsOneWidget);
      expect(find.text('USD 501.00'), findsOneWidget);
      expect(find.text('Accepted total'), findsNothing);
    });

    testWidgets('a kind this build cannot show keeps status, reference and '
        'money, with nothing to cancel', (tester) async {
      _tall(tester);
      await _open(tester, transferTrip());
      expect(statusPillFinder('Booking confirmed'), findsOneWidget);
      expect(find.text('SYN-5T1X-77PB'), findsOneWidget);
      expect(find.text('USD 99.00'), findsOneWidget);
      expect(find.byType(UnsupportedKindNotice), findsOneWidget);
      expect(find.text('Cancellation'), findsNothing);
      expect(find.text('Review cancellation'), findsNothing);
    });

    testWidgets('a rental confirmed is headed Cancellation once; cancelled, '
        'the receipt heads its record', (tester) async {
      _tall(tester, height: 3000);
      await _open(tester, rentalTrip());
      expect(find.text('Cancellation'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await _open(tester, rentalTrip(status: 'cancelled'));
      expect(find.text('Cancellation'), findsOneWidget);
      // The forward-looking generic terms are not shown on a cancelled
      // receipt (PM decision 129 (11)).
      expect(
        find.text('Free cancellation until 24 hours before pick-up.'),
        findsNothing,
      );
    });

    testWidgets('copying the reference announces "Copied" politely', (
      tester,
    ) async {
      _tall(tester);
      final semantics = tester.ensureSemantics();
      final platform = _platform(tester);
      await _open(tester, stayTrip());
      expect(find.bySemanticsLabel('Copy booking reference'), findsOneWidget);
      tester.takeAnnouncements();
      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(platform.copied, ['SYN-7Q4K-28MX']);
      expect(
        tester.takeAnnouncements().map((a) => a.message),
        contains('Copied'),
      );
      expect(find.text('Copied'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Copy'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a copy the platform refuses changes nothing', (tester) async {
      _tall(tester);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.setData'
            ? throw PlatformException(code: 'unavailable')
            : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _open(tester, stayTrip());
      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(find.text('Copied'), findsNothing);
    });

    testWidgets('Booking help expands in place with the reference', (
      tester,
    ) async {
      _tall(tester);
      await _open(tester, stayTrip());
      expect(find.text(BookingHelp.paragraph), findsNothing);
      await tester.ensureVisible(find.text('Booking help'));
      await tester.tap(find.text('Booking help'));
      await tester.pumpAndSettle();
      expect(find.text('Hide booking help'), findsOneWidget);
      expect(find.text(BookingHelp.paragraph), findsOneWidget);
      expect(find.text('SYN-7Q4K-28MX'), findsNWidgets(2));
      await tester.tap(find.text('Hide booking help'));
      await tester.pumpAndSettle();
      expect(find.text('Booking help'), findsOneWidget);
      expect(find.text(BookingHelp.paragraph), findsNothing);
    });

    testWidgets('Booking help leads with the help glyph, not the info glyph', (
      tester,
    ) async {
      _tall(tester);
      await _open(tester, stayTrip());
      Finder inHelp(Finder finder) =>
          find.descendant(of: find.byType(BookingHelp), matching: finder);
      expect(inHelp(findTravelIcon(TravelIcons.help)), findsOneWidget);
      expect(inHelp(findTravelIcon(TravelIcons.info)), findsNothing);
    });

    testWidgets('Copy is a 44 pt glyph button; reading Copied, with a check, '
        'it moves nothing beside it', (tester) async {
      _tall(tester);
      final semantics = tester.ensureSemantics();
      _platform(tester);
      await _open(tester, stayTrip());
      Finder inRow(Finder finder) =>
          find.descendant(of: find.byKey(_referenceRow), matching: finder);
      final reference = find.text('SYN-7Q4K-28MX');
      expect(inRow(findTravelIcon(TravelIcons.copy)), findsOneWidget);
      expect(inRow(findTravelIcon(TravelIcons.check)), findsNothing);
      final button = tester.getSize(inRow(find.byType(TextButton)));
      expect(button.width, greaterThanOrEqualTo(44));
      expect(button.height, greaterThanOrEqualTo(44));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Copy booking reference')),
        containsSemantics(isButton: true, hasTapAction: true),
      );
      final stackedAtRest = _row(tester).isStacked;
      final atRest = tester.getRect(reference);
      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(inRow(findTravelIcon(TravelIcons.check)), findsOneWidget);
      expect(inRow(findTravelIcon(TravelIcons.copy)), findsNothing);
      // The reference and the row around the action do not move.
      expect(_row(tester).isStacked, stackedAtRest);
      expect(tester.getRect(reference), atRest);
      // Still one button, with the same name, while it reads Copied.
      expect(find.bySemanticsLabel('Copy booking reference'), findsOneWidget);
      await tester.pump(ReferenceBlock.copiedFor);
      expect(inRow(findTravelIcon(TravelIcons.copy)), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a failed refresh shows its sentence under the status and '
        'retries; a lost connection is a Warning', (tester) async {
      _tall(tester);
      var calls = 0;
      await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async {
            if (calls++ == 0) {
              throw const TravelFailure('offline', uncertain: true);
            }
            return stayTrip();
          },
        ),
      );
      expect(
        find.text(
          'Connection interrupted. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<InlineNotice>(find.byType(InlineNotice)).tone,
        DjlTone.warning,
      );
      expect(findTravelIcon(TravelIcons.offline), findsOneWidget);
      // The line is always laid out, from the time the receipt opened (PM
      // decision 120).
      expect(find.text('Updated 09:00'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(find.byType(InlineNotice), findsNothing);
      expect(find.text('Updated 09:00'), findsOneWidget);
    });

    testWidgets('a refresh held by Retry-After waits before Retry', (
      tester,
    ) async {
      _tall(tester);
      var calls = 0;
      await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async {
            if (calls++ == 0) {
              throw const TravelFailure(
                'service_busy',
                status: 503,
                uncertain: true,
                retryAfter: Duration(seconds: 4),
              );
            }
            return stayTrip();
          },
        ),
      );
      expect(find.text('Try again in 4 seconds.'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Retry'))
            .onPressed,
        isNull,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.tap(find.widgetWithText(TextButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.byType(InlineNotice), findsNothing);
    });
  });

  group('Retry-After on the receipt', () {
    testWidgets('a wait holds every read: Refresh status and a resume '
        'send nothing until it is over', (tester) async {
      _tall(tester);
      var calls = 0;
      await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async {
            if (calls++ == 0) {
              throw const TravelFailure(
                'service_busy',
                status: 503,
                uncertain: true,
                retryAfter: Duration(seconds: 30),
              );
            }
            return stayTrip();
          },
        ),
      );
      expect(calls, 1);
      TextAction refresh() => tester.widget<TextAction>(
        find.widgetWithText(TextAction, 'Refresh status'),
      );
      expect(refresh().onPressed, isNull);
      // Denied: back in the foreground during the wait, nothing is sent.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(calls, 1);
      expect(find.text('Try again in 30 seconds.'), findsOneWidget);
      // Allowed: once the wait is over, Refresh status reads the trip.
      await tester.pump(const Duration(seconds: 31));
      expect(refresh().onPressed, isNotNull);
      await tester.tap(find.text('Refresh status'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.byType(InlineNotice), findsNothing);
      expect(find.text('Updated 09:00'), findsOneWidget);
    });
  });

  group('the cancellation quote sheet', () {
    for (final change in <String, Object>{
      'tripId': 'different-trip',
      'id': '',
      'currency': 'EUR',
      'feeMinor': -1,
      'refundMinor': 48601,
      'tier': 'free',
      'expiresAt': 'invalid',
      'deadlineAt': '2027-01-07T14:40:00Z',
    }.entries) {
      testWidgets('refuses a mismatched ${change.key} before confirmation', (
        tester,
      ) async {
        _tall(tester);
        final trips = FakeTripsRepository(
          onGet: (_) async => stayTrip(),
          onCancellationQuote: (_) async => CancellationQuote.fromJson({
            ...stayQuote().toJson(),
            change.key: change.value,
          }),
        );
        await _open(tester, stayTrip(), trips: trips);
        await _review(tester);
        expect(find.text('Confirm cancellation'), findsNothing);
        expect(
          find.textContaining('verify the cancellation terms'),
          findsOneWidget,
        );
        expect(find.text('Review cancellation'), findsOneWidget);
        expect(trips.cancels, isEmpty);
      });
    }

    testWidgets('refuses an already expired quote without a timer tick', (
      tester,
    ) async {
      _tall(tester);
      final trips = FakeTripsRepository(
        onGet: (_) async => stayTrip(),
        onCancellationQuote: (_) async =>
            stayQuote(expiresAt: '2027-01-07T00:00:00Z'),
      );
      await _open(tester, stayTrip(), trips: trips);
      await _review(tester);
      expect(find.text('Confirm cancellation'), findsNothing);
      expect(
        find.textContaining('This cancellation quote expired.'),
        findsOneWidget,
      );
      expect(trips.cancels, isEmpty);
    });

    testWidgets('the quote in its sheet: trip, fee, refund under the double '
        'rule, tier sentence and expiry', (tester) async {
      _tall(tester);
      final semantics = tester.ensureSemantics();
      await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => stayTrip(),
          onCancellationQuote: (_) async => stayQuote(),
        ),
      );
      await _review(tester);
      expect(find.text('Cancellation quote'), findsOneWidget);
      expect(find.text('Jan 8 – 10'), findsOneWidget);
      expect(find.text('Fee tier'), findsNothing);
      expect(find.text('USD 25.00'), findsOneWidget);
      expect(find.text('Refund to original payment'), findsOneWidget);
      expect(find.text('USD 461.00'), findsOneWidget);
      expect(
        keptText('USD 25.00 fee until Thu, Jan 7, 2027 · 15:00 (Toronto time)'),
        findsNWidgets(2),
      );
      expect(find.text('Quote expires'), findsOneWidget);
      expect(
        stampValue('Thu, Jan 7, 2027 · 09:47 (Toronto time)'),
        findsOneWidget,
      );
      expect(_pill('Confirm cancellation'), findsOneWidget);
      expect(_pill('Keep booking'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Confirm cancellation')).dy,
        lessThan(tester.getTopLeft(find.text('Keep booking')).dy),
      );
      semantics.dispose();
    });

    testWidgets('two accessibility taps on Review cancellation, then on '
        'Confirm cancellation (TalkBack, or an automation double click), '
        'send one request each', (tester) async {
      // Accessibility actions reach the handler before the next frame can
      // disable the pill, so the receipt's own guards keep single flight.
      _tall(tester);
      final semantics = tester.ensureSemantics();
      var quotes = 0;
      final confirmed = Completer<Trip>();
      final trips = await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => stayTrip(),
          onCancellationQuote: (_) async {
            quotes++;
            return stayQuote();
          },
          onCancel: (_, _) => confirmed.future,
        ),
      );
      final owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
      void twice(String label) {
        final id = tester.getSemantics(_pill(label).last).id;
        owner
          ..performAction(id, SemanticsAction.tap)
          ..performAction(id, SemanticsAction.tap);
      }

      await tester.ensureVisible(find.text('Review cancellation'));
      await tester.pumpAndSettle();
      twice('Review cancellation');
      await tester.pumpAndSettle();
      expect(quotes, 1);
      expect(find.text('Cancellation quote'), findsOneWidget);
      twice('Confirm cancellation');
      await tester.pump();
      expect(trips.cancels, hasLength(1));
      confirmed.complete(stayTrip(status: 'cancelled', version: 2));
      await tester.pumpAndSettle();
      expect(trips.cancels, hasLength(1));
      expect(statusPillFinder('Booking cancelled'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('Keep booking keeps: the quote is cleared and focus returns '
        'to Review cancellation', (tester) async {
      _tall(tester);
      final trips = await _open(tester, stayTrip());
      await _review(tester);
      await tester.tap(find.text('Keep booking'));
      await tester.pumpAndSettle();
      expect(find.text('Cancellation quote'), findsNothing);
      expect(trips.cancels, isEmpty);
      expect(
        Focus.of(tester.element(find.text('Review cancellation'))).hasFocus,
        isTrue,
      );
    });

    testWidgets('the scrim and Back mean keep too', (tester) async {
      _tall(tester);
      final trips = await _open(tester, stayTrip());
      await _review(tester);
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
      expect(find.text('Cancellation quote'), findsNothing);
      await _review(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Cancellation quote'), findsNothing);
      expect(find.byType(ReceiptPage), findsOneWidget);
      expect(trips.cancels, isEmpty);
    });

    for (final target in [TargetPlatform.android, TargetPlatform.iOS]) {
      testWidgets('$target: while confirming the sheet stays and Back is held; '
          'confirmed, the receipt updates in place', (tester) async {
        _tall(tester);
        final semantics = tester.ensureSemantics();
        final platform = _platform(tester);
        final confirmed = Completer<Trip>();
        final trips = await _open(
          tester,
          stayTrip(),
          platform: target,
          trips: FakeTripsRepository(
            onGet: (_) async => stayTrip(),
            onCancellationQuote: (_) async => stayQuote(),
            onCancel: (_, _) => confirmed.future,
          ),
        );
        await _review(tester);
        await tester.tap(find.text('Confirm cancellation'));
        await tester.pump();
        expect(trips.cancels, [('SYN-7Q4K-28MX', 'synthetic-cancel-quote')]);
        expect(_onPressed(tester, 'Confirm cancellation'), isNull);
        expect(_onPressed(tester, 'Keep booking'), isNull);
        // Back, the scrim and a swipe down all leave the sheet in place.
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tapAt(const Offset(200, 10));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.drag(
          find.text('Cancellation quote'),
          const Offset(0, 500),
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Cancellation quote'), findsOneWidget);
        expect(find.byType(ReceiptPage), findsOneWidget);
        expect(trips.cancels, hasLength(1));

        tester.takeAnnouncements();
        confirmed.complete(
          stayTrip(
            status: 'cancelled',
            version: 2,
            refundStatus: 'pending',
            cancellation: null,
          ),
        );
        await tester.pump();
        // The status row is one polite live region reading the new status
        // alone, even while the old pill fades out under the new one.
        expect(
          tester.getSemantics(find.byKey(receiptStatusKey)),
          containsSemantics(label: 'Booking cancelled', isLiveRegion: true),
        );
        await tester.pumpAndSettle();
        expect(find.text('Cancellation quote'), findsNothing);
        expect(statusPillFinder('Booking cancelled'), findsOneWidget);
        expect(
          tester.getSemantics(find.byKey(receiptStatusKey)),
          containsSemantics(label: 'Booking cancelled', isLiveRegion: true),
        );
        // VoiceOver does not read live regions, so iOS hears an announcement;
        // TalkBack reads the live region, so Android hears it once, not twice.
        final heard = tester.takeAnnouncements().map((a) => a.message);
        if (target == TargetPlatform.iOS) {
          expect(heard, contains('Booking cancelled'));
        } else {
          expect(heard, isNot(contains('Booking cancelled')));
        }
        expect(platform.haptics, contains('HapticFeedbackType.mediumImpact'));
        expect(
          Focus.of(
            tester.element(statusPillFinder('Booking cancelled')),
          ).hasFocus,
          isTrue,
        );
        expect(find.text('Review cancellation'), findsNothing);
        expect(find.byType(RefundTracker), findsOneWidget);
        // Back works again once the server has answered.
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(ReceiptPage), findsNothing);
        semantics.dispose();
      });
    }

    testWidgets('an uncertain answer keeps the quote and the same confirm', (
      tester,
    ) async {
      _tall(tester);
      var attempts = 0;
      final trips = await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => stayTrip(),
          onCancellationQuote: (_) async => stayQuote(),
          onCancel: (_, _) async {
            if (attempts++ == 0) {
              throw const TravelFailure('offline', uncertain: true);
            }
            return stayTrip(status: 'cancelled', version: 2);
          },
        ),
      );
      await _review(tester);
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pumpAndSettle();
      expect(find.text('Cancellation quote'), findsOneWidget);
      expect(
        find.text(
          'Connection interrupted. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      expect(_onPressed(tester, 'Confirm cancellation'), isNotNull);
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pumpAndSettle();
      expect(trips.cancels, [
        ('SYN-7Q4K-28MX', 'synthetic-cancel-quote'),
        ('SYN-7Q4K-28MX', 'synthetic-cancel-quote'),
      ]);
      expect(statusPillFinder('Booking cancelled'), findsOneWidget);
    });

    testWidgets('a refusal closes the sheet and shows on the receipt under '
        'Review cancellation', (tester) async {
      _tall(tester);
      await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => stayTrip(),
          onCancellationQuote: (_) async => stayQuote(),
          onCancel: (_, _) async =>
              throw const TravelFailure('not_cancellable', status: 409),
        ),
      );
      await _review(tester);
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pumpAndSettle();
      expect(find.text('Cancellation quote'), findsNothing);
      final message = find.text(
        'This trip cannot be cancelled online. Check the booking terms.',
      );
      expect(message, findsOneWidget);
      expect(
        tester.getTopLeft(message).dy,
        greaterThan(tester.getTopLeft(find.text('Review cancellation')).dy),
      );
    });

    testWidgets('past the last deadline the receipt is read again to tier '
        'none', (tester) async {
      _tall(tester);
      var refused = false;
      final trips = await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => refused
              ? stayTrip(cancellation: const {'tier': 'none'}, version: 2)
              : stayTrip(),
          onCancellationQuote: (_) async => stayQuote(),
          onCancel: (_, _) async {
            refused = true;
            throw const TravelFailure('cancellation_deadline', status: 409);
          },
        ),
      );
      final reads = trips.gets.length;
      await _review(tester);
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pumpAndSettle();
      expect(trips.gets.length, reads + 1);
      expect(find.text('Not available online'), findsOneWidget);
      expect(find.text('Review cancellation'), findsNothing);
      // The API's CANCELLATION_DEADLINE reads its own sentence (PM decision
      // 80).
      expect(
        find.text('The cancellation deadline has passed.'),
        findsOneWidget,
      );
    });

    testWidgets('a quote request held by Retry-After waits under Review '
        'cancellation', (tester) async {
      _tall(tester);
      var calls = 0;
      await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => stayTrip(),
          onCancellationQuote: (_) async {
            if (calls++ == 0) {
              throw const TravelFailure(
                'rate_limited',
                status: 429,
                retryAfter: Duration(seconds: 5),
              );
            }
            return stayQuote();
          },
        ),
      );
      await _review(tester);
      expect(find.text('Too many attempts.'), findsOneWidget);
      expect(find.text('Try again in 5 seconds.'), findsOneWidget);
      expect(_onPressed(tester, 'Review cancellation'), isNull);
      await tester.pump(const Duration(seconds: 6));
      await tester.tap(find.text('Review cancellation'));
      await tester.pumpAndSettle();
      expect(find.text('Cancellation quote'), findsOneWidget);
      expect(find.text('Too many attempts.'), findsNothing);
    });

    testWidgets('a confirm held by Retry-After keeps the quote and waits '
        'under the actions', (tester) async {
      _tall(tester);
      var attempts = 0;
      await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => stayTrip(),
          onCancellationQuote: (_) async =>
              stayQuote(expiresAt: '2027-01-07T20:00:00.000Z'),
          onCancel: (_, _) async {
            if (attempts++ == 0) {
              throw const TravelFailure(
                'service_busy',
                status: 503,
                uncertain: true,
                retryAfter: Duration(seconds: 20),
              );
            }
            return stayTrip(status: 'cancelled', version: 2);
          },
        ),
      );
      await _review(tester);
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Try again in 20 seconds.'), findsOneWidget);
      expect(_onPressed(tester, 'Confirm cancellation'), isNull);
      expect(_onPressed(tester, 'Keep booking'), isNotNull);
      await tester.pump(const Duration(seconds: 21));
      expect(_onPressed(tester, 'Confirm cancellation'), isNotNull);
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pumpAndSettle();
      expect(statusPillFinder('Booking cancelled'), findsOneWidget);
    });

    testWidgets('a quote that expires while open is replaced in place; '
        'Review cancellation asks again', (tester) async {
      _tall(tester);
      final platform = _platform(tester);
      var quotes = 0;
      await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => stayTrip(),
          onCancellationQuote: (_) async => quotes++ == 0
              ? stayQuote(expiresAt: '2027-01-07T14:10:00.000Z')
              : stayQuote(expiresAt: '2027-01-07T19:00:00.000Z'),
        ),
      );
      await _review(tester);
      await tester.pump(const Duration(minutes: 15));
      await tester.pump();
      expect(find.text('Confirm cancellation'), findsNothing);
      expect(
        find.text(
          'This cancellation quote expired. Review cancellation again to see '
          'the current fee.',
        ),
        findsOneWidget,
      );
      // The warning haptic, once (mobile.md 4.7).
      expect(
        platform.haptics.where((h) => h == 'HapticFeedbackType.heavyImpact'),
        hasLength(1),
      );
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Review cancellation'),
        ),
      );
      await tester.pumpAndSettle();
      expect(quotes, 2);
      expect(find.text('Confirm cancellation'), findsOneWidget);
      expect(find.textContaining('quote expired'), findsNothing);
    });

    testWidgets('an expired quote\'s Review cancellation waits for the '
        'read the expiry started, then asks again', (tester) async {
      _tall(tester);
      final reads = <Completer<Trip>>[];
      var quotes = 0;
      await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) {
            if (reads.isEmpty) {
              reads.add(Completer<Trip>()..complete(stayTrip()));
            } else {
              reads.add(Completer<Trip>());
            }
            return reads.last.future;
          },
          onCancellationQuote: (_) async => quotes++ == 0
              ? stayQuote(expiresAt: '2027-01-07T14:10:00.000Z')
              : stayQuote(expiresAt: '2027-01-07T19:00:00.000Z'),
        ),
      );
      await _review(tester);
      await tester.pump(const Duration(minutes: 15));
      await tester.pump();
      final review = find.descendant(
        of: find.byType(BottomSheet),
        matching: _pill('Review cancellation'),
      );
      // Denied while the trip is read again: a tap would do nothing.
      expect(reads, hasLength(2));
      expect(tester.widget<ButtonStyleButton>(review).onPressed, isNull);
      reads.last.complete(stayTrip());
      await tester.pump();
      await tester.pump();
      // Allowed once the read has answered with the same version.
      expect(tester.widget<ButtonStyleButton>(review).onPressed, isNotNull);
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(quotes, 2);
      expect(find.text('Confirm cancellation'), findsOneWidget);
    });

    testWidgets('a newer version of the trip closes the open quote', (
      tester,
    ) async {
      _tall(tester);
      var reads = 0;
      await _open(
        tester,
        stayTrip(),
        trips: FakeTripsRepository(
          onGet: (_) async => ++reads > 1 ? stayTrip(version: 2) : stayTrip(),
          onCancellationQuote: (_) async => stayQuote(),
        ),
      );
      await _review(tester);
      expect(find.text('Cancellation quote'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.text('Cancellation quote'), findsNothing);
      expect(find.text('Review cancellation'), findsOneWidget);
    });

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('$platform: the receipt and its sheet lay out at 200%', (
        tester,
      ) async {
        _tall(tester, width: 390, height: 844);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _open(tester, stayTrip(), platform: platform);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Review cancellation'),
          300,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Review cancellation'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Cancellation quote'), findsOneWidget);
        // From 150% text the actions end the sheet's scroll (PM decision
        // 100): scroll the sheet to them.
        await tester.scrollUntilVisible(
          find.text('Keep booking'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        expect(
          tester.getBottomLeft(find.text('Keep booking')).dy,
          lessThan(844),
        );
      });
    }
  });

  group('the refund tracker', () {
    testWidgets('a pending refund: the Ink tracker above the record, '
        'refunded USD 0.00 until it settles (PM decision 120)', (tester) async {
      _tall(tester);
      final cancelled = stayTrip(
        status: 'cancelled',
        refundStatus: 'pending',
        cancellation: null,
      );
      await _open(tester, cancelled);
      final tracker = tester.widget<RefundTracker>(find.byType(RefundTracker));
      expect(tracker.stage, RefundStage.pending);
      expect(find.text('Refunded'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(RefundTracker)).dy,
        lessThan(tester.getTopLeft(find.text('Cancellation')).dy),
      );
      expect(find.text('Review cancellation'), findsNothing);
    });

    testWidgets('settled: the refunded amount once, in the tracker', (
      tester,
    ) async {
      _tall(tester);
      await _open(
        tester,
        stayTrip(
          status: 'cancelled',
          paymentStatus: 'refunded',
          refundStatus: 'settled',
          refundedMinor: 46100,
          cancellation: null,
        ),
      );
      expect(
        tester.widget<RefundTracker>(find.byType(RefundTracker)).stage,
        RefundStage.settled,
      );
      expect(find.text('USD 461.00'), findsOneWidget);
      // The payment label and the tracker's refunded line.
      expect(find.text('Refunded'), findsNWidgets(2));
    });

    testWidgets('cancelled with no refund state shows no tracker; a refunded '
        'amount then sits in the stub', (tester) async {
      _tall(tester);
      await _open(
        tester,
        stayTrip(status: 'cancelled', refundedMinor: 2000, cancellation: null),
      );
      expect(find.byType(RefundTracker), findsNothing);
      expect(find.text('Refunded'), findsOneWidget);
      expect(find.text('USD 20.00'), findsOneWidget);
    });
  });
}

/// The status pill reading [label].
Finder statusPillFinder(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(StatusPill));
