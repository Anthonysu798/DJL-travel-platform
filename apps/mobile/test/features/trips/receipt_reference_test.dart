// The receipt's booking reference and title at the reader's text size
// (docs/design/mobile.md 6.11 and 7.2, PM decisions 75, 77 and 82), measured
// with Geist itself: the copy action stays beside the reference while the
// whole reference fits there and moves under it otherwise (always from
// 150%), and the reference is one line that never breaks at its hyphens. In
// a file of its own because it loads the brand fonts.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../goldens/harness.dart' show loadBrandFonts;
import '../../support/fakes.dart';
import 'trip_fixtures.dart';

const _reference = 'SYN-7Q4K-28MX';

/// The booking reference with its copy action.
const _referenceRow = ValueKey('booking-reference-row');

/// Shows the receipt for [trip] pushed over a plain screen, [width] points
/// wide, at [scale] text.
Future<void> _open(
  WidgetTester tester, {
  required double width,
  double scale = 1,
  Trip? trip,
}) async {
  await tester.runAsync(loadBrandFonts);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1600);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final shown = trip ?? stayTrip();
  final session = await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    TestApp(
      services: testServices(
        session,
        trips: FakeTripsRepository(onGet: (_) async => shown),
      ),
      home: const Scaffold(body: Center(child: Text('Under the receipt'))),
    ),
  );
  AppNavigator.push(
    tester.element(find.text('Under the receipt')),
    ReceiptRoute(shown),
  );
  await tester.pumpAndSettle();
}

RenderFitRow _row(WidgetTester tester) =>
    tester.renderObject<RenderFitRow>(find.byKey(_referenceRow));

/// The paragraph [text] draws: under its [Text], which a selectable
/// reference wraps in its text cursor region (PM decision 101).
RenderParagraph _paragraph(WidgetTester tester, Finder text) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)),
    );

/// How many lines the paragraph [text] finds is set on.
int _lines(WidgetTester tester, Finder text) {
  final paragraph = _paragraph(tester, text);
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(
      baseOffset: 0,
      extentOffset: paragraph.text.toPlainText().length,
    ),
  );
  return boxes.map((box) => box.top.round()).toSet().length;
}

void main() {
  group('the booking reference', () {
    for (final (width, scale, stacked) in [
      (420.0, 1.0, false),
      (600.0, 1.3, false),
      (320.0, 1.3, true),
      (420.0, 1.5, true),
      // From 150% it moves under even where the reference would fit beside.
      (600.0, 1.5, true),
      (402.0, 2.0, true),
    ]) {
      testWidgets('at ${(scale * 100).round()}% text in ${width.round()} pt, '
          'Copy ${stacked ? 'moves under' : 'stays beside'} the reference, '
          'which never breaks', (tester) async {
        await _open(tester, width: width, scale: scale);
        expect(tester.takeException(), isNull);
        expect(_row(tester).isStacked, stacked);
        final reference = find.text(_reference);
        final copy = tester.getRect(find.text('Copy'));
        final drawn = tester.getRect(reference);
        if (stacked) {
          expect(copy.top, greaterThanOrEqualTo(drawn.bottom));
        } else {
          expect(copy.left, greaterThanOrEqualTo(drawn.right));
        }
        // One line, never broken at a hyphen, inside the reference block.
        expect(_lines(tester, reference), 1);
        expect(_paragraph(tester, reference).didExceedMaxLines, isFalse);
        expect(
          drawn.right,
          lessThanOrEqualTo(tester.getRect(find.byKey(_referenceRow)).right),
        );
      });
    }

    testWidgets('it is set smaller only when it cannot fit on one line at '
        'the reader\'s size, and never below the body size', (tester) async {
      Future<double> drawnHeight(double scale) async {
        await _open(tester, width: 402, scale: scale);
        final height = tester.getRect(find.text(_reference)).height;
        await tester.pumpWidget(const SizedBox());
        return height;
      }

      // 21 pt (18.34 on the compact scale) at a 1.15 line height, at the
      // reader's size up to 150%.
      final size = DjlType.compactSize(21);
      expect(
        await drawnHeight(1.0),
        moreOrLessEquals(size * 1.15, epsilon: .5),
      );
      expect(
        await drawnHeight(1.5),
        moreOrLessEquals(size * 1.5 * 1.15, epsilon: .5),
      );
      // At 200% the whole reference does not fit a 402 pt phone's block, so
      // it is set below its 2x size, and still above the body size.
      final at200 = await drawnHeight(2.0);
      expect(at200, lessThan(size * 2 * 1.15 - .5));
      expect(at200, greaterThan(16 * 1.15));
    });

    testWidgets('reading Copied moves neither the action nor the reference '
        'at any size', (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      for (final (width, scale) in [
        (402.0, 1.0),
        // Widths where "Copied" would no longer fit beside the reference
        // if "Copy" had not kept its room.
        (366.0, 1.0),
        (414.0, 1.2),
        (402.0, 1.3),
        (600.0, 1.3),
        (402.0, 1.5),
        (402.0, 2.0),
      ]) {
        await _open(tester, width: width, scale: scale);
        final reference = find.text(_reference);
        final atRest = tester.getRect(reference);
        final stacked = _row(tester).isStacked;
        await tester.tap(find.text('Copy'));
        await tester.pump();
        expect(find.text('Copied'), findsOneWidget);
        expect(tester.getRect(reference), atRest, reason: '$width $scale');
        expect(_row(tester).isStacked, stacked, reason: '$width $scale');
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('the receipt title', () {
    testWidgets('a title that fits follows the reader to the 150% cap', (
      tester,
    ) async {
      await _open(tester, width: 360, scale: 2);
      final title = find.text('The Harbourfront');
      expect(tester.widget<Text>(title).textScaler, isNull);
      expect(MediaQuery.textScalerOf(tester.element(title)).scale(10), 15);
    });

    testWidgets('a word wider than the line is set smaller to fit, never '
        'broken', (tester) async {
      const long = 'Lakeshoreboardwalkhotel';
      await _open(tester, width: 360, scale: 2, trip: stayTrip(title: long));
      expect(tester.takeException(), isNull);
      expect(_lines(tester, find.text(long)), 1);
      expect(
        tester.widget<Text>(find.text(long)).textScaler!.scale(10),
        lessThan(15),
      );
    });
  });
}
