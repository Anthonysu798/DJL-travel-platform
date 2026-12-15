import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_config.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/supplier_rentals.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_stay_form.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';

Finder _tab(String label) => find
    .descendant(of: find.byType(DjlTabBar), matching: find.text(label))
    .hitTestable();

void _expectSelected(WidgetTester tester, DjlSection section) {
  final bar = find.byType(DjlTabBar);
  expect(tester.widget<DjlTabBar>(bar).selected, section);
  expect(tester.widget<Text>(_tab(section.label)).style?.color, Colors.black);
  final icons = find.descendant(of: bar, matching: find.byType(TravelIcon));
  expect(
    tester.widget<TravelIcon>(icons.at(section.index)).color,
    Colors.black,
  );
}

void main() {
  for (final (platform, size, insets) in [
    (
      TargetPlatform.iOS,
      const Size(402, 874),
      const FakeViewPadding(top: 62, bottom: 34),
    ),
    (
      TargetPlatform.android,
      const Size(320, 640),
      const FakeViewPadding(top: 24, bottom: 24),
    ),
  ]) {
    testWidgets('Guest Home and Profile on $platform at $size', (tester) async {
      await tester.runAsync(loadBrandFonts);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.padding = insets;
      tester.view.viewPadding = insets;
      addTearDown(tester.view.reset);
      debugDefaultTargetPlatformOverride = platform;
      try {
        final services = testServices(await testSession());
        await tester.pumpWidget(TravelApp(services: services));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        _expectSelected(tester, DjlSection.home);
        expect(find.byType(HomeStayForm), findsOneWidget);
        // The three product tabs share one search card. At standard iPhone
        // size, the next section should stay in place when switching forms.
        final card = find
            .ancestor(of: find.text('Hotels'), matching: find.byType(Container))
            .first;
        final planning = find.text('Continue planning');
        final heights = <String, double>{};
        final positions = <String, double>{};
        void measure(String label) {
          heights[label] = tester.getSize(card).height;
          positions[label] = tester.getTopLeft(planning).dy;
        }

        measure('Initial Hotels');
        for (final (label, form) in [
          ('Flights', FlightSearchForm),
          ('Cars', providerSandbox ? RentalSearch : CarSearchForm),
          ('Hotels', HomeStayForm),
        ]) {
          await tester.tap(find.text(label).hitTestable());
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(form), findsOneWidget);
          measure(label);
          if (label == 'Flights' && size.width == 402) {
            final state = tester
                .widget<FlightSearchForm>(find.byType(form))
                .search;
            final origin = state.origin;
            final destination = state.destination;
            await tester.tap(
              find.byTooltip('Swap departure and arrival airports'),
            );
            await tester.pumpAndSettle();
            expect(state.origin, destination);
            expect(state.destination, origin);
            await tester.tap(find.text('Add return'));
            await tester.pumpAndSettle();
            expect(find.byType(FlightDatesSheet), findsOneWidget);
            Navigator.of(tester.element(find.byType(FlightDatesSheet))).pop();
            await tester.pumpAndSettle();
            expect(state.roundTrip, isFalse);
            state.setRoundTrip(true);
            await tester.pumpAndSettle();
            measure('Round trip');
            await tester.tap(find.byTooltip('One way'));
            await tester.pumpAndSettle();
            expect(state.roundTrip, isFalse);
            await tester.tap(find.textContaining('Any cabin').first);
            await tester.pumpAndSettle();
            expect(find.byType(FlightPartySheet), findsOneWidget);
            Navigator.of(tester.element(find.byType(FlightPartySheet))).pop();
            await tester.pumpAndSettle();
          }
        }
        if (size.width == 402) {
          for (final values in [heights, positions]) {
            final sorted = values.values.toList()..sort();
            expect(
              sorted.last - sorted.first,
              equals(0),
              reason: 'Search heights $heights, planning positions $positions',
            );
          }
        }
        expect(find.text('Continue planning'), findsOneWidget);
        expect(find.text('Popular destinations'), findsOneWidget);

        for (final label in ['Home', 'Explore', 'My Trips', 'Profile']) {
          final tab = _tab(label);
          expect(tab, findsOneWidget);
          final bounds = tester.getRect(tab);
          expect(bounds.top, greaterThan(size.height / 2));
          expect(bounds.bottom, lessThanOrEqualTo(size.height - insets.bottom));
        }

        for (final (section, page) in [
          (DjlSection.explore, ExplorePage),
          (DjlSection.trips, TripsPage),
        ]) {
          await tester.tap(_tab(section.label));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          _expectSelected(tester, section);
          expect(find.byType(page), findsOneWidget);
        }

        await tester.tap(_tab('Profile'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectSelected(tester, DjlSection.account);
        expect(find.byType(AccountPage), findsOneWidget);
        expect(find.text('Continue planning'), findsNothing);

        await tester.tap(_tab('Home'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectSelected(tester, DjlSection.home);
        expect(find.byType(AccountPage), findsNothing);
        expect(find.text('Continue planning'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
