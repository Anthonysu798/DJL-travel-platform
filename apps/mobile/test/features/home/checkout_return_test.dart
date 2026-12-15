import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_stay_form.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/ui/ticket.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/fake_transport.dart';
import '../../support/fixtures.dart';
import '../../support/finders.dart';

void main() {
  for (final expires in [false, true]) {
    testWidgets(
      'a second traveler never inherits the previous Home search, expired=$expires',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(375, 667);
        addTearDown(tester.view.reset);
        final fake = FakeTransport()..on('DELETE', '/v1/session', (_) => {});
        final session = await testSession(
          transport: fake,
          signedInAs: 'traveler_A',
        );
        fake.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
        final services = testServices(session);
        await tester.pumpWidget(TravelApp(services: services));
        await tester.pumpAndSettle();
        final form = find.byType(HomeStayForm);
        final oldSearch = tester.widget<HomeStayForm>(form).searches.hotels;
        oldSearch.setDestination('Private test destination');
        await tester.pumpAndSettle();
        expect(find.text('Private test destination'), findsOneWidget);
        if (expires) {
          session.api.onUnauthorized!();
          await tester.pumpAndSettle();
          expect(find.text('Sign in with email'), findsOneWidget);
          await tester.tap(find.byTooltip('Close').last);
          await tester.pumpAndSettle();
        } else {
          await session.signOut();
          await tester.pumpAndSettle();
        }
        expect(session.alias, isNull);
        expect(await session.signIn('traveler_B'), isTrue);
        await tester.pumpAndSettle();
        await tester.tap(tab('Home'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<HomeStayForm>(form).searches.hotels.destination.text,
          isNot('Private test destination'),
        );
        expect(find.text('Private test destination'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final (name, label, results) in [
    ('Hotels', 'Search hotels', HotelResultsPage),
    ('Flights', 'Search flights', FlightResultsPage),
    ('Cars', 'Search cars', CarResultsPage),
  ]) {
    testWidgets(
      'a guest can still edit $name results after signing in above them',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        final fake = FakeTransport();
        final session = await testSession(transport: fake);
        fake.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
        final services = testServices(session);
        await tester.pumpWidget(TravelApp(services: services));
        await tester.pumpAndSettle();
        if (name != 'Hotels') {
          await tester.tap(vertical(name));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.byType(results), findsOneWidget);
        // The login result arrives while a detail/checkout covers these results.
        final root = tester.state<NavigatorState>(find.byType(Navigator).first);
        root.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Review')),
          ),
        );
        await tester.pumpAndSettle();
        expect(await session.signIn('traveler_A'), isTrue);
        await tester.pumpAndSettle();
        root.pop();
        await tester.pumpAndSettle();
        expect(find.byType(results), findsOneWidget);
        await tester.tap(find.byType(SearchStub).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(label), findsOneWidget);
        await tester.tap(find.byTooltip('Close').last);
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text(label), findsOneWidget);
      },
    );
  }
}
