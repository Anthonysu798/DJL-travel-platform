// Render-level behavior of the layout helpers: FitRow's property updates,
// intrinsic and dry sizes and unbounded layout; ReserveRoom's sizes;
// KeepRoom keeping and re-measuring its room; OpaqueEdge repainting; and
// KeepBelowInPlace holding what follows it in place.
import 'package:djl_travel/ui/layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {double textScale = 1}) => MediaQuery(
  data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Align(alignment: Alignment.topLeft, child: child),
  ),
);

Widget _box(double w, double h) => SizedBox(width: w, height: h);

void main() {
  group('FitRow', () {
    FitRow row({
      Widget? footer,
      double footerGap = 0,
      double gap = 12,
      double runGap = 12,
      bool stacked = false,
      bool stretchStacked = true,
      double minLeadWidth = 0,
      double minLeadFraction = 0,
      bool centered = true,
    }) => FitRow(
      lead: const Text('Lead text'),
      trailing: _box(40, 20),
      footer: footer,
      footerGap: footerGap,
      gap: gap,
      runGap: runGap,
      stacked: stacked,
      stretchStacked: stretchStacked,
      minLeadWidth: minLeadWidth,
      minLeadFraction: minLeadFraction,
      centered: centered,
    );

    RenderFitRow render(WidgetTester tester) =>
        tester.renderObject<RenderFitRow>(find.byType(FitRow));

    testWidgets('every property change lays the row out again', (tester) async {
      await tester.pumpWidget(_host(SizedBox(width: 300, child: row())));
      expect(render(tester).isStacked, isFalse);

      await tester.pumpWidget(
        _host(
          Directionality(
            textDirection: TextDirection.rtl,
            child: SizedBox(
              width: 300,
              child: row(
                footer: _box(10, 8),
                footerGap: 6,
                gap: 20,
                runGap: 4,
                stacked: true,
                stretchStacked: false,
                minLeadWidth: 30,
                minLeadFraction: .2,
                centered: false,
              ),
            ),
          ),
        ),
      );
      final r = render(tester);
      expect(r.isStacked, isTrue);
      // Lead, run gap 4, trailing 20, footer gap 6, footer 8.
      expect(r.size.height, greaterThan(4 + 20 + 6 + 8));
      expect(r.size.width, 300);
    });

    testWidgets('intrinsic sizes count the gaps and a showing footer', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 300,
            child: row(footer: _box(200, 10), footerGap: 5, runGap: 7),
          ),
        ),
      );
      final r = render(tester);
      final lead = r.firstChild!;
      expect(
        r.getMinIntrinsicWidth(double.infinity),
        greaterThanOrEqualTo(200),
      );
      expect(
        r.getMaxIntrinsicWidth(double.infinity),
        greaterThanOrEqualTo(lead.getMaxIntrinsicWidth(double.infinity)),
      );
      final minH = r.getMinIntrinsicHeight(300);
      final maxH = r.getMaxIntrinsicHeight(300);
      expect(minH, greaterThanOrEqualTo(20 + 7 + 10 + 5));
      expect(maxH, greaterThanOrEqualTo(minH));

      // A footer that shows nothing adds no gap.
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 300,
            child: row(footer: _box(200, 0), footerGap: 5, runGap: 7),
          ),
        ),
      );
      final empty = render(tester);
      expect(empty.getMinIntrinsicHeight(300), lessThan(minH));
    });

    testWidgets('a dry layout reports the stacked size, or side by side '
        'when unbounded', (tester) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 300,
            child: row(footer: _box(10, 8), footerGap: 6, runGap: 4),
          ),
        ),
      );
      final r = render(tester);
      final dry = r.getDryLayout(const BoxConstraints(maxWidth: 300));
      expect(dry.width, 300);
      expect(dry.height, greaterThanOrEqualTo(20 + 4 + 8 + 6));

      final unbounded = r.getDryLayout(const BoxConstraints(maxHeight: 100));
      expect(unbounded.height, lessThanOrEqualTo(100));
      expect(unbounded.width, greaterThan(40 + 12));

      await tester.pumpWidget(
        _host(SizedBox(width: 300, child: row(stretchStacked: false))),
      );
      expect(
        render(tester).getDryLayout(const BoxConstraints(maxWidth: 300)).width,
        300,
      );
    });

    testWidgets('with unbounded width the two sit side by side', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(height: 60, child: row()),
          ),
        ),
      );
      final r = render(tester);
      expect(r.isStacked, isFalse);
      final lead = r.firstChild!;
      expect(r.size.width, lead.size.width + 12 + 40);
    });
  });

  group('ReserveRoom', () {
    testWidgets('its intrinsic sizes, baseline and dry size follow the child '
        'and the taller reserve', (tester) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 200,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: ReserveRoom(
                    reserve: _box(50, 60),
                    child: const Text('Shown'),
                  ),
                ),
                const Text('Beside'),
              ],
            ),
          ),
        ),
      );
      final r = tester.renderObject<RenderReserveRoom>(
        find.byType(ReserveRoom),
      );
      expect(r.getMinIntrinsicWidth(100), greaterThan(0));
      expect(r.getMaxIntrinsicWidth(100), greaterThan(0));
      expect(r.getMinIntrinsicHeight(200), 60);
      expect(r.getMaxIntrinsicHeight(200), 60);
      expect(r.getDryLayout(const BoxConstraints(maxWidth: 200)).height, 60);
    });
  });

  group('KeepRoom', () {
    testWidgets('keeps the tallest height at a width, and measures again '
        'at a new width or text size', (tester) async {
      Widget at(double width, double height, {double scale = 1}) => _host(
        SizedBox(
          width: width,
          child: KeepRoom(child: _box(width, height)),
        ),
        textScale: scale,
      );
      RenderKeepRoom r() =>
          tester.renderObject<RenderKeepRoom>(find.byType(KeepRoom));

      await tester.pumpWidget(at(100, 80));
      await tester.pumpWidget(at(100, 40));
      expect(r().size.height, 80);
      expect(r().getDryLayout(const BoxConstraints(maxWidth: 100)).height, 80);
      expect(r().getDryLayout(const BoxConstraints(maxWidth: 90)).height, 40);

      await tester.pumpWidget(at(100, 40, scale: 1.5));
      expect(r().size.height, 40);

      await tester.pumpWidget(at(100, 70, scale: 1.5));
      await tester.pumpWidget(at(120, 30, scale: 1.5));
      expect(r().size.height, 30);
    });

    testWidgets('without a child it takes the smallest size', (tester) async {
      await tester.pumpWidget(_host(const KeepRoom()));
      final r = tester.renderObject<RenderKeepRoom>(find.byType(KeepRoom));
      expect(r.size, Size.zero);
      expect(r.getDryLayout(const BoxConstraints(maxWidth: 50)), Size.zero);
    });
  });

  testWidgets('OpaqueEdge repaints in a new color', (tester) async {
    await tester.pumpWidget(
      _host(OpaqueEdge(color: Colors.white, child: _box(20, 20))),
    );
    await tester.pumpWidget(
      _host(OpaqueEdge(color: Colors.black, child: _box(20, 20))),
    );
    expect(
      tester.renderObject(find.byType(OpaqueEdge)),
      paints..rect(color: Colors.black),
    );
  });

  group('KeepBelowInPlace', () {
    Widget page(
      double blockHeight, {
      required bool keep,
      ScrollController? c,
    }) => _host(
      SizedBox(
        width: 200,
        height: 300,
        child: ListView(
          controller: c,
          children: [
            KeepBelowInPlace(keep: keep, child: _box(200, blockHeight)),
            for (var i = 0; i < 10; i++) _box(200, 100),
          ],
        ),
      ),
    );

    testWidgets('while keeping, a taller block moves the scroll by as much', (
      tester,
    ) async {
      final c = ScrollController(initialScrollOffset: 150);
      addTearDown(c.dispose);
      await tester.pumpWidget(page(100, keep: true, c: c));
      expect(c.offset, 150);
      await tester.pumpWidget(page(160, keep: true, c: c));
      expect(c.offset, 210);
      // A change under half a point is ignored.
      await tester.pumpWidget(page(160.2, keep: true, c: c));
      expect(c.offset, 210);
    });

    testWidgets('not keeping, the block pushes what follows', (tester) async {
      final c = ScrollController(initialScrollOffset: 150);
      addTearDown(c.dispose);
      await tester.pumpWidget(page(100, keep: false, c: c));
      await tester.pumpWidget(page(160, keep: false, c: c));
      expect(c.offset, 150);
    });
  });
}
