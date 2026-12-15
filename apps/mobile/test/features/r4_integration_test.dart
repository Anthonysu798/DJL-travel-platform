// Round 4 integration: the seams between lanes that no single lane could
// test in its own mirror. The navigation lane's one reduce-motion reading
// (PM decision 104: MediaQuery.disableAnimations or the platform's
// accessibility features) now drives the results lane's "written after the
// push" rule (decision 102) and the text lane's 200% vertical switch
// (decision 109). Each seam is tested allowed and denied.
import 'package:djl_travel/app/travel_app.dart' show HomeShell, travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_card.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/drivers/hotel_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';

/// Services with an on-device recents store.
Future<AppServices> _services(RecentSearches recents) async {
  final base = testServices(await testSession());
  return AppServices(
    session: base.session,
    hotels: base.hotels,
    flights: base.flights,
    cars: base.cars,
    checkout: base.checkout,
    trips: base.trips,
    account: base.account,
    clock: base.clock,
    recentSearches: recents,
  );
}

/// The app's router and theme (its page transitions included) on
/// [platform] around Home, with no
/// override of the platform's reduced-motion setting, so the platform's
/// accessibility features are the only source.
Widget _home(AppServices services, TargetPlatform platform) => AppScope(
  services: services,
  child: MaterialApp(
    theme: travelAppTheme(platform: platform),
    onGenerateRoute: AppRouter.onGenerateRoute,
    onUnknownRoute: AppRouter.onUnknownRoute,
    home: HomeShell(services: services),
  ),
);

void _size(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

/// Turns on iOS Reduce Motion as the platform reports it: an accessibility
/// feature that never sets `MediaQuery.disableAnimations`.
void _platformReduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(reduceMotion: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// The opacities of the fades around the results page, outermost first.
List<double> _fades(WidgetTester tester) => [
  for (final fade in tester.widgetList<FadeTransition>(
    find.ancestor(
      of: find.byType(HotelResultsPage),
      matching: find.byType(FadeTransition),
    ),
  ))
    fade.opacity.value,
];

/// Sends a hotel search for Belize from Home and pumps until its
/// results route has started to push.
Future<void> _searchBelize(WidgetTester tester) async {
  await hotelSearch.enterDestination(tester, 'Belize');
  final action = find.text('Search hotels');
  await tester.ensureVisible(action);
  await tester.pumpAndSettle();
  await tester.tap(action);
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1));
  expect(find.byType(HotelResultsPage), findsOneWidget);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('decisions 102 and 104: the recent search waits for the iOS '
      'Reduce Motion fade', () {
    testWidgets('allowed: under the platform\'s Reduce Motion the results '
        'fade in place, and the search is kept only once the fade has '
        'finished', (tester) async {
      _size(tester, const Size(430, 4000));
      _platformReduceMotion(tester);
      final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
      final services = await _services(recents);
      await tester.pumpWidget(_home(services, TargetPlatform.iOS));
      await tester.pumpAndSettle();

      await _searchBelize(tester);
      // Mid-fade: the page sits in place. No recent card was inserted
      // under the animation, even when the answer came back immediately.
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.getTopLeft(find.byType(HotelResultsPage)).dx, 0);
      expect(_fades(tester).any((value) => value > 0 && value < 1), isTrue);
      expect(recents.entries, isEmpty);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is HomeCard &&
              (w.semanticLabel?.startsWith('Belize,') ?? false),
          skipOffstage: false,
        ),
        findsNothing,
      );

      await tester.pumpAndSettle();
      expect(_fades(tester).every((value) => value == 1), isTrue);
      expect(recents.entries.single.place, 'Belize');
    });

    testWidgets('denied: with motion on, the iOS push slides, and the search '
        'is still not kept mid-slide', (tester) async {
      _size(tester, const Size(430, 4000));
      final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
      final services = await _services(recents);
      await tester.pumpWidget(_home(services, TargetPlatform.iOS));
      await tester.pumpAndSettle();

      await _searchBelize(tester);
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        tester.getTopLeft(find.byType(HotelResultsPage)).dx,
        greaterThan(0),
      );
      expect(recents.entries, isEmpty);

      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(HotelResultsPage)).dx, 0);
      expect(recents.entries.single.place, 'Belize');
    });
  });

  group('decisions 104 and 109: the 200% vertical switch follows the '
      'platform\'s Reduce Motion', () {
    setUpAll(loadBrandFonts);

    const choices = [
      VerticalChoice('Hotels', TravelIcons.hotel),
      VerticalChoice('Flights', TravelIcons.flight),
      VerticalChoice('Cars', TravelIcons.car),
    ];

    /// The switch at 200% text in a 362 pt column, on [platform].
    Future<StateSetter> pumpSwitch(
      WidgetTester tester,
      TargetPlatform platform,
      ValueGetter<int> selected,
      ValueChanged<int> onSelected,
    ) async {
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          theme: travelAppTheme(platform: platform),
          builder: (context, page) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: page!,
          ),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 362,
                child: StatefulBuilder(
                  builder: (context, setState) {
                    rebuild = setState;
                    return VerticalSwitch(
                      choices: choices,
                      selected: selected(),
                      onSelected: onSelected,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return rebuild;
    }

    bool inside(Rect outer, Rect inner) =>
        inner.left >= outer.left - .5 && inner.right <= outer.right + .5;

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      final name = platform == TargetPlatform.iOS ? 'iOS' : 'Android';

      testWidgets('$name allowed: with only the platform flag set, a new '
          'selection is revealed at once, with nothing animating', (
        tester,
      ) async {
        _size(tester, const Size(402, 874));
        _platformReduceMotion(tester);
        var selected = 0;
        final rebuild = await pumpSwitch(
          tester,
          platform,
          () => selected,
          (index) => selected = index,
        );
        final bounds = tester.getRect(find.byType(VerticalSwitch));
        expect(inside(bounds, tester.getRect(vertical('Cars'))), isFalse);

        rebuild(() => selected = 2);
        // One frame to rebuild, one for the reveal.
        await tester.pump();
        await tester.pump();
        expect(inside(bounds, tester.getRect(vertical('Cars'))), isTrue);
        expect(tester.hasRunningAnimations, isFalse);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$name denied: with motion on, the reveal animates', (
        tester,
      ) async {
        _size(tester, const Size(402, 874));
        var selected = 0;
        final rebuild = await pumpSwitch(
          tester,
          platform,
          () => selected,
          (index) => selected = index,
        );
        final bounds = tester.getRect(find.byType(VerticalSwitch));

        rebuild(() => selected = 2);
        await tester.pump();
        await tester.pump();
        expect(tester.hasRunningAnimations, isTrue);
        await tester.pumpAndSettle();
        expect(inside(bounds, tester.getRect(vertical('Cars'))), isTrue);
      });
    }
  });
}
