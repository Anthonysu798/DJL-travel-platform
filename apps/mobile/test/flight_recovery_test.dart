import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drivers/flight_search_driver.dart';
import 'support/fakes.dart';
import 'support/finders.dart' as finders;

void main() {
  testWidgets(
    'unavailable return takes LaGuardia search back to the selected dates',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 1100);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const offer = Offer(
        id: 'flight-unavailable-return',
        kind: 'flight',
        title: 'Synthetic Return Fare',
        subtitle: 'New York · Belize City',
        currency: 'USD',
        totalMinor: 44500,
        baseMinor: 40500,
        taxMinor: 4000,
        propertyFeeMinor: 0,
        unitMinor: 22250,
        terms: 'Mock fare rules apply.',
        capabilities: ['book'],
        details: {
          'startDate': '2027-02-07',
          'endDate': '2027-02-14',
          'origin': 'LGA',
          'destination': 'BZE',
          'passengers': 1,
          'cabin': 'Economy',
          'baggage': 'Cabin bag',
        },
      );
      final session = TravelerSession(
        TravelApi(
          transport: (method, path, body, headers) async {
            final uri = Uri.parse(path);
            switch (uri.path) {
              case '/v1/session':
                return {
                  'token': 'synthetic-session',
                  'alias': 'traveler_A',
                  'role': 'traveler',
                  'audience': 'traveler',
                };
              case '/v1/flights':
                expect(uri.queryParameters['origin'], 'LGA');
                expect(uri.queryParameters['endDate'], '2027-02-14');
                return {
                  'items': [offer.toJson()],
                  'nextCursor': null,
                };
              case '/v1/quotes':
                expect(body?['origin'], 'LGA');
                expect(body?['endDate'], '2027-02-14');
                throw const TravelFailure('return_unavailable', status: 409);
              default:
                fail('Unexpected mock transport path ${uri.path}');
            }
          },
        ),
      );

      await session.restore();
      expect(await session.signIn('traveler_A'), isTrue);
      // The clock puts the default departure on 2027-02-07 and the return on
      // 2027-02-14, matching the synthetic fare.
      final services = AppServices.live(
        session,
        clock: () => DateTime(2027, 1, 7, 9),
      );
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(
            body: FlightsPage(
              repository: services.flights,
              clock: services.clock,
            ),
          ),
        ),
      );

      await tester.tap(finders.cell('From · YYZ'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'New York');
      await tester.pumpAndSettle();
      expect(find.text('New York Kennedy'), findsOneWidget);
      expect(find.text('New York LaGuardia'), findsOneWidget);
      await tester.tap(find.text('New York LaGuardia'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Round trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search flights'));
      await tester.pumpAndSettle();
      final fare = find.text('Synthetic Return Fare');
      final semantics = tester.ensureSemantics();
      try {
        await tester.pump();
        final fareSemantics = tester.getSemantics(fare).getSemanticsData();
        expect(fareSemantics.flagsCollection.isButton, isTrue);
        expect(fareSemantics.hasAction(SemanticsAction.tap), isTrue);
      } finally {
        semantics.dispose();
      }
      await tester.tap(fare);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review final quote'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('return flight is unavailable'),
        findsOneWidget,
      );
      await tester.tap(find.text('Back to flight search'));
      await tester.pumpAndSettle();
      await flightSearch.openTicket(tester);
      expect(finders.cell('From · LGA'), findsOneWidget);
      expect(
        find.descendant(
          of: finders.cell('From · LGA'),
          matching: find.text('New York LaGuardia'),
        ),
        findsOneWidget,
      );
      expect(finders.cell('Return · Sun, Feb 14, 2027'), findsOneWidget);
      expect(find.text('Synthetic Return Fare'), findsOneWidget);
    },
  );
}
