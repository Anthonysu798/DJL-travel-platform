import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/home/data/guide_saves.dart';
import 'support/fakes.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('search and shortlist keep browsing state at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width == 320 ? 568 : 844);
      addTearDown(t.view.reset);
      final services = testServices(await testSession());
      final saves = GuideSaves.of(services);
      await saves.toggle('paris');
      await t.pumpWidget(
        TestApp(
          services: services,
          disableAnimations: width == 320,
          home: Scaffold(body: ExplorePage(services: services)),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String key) async {
        final f = find.byKey(ValueKey(key));
        await t.tap(f);
        await t.pumpAndSettle();
      }

      // At compact sizes the next section can sit entirely below the fold.
      Future<void> checkWhistler() async {
        final feed = find.byType(Scrollable).first;
        final pos = t.state<ScrollableState>(feed).position;
        final previous = pos.pixels;
        await t.scrollUntilVisible(
          find.text('Whistler'),
          108,
          scrollable: feed,
        );
        await t.pumpAndSettle();
        expect(find.text('Whistler'), findsOneWidget);
        pos.jumpTo(previous);
        await t.pumpAndSettle();
      }

      await tap('mood-1');
      await tap('guide-saved');
      expect(find.text('Paris'), findsOneWidget);
      await tap('library-close');
      await checkWhistler();
      await tap('guide-search');
      t.view.viewInsets = const FakeViewPadding(bottom: 240);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'quebec');
      await t.pumpAndSettle();
      expect(find.text('Québec City'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'notaplace');
      await t.pumpAndSettle();
      expect(find.text('No places found'), findsOneWidget);
      await tap('library-clear');
      await t.enterText(find.byType(TextField), 'HND');
      await t.pumpAndSettle();
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await tap('library-tokyo');
      expect(find.text('Plan this trip'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('HND'), findsOneWidget);
      await tap('library-close');
      await checkWhistler();
      expect(find.byKey(const ValueKey('mood-1')), findsOneWidget);
    });
  }
}
