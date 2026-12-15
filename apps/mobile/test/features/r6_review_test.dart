// Round R6, independent review: defects found after the integrate step,
// each test failing on the integrate build and passing with the fix.
//
// * Decision 120: inside the receipt's status header nothing moves when the
//   booking's state changes. Each row keeps the room of every state the
//   header could reach since the receipt opened, so at 200% the "Updated"
//   line, the two progress rows and the Refresh control keep their place on
//   every frame (before, the reserved room shrank to the new state's own
//   labels and the "Updated" line jumped up about 78 pt inside the held
//   header), with animations on and off, on iOS and Android.
// * Decision 120: the ledger's Payment row keeps the room of every payment
//   label it can come to read, so a decline ("Authorization released", two
//   lines at 200% on the iPhone) never pushes "Accepted total" and the
//   Cancellation document down.
// * Decision 124: checkout's section titles keep the 1.5x title cap beyond
//   200% (the title-cap tests covered Explore, hotel detail and the
//   destination picker, not checkout's section heads).
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show HomeShell, travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart'
    show CheckoutSectionHead;
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/features/trips/presentation/view_models/trip_labels.dart';
import 'package:djl_travel/features/trips/presentation/widgets/receipt_parts.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import '../support/text_scan.dart' show splitWords;
import 'checkout/checkout_fixtures.dart';
import 'r6_text_scan_test.dart'
    show ScanDevice, launchScan, scanAndroid, scanIPhone, scanServices;
import 'trips/trip_fixtures.dart';

/// A golden device's screen: logical width, safe areas and platform.
class _Device {
  const _Device(this.name, this.width, this.top, this.bottom, this.platform);

  final String name;
  final double width;
  final double top;
  final double bottom;
  final TargetPlatform platform;
}

const _iPhone = _Device('iOS', 402, 62, 34, TargetPlatform.iOS);
const _android = _Device('Android', 411, 36, 24, TargetPlatform.android);
const _devices = [_iPhone, _android];

String _pct(double scale) => '${(scale * 100).round()}%';

/// Opens the receipt for [initial] over a plain page, on [device] at [scale]
/// text, on a screen tall enough to lay the whole receipt out unscrolled,
/// with the first read held until the test answers it with [read].
Future<void> _open(
  WidgetTester tester,
  _Device device,
  Trip initial,
  Completer<Trip> read, {
  required double scale,
  bool reduced = false,
}) async {
  await tester.runAsync(loadBrandFonts);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(device.width, 2800);
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final session = await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    AppScope(
      services: testServices(
        session,
        trips: FakeTripsRepository(onGet: (_) => read.future),
      ),
      child: MaterialApp(
        theme: travelAppTheme(platform: device.platform),
        onGenerateRoute: AppRouter.onGenerateRoute,
        onUnknownRoute: AppRouter.onUnknownRoute,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        ),
        home: const Scaffold(body: Center(child: Text('Under the receipt'))),
      ),
    ),
  );
  AppNavigator.push(
    tester.element(find.text('Under the receipt')),
    ReceiptRoute(initial),
  );
  await tester.pumpAndSettle();
}

Finder _onReceipt(Finder finder) =>
    find.descendant(of: find.byType(ReceiptPage), matching: finder);

/// The top of each part of the status header on screen: the Refresh
/// control, the payment row, the booking row and the "Updated" line.
Map<String, double> _headerParts(WidgetTester tester) {
  final rows = find
      .descendant(
        of: find.byType(PendingProgress),
        matching: find.byType(RichText),
      )
      .evaluate()
      .toList();
  expect(rows, hasLength(2), reason: 'the payment row and the booking row');
  double top(Element element) =>
      (element.renderObject! as RenderBox).localToGlobal(Offset.zero).dy;
  return {
    'refresh': tester.getTopLeft(_onReceipt(find.text('Refresh status'))).dy,
    'payment row': top(rows[0]),
    'booking row': top(rows[1]),
    'updated': tester
        .getTopLeft(_onReceipt(find.textContaining('Updated ')))
        .dy,
  };
}

void main() {
  _headerPartsTests();
  _ledgerTests();
  _checkoutTitleTests();
}

void _headerPartsTests() {
  group('decision 120: nothing inside the status header moves', () {
    final pending = stayTrip(status: 'pending', paymentStatus: 'authorized');
    final settling = stayTrip(
      status: 'cancellation_pending',
      refundStatus: 'pending',
      version: 2,
      cancellation: const {'tier': 'none'},
    );
    final cases = <(String, Trip, Trip)>[
      ('pending to confirmed', pending, stayTrip()),
      (
        'pending to declined',
        pending,
        stayTrip(status: 'declined', paymentStatus: 'voided'),
      ),
      (
        'cancellation pending to cancelled and refunded',
        settling,
        stayTrip(
          status: 'cancelled',
          paymentStatus: 'refunded',
          refundStatus: 'settled',
          refundedMinor: 46100,
          version: 3,
          cancellation: const {'tier': 'none'},
        ),
      ),
    ];
    for (final device in _devices) {
      for (final reduced in const [false, true]) {
        for (final (name, from, to) in cases) {
          testWidgets('${device.name} at 200%, animations '
              '${reduced ? 'off' : 'on'}: $name, the Refresh control, both '
              'progress rows and the "Updated" line keep their place', (
            tester,
          ) async {
            final read = Completer<Trip>();
            await _open(tester, device, from, read, scale: 2, reduced: reduced);
            final before = _headerParts(tester);
            read.complete(to);
            for (var frame = 0; frame < 40; frame++) {
              await tester.pump(const Duration(milliseconds: 16));
              expect(
                _headerParts(tester),
                before,
                reason: 'frame $frame: a part of the header moved',
              );
            }
            await tester.pumpAndSettle();
            expect(_headerParts(tester), before);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    testWidgets('allowed: a receipt opened in its final state reserves only '
        'its own labels (nothing is added to a cancelled receipt)', (
      tester,
    ) async {
      final read = Completer<Trip>();
      final cancelled = stayTrip(
        status: 'cancelled',
        paymentStatus: 'refunded',
        refundStatus: 'settled',
        refundedMinor: 46100,
        version: 3,
        cancellation: const {'tier': 'none'},
      );
      await _open(tester, _iPhone, cancelled, read, scale: 2);
      final header = tester.getSize(
        find.byKey(const ValueKey('receipt-status-header')),
      );
      read.complete(cancelled);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('receipt-status-header'))),
        header,
      );
      expect(receiptHeaderStatuses(cancelled), ['cancelled']);
      expect(receiptHeaderPayments(cancelled), ['refunded']);
    });
  });
}

void _ledgerTests() {
  group('decision 120: the ledger keeps its room when the payment changes', () {
    for (final device in _devices) {
      for (final scale in const [1.0, 2.0]) {
        for (final reduced in const [false, true]) {
          testWidgets('${device.name} at ${_pct(scale)}, animations '
              '${reduced ? 'off' : 'on'}: pending to declined, "Accepted '
              'total" and the Cancellation document stay where they were', (
            tester,
          ) async {
            final read = Completer<Trip>();
            await _open(
              tester,
              device,
              stayTrip(status: 'pending', paymentStatus: 'authorized'),
              read,
              scale: scale,
              reduced: reduced,
            );
            Map<String, double> parts() => {
              'accepted total': tester
                  .getTopLeft(_onReceipt(find.text('Accepted total')))
                  .dy,
              'cancellation': tester
                  .getTopLeft(_onReceipt(find.text('Cancellation')))
                  .dy,
            };
            final before = parts();
            read.complete(
              stayTrip(status: 'declined', paymentStatus: 'voided'),
            );
            for (var frame = 0; frame < 30; frame++) {
              await tester.pump(const Duration(milliseconds: 16));
              expect(parts(), before, reason: 'frame $frame');
            }
            await tester.pumpAndSettle();
            expect(parts(), before);
            // The ledger reads the payment as the server reports it now.
            expect(
              _onReceipt(find.text('Authorization released')),
              findsWidgets,
            );
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}

void _checkoutTitleTests() {
  group('decision 124: checkout\'s section titles keep the 1.5x title cap', () {
    for (final (ScanDevice device, double scale) in [
      (scanIPhone, 3.1),
      (scanAndroid, 2.0),
    ]) {
      testWidgets('${device.name} at ${_pct(scale)}: every section title on '
          'checkout is set at most 1.5x and breaks inside no word', (
        tester,
      ) async {
        await launchScan(
          tester,
          device,
          scale,
          await scanServices(today: compNow),
        );
        AppNavigator.push(
          tester.element(find.byType(HomeShell)),
          CheckoutRoute(compStay()),
        );
        await tester.pumpAndSettle();
        final scroll = tester
            .state<ScrollableState>(
              find
                  .byWidgetPredicate(
                    (widget) =>
                        widget is Scrollable &&
                        widget.axisDirection == AxisDirection.down,
                  )
                  .last,
            )
            .position;
        final seen = <String>{};
        for (
          var offset = 0.0;
          offset <= scroll.maxScrollExtent;
          offset += scroll.viewportDimension / 2
        ) {
          scroll.jumpTo(offset);
          await tester.pump();
          // Checkout's own heads (decision 132 (19)) count as section
          // titles too.
          for (final element
              in find
                  .byWidgetPredicate(
                    (w) => w is SectionHead || w is CheckoutSectionHead,
                  )
                  .evaluate()) {
            final paragraph = tester.renderObject<RenderParagraph>(
              find
                  .descendant(
                    of: find.byElementPredicate((e) => e == element),
                    matching: find.byType(RichText),
                  )
                  .first,
            );
            final title = paragraph.text.toPlainText();
            seen.add(title);
            // Decision 132 (19): past the cap a checkout heading grows with
            // its field labels so it is never smaller than them, and no
            // further.
            final head = element.widget;
            final cap = head is CheckoutSectionHead
                ? CheckoutSectionHead.capFor(
                    MediaQuery.textScalerOf(element),
                    DjlType.of(element).section,
                    head.fieldLabel,
                  )
                : DjlType.titleScaleCap;
            expect(
              paragraph.textScaler.scale(10) / 10,
              lessThanOrEqualTo(cap + .001),
              reason: '"$title" past the title cap',
            );
            expect(splitWords(paragraph), isEmpty, reason: '"$title"');
          }
        }
        expect(seen, contains('Test payment'));
        expect(tester.takeException(), isNull);
      }, variant: TargetPlatformVariant.only(device.platform));
    }
  });
}
