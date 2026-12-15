import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'goldens/harness.dart' show loadBrandFonts;
import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadBrandFonts);
  for (final size in [
    const Size(320, 568),
    const Size(375, 667),
    const Size(393, 852),
    const Size(412, 915),
    const Size(820, 1180),
  ]) {
    testWidgets('Drag, change duration and search stays at $size', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final compact = size.width == 320;
      t.platformDispatcher.textScaleFactorTestValue = compact ? 2 : 1;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final hotels = FakeHotelsRepository();
      final services = testServices(await testSession(), hotels: hotels);
      await t.pumpWidget(
        TestApp(
          services: services,
          disableAnimations: compact,
          home: Scaffold(body: ExplorePage(services: services)),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Banff').first);
      await t.pumpAndSettle();
      final sheet = find.byType(DraggableScrollableSheet);
      expect(sheet, findsOneWidget);
      final handle = find.byKey(const ValueKey('plan-handle'));
      final initial = t.getTopLeft(handle).dy;
      await t.drag(handle, const Offset(0, -300));
      await t.pumpAndSettle();
      expect(t.getTopLeft(handle).dy, lessThan(initial));
      Future<void> tap(String key) async {
        final item = find.byKey(ValueKey(key));
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      await tap('duration-6');
      await tap('trip-range');
      final day = find.bySemanticsLabel(RegExp('February 12, 2027')).first;
      await t.ensureVisible(day);
      await t.pumpAndSettle();
      await t.tap(day);
      await t.pumpAndSettle();
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      await tap('place-stay');
      final query = hotels.searches.single;
      expect(query.checkIn, DateTime(2027, 2, 12));
      expect(query.checkOut.difference(query.checkIn).inDays, 6);
      expect(t.takeException(), isNull);
    });
  }
}
