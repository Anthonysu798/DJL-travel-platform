// Check measured Home tab targets and text, including the narrowest
// supported device. Neither text nor the selection marker can escape its cell.
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../goldens/harness.dart' show loadBrandFonts;
import '../../support/fakes.dart';
import '../../support/finders.dart';

const _labels = ['Hotels', 'Flights', 'Cars'];

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  required double scale,
  required TargetPlatform platform,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 4000);
  addTearDown(tester.view.reset);
  final services = testServices(await testSession());
  await tester.pumpWidget(
    TestApp(
      services: services,
      platform: platform,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: HomeShell(services: services),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _product(String label) =>
    find.ancestor(of: vertical(label), matching: find.byType(InkWell)).first;
Finder _line(String label) => find
    .descendant(of: _product(label), matching: find.byType(AnimatedContainer))
    .last;
Rect _painted(WidgetTester tester, Finder target) {
  final box = tester.renderObject<RenderBox>(target);
  return MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  const phones = [
    ('Android 320 dp', 320.0, TargetPlatform.android, DjlSpace.targetAndroid),
    ('iPhone 402 pt', 402.0, TargetPlatform.iOS, DjlSpace.targetIos),
    ('Android 360 dp', 360.0, TargetPlatform.android, DjlSpace.targetAndroid),
  ];
  for (final (phone, width, platform, target) in phones) {
    for (final scale in const [1.0, 2.0, 3.12]) {
      testWidgets('$phone at ${(scale * 100).round()}%: Hotels, Flights and '
          'Cars all in view without scrolling, whole, on their targets', (
        tester,
      ) async {
        await _pump(tester, width: width, scale: scale, platform: platform);
        final rowFinder = find
            .ancestor(of: _product('Hotels'), matching: find.byType(Row))
            .first;
        final row = tester.getRect(rowFinder);
        // The row never scrolls sideways.
        expect(
          find.descendant(of: rowFinder, matching: find.byType(Scrollable)),
          findsNothing,
        );
        Rect? previous;
        for (final label in _labels) {
          final tab = tester.getRect(_product(label));
          final text = _painted(tester, vertical(label));
          // In the row and on the screen, in order, never overlapping.
          expect(tab.left, greaterThanOrEqualTo(row.left - .01));
          expect(tab.right, lessThanOrEqualTo(row.right + .01));
          final surface = tester.getRect(
            find.byKey(const ValueKey('home-ticket')),
          );
          expect(row.center.dx, closeTo(width / 2, .1));
          expect(surface.left, greaterThanOrEqualTo(8));
          expect(row.left - surface.left, greaterThanOrEqualTo(9));
          expect(surface.right - row.right, greaterThanOrEqualTo(9));
          expect(tab.right, lessThanOrEqualTo(surface.right - 9));
          expect(text.left, greaterThanOrEqualTo(tab.left - .01));
          expect(text.right, lessThanOrEqualTo(tab.right + .01));
          if (previous != null) {
            expect(tab.left, greaterThanOrEqualTo(previous.right));
          }
          previous = tab;
          // The platform's target, at least, both ways.
          expect(tab.height, greaterThanOrEqualTo(target));
          expect(_product(label).hitTestable(), findsOneWidget);
          expect(tab.width, greaterThanOrEqualTo(target));
          // Whole: one line, never cut, never split inside the word.
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: vertical(label),
              matching: find.byType(RichText),
            ),
          );
          expect(paragraph.didExceedMaxLines, isFalse);
          final lines = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: label.length),
          );
          expect(
            lines.map((box) => box.top).toSet(),
            hasLength(1),
            reason: '"$label" split across lines',
          );
          expect(
            paragraph.size.width,
            greaterThanOrEqualTo(
              paragraph.getMaxIntrinsicWidth(double.infinity) - .01,
            ),
          );
        }
        for (final label in _labels) {
          await tester.tap(vertical(label));
          await tester.pumpAndSettle();
          expect(find.text('Search ${label.toLowerCase()}'), findsOneWidget);
          final marker = _painted(tester, _line(label));
          final box = tester.getRect(_product(label));
          expect(marker.height, closeTo(3, .01));
          expect(marker.width, greaterThan(30));
          expect(marker.left, greaterThanOrEqualTo(box.left - .1));
          expect(marker.right, lessThanOrEqualTo(box.right + .1));
          expect(marker.top, greaterThan(box.center.dy));
          for (final other in _labels.where((v) => v != label)) {
            expect(_painted(tester, _line(other)).width, 0);
          }
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
