import 'dart:async';

import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:flutter_test/flutter_test.dart';

import '../finders.dart';

/// Route-level harness for Explore's retained results. Place details and
/// Home's compact search open on the root navigator. The sample fare list
/// opens in the section navigator. Exercise the same navigator contract for
/// the other result types without putting an obsolete editor on Explore.
Future<void> openSectionStays(WidgetTester tester) async {
  if (find.byType(ExplorePage).evaluate().isEmpty) {
    await tester.tap(tab('Explore'));
    await tester.pumpAndSettle();
  }
  final page = find.byType(ExplorePage);
  final guide = tester.widget<ExplorePage>(page);
  final searches = ExploreSearches(guide.services, boards: guide.boards);
  addTearDown(searches.dispose);
  final hotels = searches.hotels..setDestination('Belize');
  unawaited(hotels.search());
  expect(hotels.searching, isTrue);
  unawaited(
    searches.openResults(
      tester.element(page),
      HotelResultsRoute(hotels),
      hotels.holdWhileOpening,
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byType(HotelResultsPage), findsOneWidget);
}
