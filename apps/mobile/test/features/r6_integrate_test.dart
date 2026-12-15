// Round R6, integrate step: what the golden review and the device runs
// found once the lanes and the text step met.
//
// * Decisions 93 and 124 on the receipt: the Cancellation document's terms
//   ("Cancel before the deadline for a refund less a USD 25.00 fee.") keep
//   "USD 25.00" on one line, as the offer and checkout already do. The
//   receipt drew them as a plain Text, so the Android golden phone at 100%
//   broke them "… less a USD / 25.00 fee." in the pending, held, declined,
//   needs-attention and cancelled receipts. A screen reader still hears the
//   exact words.
// * Decision 125 (10): the device journey's helpers tap only what a finger
//   could reach. Run on the golden devices' screens (the iPhone's 62 pt
//   status bar, the Android phone's floating price stub), with a missed tap
//   fatal, the hotel, flight and car journeys pass on iOS and Android with
//   animations on and off.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/booking_journey.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/text_scan.dart';
import 'trips/trip_fixtures.dart';

const _terms = 'Cancel before the deadline for a refund less a USD 25.00 fee.';

/// The receipt pushed over another screen, as the app opens it.
Widget _receipt(AppServices services, Trip trip) => Navigator(
  onGenerateInitialRoutes: (navigator, initialRoute) => [
    MaterialPageRoute<void>(builder: (_) => const SizedBox.expand()),
    MaterialPageRoute<void>(
      builder: (_) => ReceiptPage(
        session: services.session,
        repository: services.trips,
        initial: trip,
      ),
    ),
  ],
);

Future<void> _openReceipt(
  WidgetTester tester,
  Device device,
  Trip trip, {
  double scale = 1,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, Reader(textScale: scale));
  // Tall enough that the Cancellation document is laid out on screen.
  tester.view.physicalSize = Size(device.physical.width, 3200 * device.ratio);
  final services = testServices(
    await testSession(signedInAs: 'traveler_A'),
    trips: FakeTripsRepository(
      onGet: (_) async => trip,
      onCancellationQuote: (_) async => stayQuote(),
    ),
  );
  await tester.pumpWidget(
    AppScope(
      services: services,
      child: themed(device, _receipt(services, trip)),
    ),
  );
  await settle(tester);
}

/// The paragraph drawing the receipt's terms, read with its no-break spaces
/// as spaces.
RenderParagraph _termsParagraph() => paragraphsOnScreen().singleWhere(
  (paragraph) => paragraph.text.toPlainText().replaceAll(' ', ' ') == _terms,
);

void main() {
  group('decisions 93 and 124: the receipt\'s Cancellation terms keep '
      '"USD 25.00" whole', () {
    final states = <String, Trip>{
      'pending': stayTrip(status: 'pending', paymentStatus: 'authorized'),
      'held': stayTrip(status: 'held', paymentStatus: 'not_started'),
      'declined': stayTrip(status: 'declined', paymentStatus: 'not_started'),
      'needs attention': stayTrip(status: 'recovery_required'),
      // A cancelled receipt (refund pending) no longer shows the
      // forward-looking terms (PM decision 129 (11)).
    };
    for (final device in devices) {
      for (final scale in const [1.0, 1.3, 1.5, 2.0]) {
        for (final MapEntry(key: name, value: trip) in states.entries) {
          testWidgets('allowed: ${device.name} at '
              '${(scale * 100).round()}%, $name: no line splits a unit and '
              'the words read as written', (tester) async {
            final semantics = tester.ensureSemantics();
            await _openReceipt(tester, device, trip, scale: scale);
            final terms = _termsParagraph();
            expect(paragraphDefects(terms), isEmpty);
            expect(
              drawnLines(terms).map((line) => line.replaceAll(' ', ' ')),
              isNot(contains(endsWith('USD'))),
            );
            // A screen reader hears the exact words.
            expect(keptText(_terms), findsOneWidget);
            expect(
              find.bySemanticsLabel(RegExp(RegExp.escape(_terms))),
              findsWidgets,
            );
            expect(tester.takeException(), isNull);
            semantics.dispose();
          });
        }
      }
    }

    testWidgets('denied: a plain Text of the same terms in the same column '
        'splits "USD" from "25.00" on the Android phone at 100%', (
      tester,
    ) async {
      await _openReceipt(
        tester,
        androidPhone,
        stayTrip(status: 'declined', paymentStatus: 'not_started'),
      );
      final kept = _termsParagraph();
      final width = kept.size.width;
      final style = kept.text.style;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: Text(_terms, style: style),
            ),
          ),
        ),
      );
      final plain = tester.renderObject<RenderParagraph>(find.text(_terms));
      expect(paragraphDefects(plain), isNotEmpty);
    });
  });

  // PM decision 130 (1): a cancelled or cancellation-pending receipt's
  // Cancellation document keeps its slot and holds one sentence instead of
  // the terms; the scan the terms had runs over it (round R8 review).
  group('decision 130 (1): the cancelled and cancellation-pending sentences '
      'read whole', () {
    final states = <String, (Trip, String)>{
      'refund pending': (
        stayTrip(
          status: 'cancelled',
          refundStatus: 'pending',
          cancellation: null,
        ),
        'This booking is cancelled. No further changes can be made.',
      ),
      'cancellation pending': (
        stayTrip(status: 'cancellation_pending', cancellation: null),
        'Cancellation requested. This receipt updates when the supplier '
            'confirms.',
      ),
    };
    for (final device in devices) {
      for (final scale in const [1.0, 1.3, 1.5, 2.0]) {
        for (final MapEntry(key: name, value: (trip, sentence))
            in states.entries) {
          testWidgets('allowed: ${device.name} at '
              '${(scale * 100).round()}%, $name: the sentence, no terms, no '
              'line defect', (tester) async {
            final semantics = tester.ensureSemantics();
            await _openReceipt(tester, device, trip, scale: scale);
            final paragraph = paragraphsOnScreen().singleWhere(
              (p) => p.text.toPlainText().replaceAll('\u00a0', ' ') == sentence,
            );
            expect(paragraphDefects(paragraph), isEmpty);
            expect(
              paragraphsOnScreen().where(
                (p) => p.text.toPlainText().replaceAll('\u00a0', ' ') == _terms,
              ),
              isEmpty,
            );
            expect(
              find.bySemanticsLabel(RegExp(RegExp.escape(sentence))),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
            semantics.dispose();
          });
        }
      }
    }
  });

  group('decision 125 (10): the journey helpers tap only reachable '
      'targets', () {
    for (final device in devices) {
      for (final reduced in const [false, true]) {
        final motion = reduced ? 'animations off' : 'animations on';
        for (final (name, journey) in [
          ('hotel and flight', runBookingJourney),
          ('car', runCarJourney),
        ]) {
          testWidgets('allowed: ${device.name}, $motion: the $name journey '
              'passes on the golden phone with every tap reaching its '
              'target', (tester) async {
            await tester.runAsync(loadBrandFonts);
            applyDevice(tester, device, Reader(reduceMotion: reduced));
            tester.view.physicalSize = device.physical;
            debugDefaultTargetPlatformOverride = device.platform;
            final fatal = WidgetController.hitTestWarningShouldBeFatal;
            WidgetController.hitTestWarningShouldBeFatal = true;
            try {
              await journey(tester);
              expect(find.text('My Trips'), findsWidgets);
            } finally {
              WidgetController.hitTestWarningShouldBeFatal = fatal;
              debugDefaultTargetPlatformOverride = null;
            }
          });
        }
      }
    }
  });
}
