import 'package:flutter/services.dart';
import 'package:djl_travel/core/feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:djl_travel/features/home/data/guide_saves.dart';
import 'support/fakes.dart';
import 'goldens/harness.dart' show loadBrandFonts;
import 'guide_journey_test.dart' show sample;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadBrandFonts);
  for (final width in [320.0, 390.0, 412.0, 760.0]) {
    testWidgets('Collections and fare actions at $width', (t) async {
      final compact = width == 320;
      t.platformDispatcher.textScaleFactorTestValue = compact ? 2 : 1;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, compact ? 568 : 840);
      addTearDown(t.view.reset);
      final pulses = <String>[];
      TravelFeedback.preference.value = width == 412 ? 'Off' : 'Standard';
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (m) async {
          if (m.method == 'HapticFeedback.vibrate') {
            pulses.add(m.arguments.toString());
          }
          return null;
        },
      );
      addTearDown(() {
        TravelFeedback.preference.value = 'Standard';
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });
      final flights = FakeFlightsRepository();
      final services = testServices(await testSession(), flights: flights);
      final boards = HomeBoardsSource(browse: null, clock: services.clock);
      boards.fares.fares = [sample()];
      boards.fares.phase = BoardsPhase.loaded;
      await t.pumpWidget(
        TestApp(
          services: services,
          disableAnimations: compact,
          home: Scaffold(
            body: ExplorePage(services: services, boards: boards),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.scrollUntilVisible(
          f,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('weekend-next')));
      expect(find.text('New York'), findsWidgets);
      final heart = find.byTooltip('Save New York').first;
      pulses.clear();
      await t.tap(heart);
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
      expect(GuideSaves.of(services).ids, contains('new-york'));
      expect(find.text('Plan this trip'), findsNothing);
      await t.pumpAndSettle();
      expect(
        pulses.length,
        width == 412
            ? 0
            : compact
            ? 1
            : 2,
      );
      await t.tap(find.byTooltip('Unsave New York').first);
      await t.pumpAndSettle();
      expect(GuideSaves.of(services).ids, isEmpty);
      // The intentionally missing storage plugin produces a temporary notice.
      // Wait for it to leave before using the lowest fare.
      for (
        var i = 0;
        i < 2 && find.byType(SnackBar).evaluate().isNotEmpty;
        i++
      ) {
        await t.pump(const Duration(seconds: 5));
        await t.pumpAndSettle();
      }
      await tap(find.byKey(const ValueKey('long-whistler')));
      expect(
        find.text('Take the Sea to Sky Highway to the alpine village.'),
        findsOneWidget,
      );
      final pos = t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      pos.jumpTo(pos.maxScrollExtent);
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('USD 445.00'));
      await t.pumpAndSettle();
      await t.tap(find.text('USD 445.00'));
      await t.pumpAndSettle();
      expect(find.text('USD 445.00'), findsWidgets);
      expect(flights.searches, isEmpty);
      final submit = find.byKey(const ValueKey('guide-fare-search'));
      await t.ensureVisible(submit);
      await t.pumpAndSettle();
      await t.tap(find.text('Check flights'));
      await t.pumpAndSettle();
      expect(flights.searches.single.destination, 'YVR');
      expect(flights.searches.single.depart, DateTime(2027, 2, 7));
      await t.pump();
    });
  }
}
