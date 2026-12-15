import 'package:djl_travel/core/app_config.dart';
import 'package:djl_travel/ui/ticket.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/booking_journey.dart';

void main() {
  testWidgets('the first Android layout can have zero room for search tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Align(
            child: SizedBox(
              width: 0,
              child: VerticalTabs(
                labels: ['Flights', 'Cars'],
                selected: 0,
                onSelected: null,
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('cold start waits for Android window metrics', (tester) async {
    tester.view.physicalSize = Size.zero;
    addTearDown(tester.view.reset);
    await launchJourneyApp(tester);
    expect(find.text('Flights'), findsNothing);
    tester.view.physicalSize = const Size(1280, 2856);
    tester.view.devicePixelRatio = 3;
    await tester.pumpAndSettle();
    expect(find.text('Flights'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('the active profile offers flights on a Pixel screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 2856);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await launchJourneyApp(tester);
    expect(find.text('Flights'), findsOneWidget);
    expect(
      find.text('Hotels'),
      providerSandbox ? findsNothing : findsOneWidget,
    );
  });
}
