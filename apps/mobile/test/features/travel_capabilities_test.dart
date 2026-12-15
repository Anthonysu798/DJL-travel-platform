import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_config.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/supplier_rentals.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_stay_form.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/fakes.dart';

void main() {
  const stays = !providerSandbox || supplierStays;
  for (final scale in [1.0, 1.7]) {
    testWidgets('profiles keep Home and My Trips actions aligned at $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final services = testServices(await testSession());
      await tester.pumpWidget(TravelApp(services: services));
      await tester.pumpAndSettle();
      expect(find.text('Hotels'), stays ? findsOneWidget : findsNothing);
      expect(find.byType(HomeStayForm), stays ? findsOneWidget : findsNothing);
      if (!stays) {
        expect(find.byType(HomeStayForm, skipOffstage: false), findsNothing);
        expect(find.byType(FlightSearchForm), findsOneWidget);
        expect(find.text('Continue planning'), findsNothing);
      }
      Future<void> openTrips() async {
        await tester.tap(
          find.descendant(
            of: find.byType(DjlTabBar),
            matching: find.text('My Trips'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Find a stay'), stays ? findsOneWidget : findsNothing);
      }

      for (final (label, form) in [
        ('Find a flight', FlightSearchForm),
        ('Rent a car', providerSandbox ? RentalSearch : CarSearchForm),
        if (stays) ('Find a stay', HomeStayForm),
      ]) {
        await openTrips();
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).hitTestable());
        await tester.pumpAndSettle();
        expect(find.byType(form), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
