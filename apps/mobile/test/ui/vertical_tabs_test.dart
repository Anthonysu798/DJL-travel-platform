// Explore's Hotels · Flights · Cars text tabs (mobile.md, VerticalTabs):
// the gap steps 28 → 16 → down to 8 as room shrinks, the row shared evenly
// with fitted labels when even 8 does not fit, the underline on the
// selected tab, and selection only for a different tab.
import 'package:djl_travel/ui/ticket.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _labels = ['Hotels', 'Flights', 'Cars'];

void main() {
  Future<List<int>> pump(
    WidgetTester tester, {
    required double width,
    double textScale = 1,
    int selected = 1,
    bool enabled = true,
  }) async {
    final picked = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(800, 600),
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: VerticalTabs(
                  labels: _labels,
                  selected: selected,
                  onSelected: enabled ? picked.add : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return picked;
  }

  double gapAfter(WidgetTester tester, String a, String b) =>
      tester.getTopLeft(find.text(b)).dx - tester.getTopRight(find.text(a)).dx;

  testWidgets('with room the tabs sit 28 apart, and only a different tab '
      'is selected', (tester) async {
    final picked = await pump(tester, width: 600);
    expect(gapAfter(tester, 'Flights', 'Cars'), greaterThanOrEqualTo(28));
    await tester.tap(find.text('Flights'));
    await tester.tap(find.text('Cars'));
    await tester.pumpAndSettle();
    expect(picked, [2]);

    final opacity = tester.widget<AnimatedOpacity>(
      find.ancestor(
        of: find.byKey(const ValueKey('vertical-tab-underline-1')),
        matching: find.byType(AnimatedOpacity),
      ),
    );
    expect(opacity.opacity, 1);
  });

  testWidgets('tighter rows close the gap to 16, then down to 8', (
    tester,
  ) async {
    await pump(tester, width: 600);
    final h = tester.getSize(find.text('Hotels')).width;
    final f = tester.getSize(find.text('Flights')).width;
    final c = tester.getSize(find.text('Cars')).width;
    final tabs = [
      h,
      f,
      c,
    ].map((w) => w < 48 ? 48.0 : w).reduce((a, b) => a + b);

    expect(h, greaterThanOrEqualTo(48));

    await pump(tester, width: tabs + 2 * 20);
    expect(gapAfter(tester, 'Hotels', 'Flights'), 16);

    await pump(tester, width: tabs + 2 * 10);
    expect(gapAfter(tester, 'Hotels', 'Flights'), 10);
    expect(tester.takeException(), isNull);
  });

  testWidgets('at a very large text size the tabs share the row with '
      'fitted labels, all in view', (tester) async {
    final picked = await pump(tester, width: 240, textScale: 3.1);
    for (final label in _labels) {
      final box = tester.getRect(find.text(label));
      expect(box.right, lessThanOrEqualTo(240.5), reason: label);
    }
    final text = tester.widget<Text>(find.text('Hotels'));
    expect(text.softWrap, isTrue);
    expect(text.textScaler!.scale(16), lessThan(16 * 3.1));
    await tester.tap(find.text('Hotels'));
    expect(picked, [0]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without a handler the tabs do nothing', (tester) async {
    await pump(tester, width: 600, enabled: false);
    await tester.tap(find.text('Cars'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
