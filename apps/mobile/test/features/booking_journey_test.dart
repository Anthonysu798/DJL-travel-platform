import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/booking_journey.dart';

/// The same journey as integration_test/booking_journey_test.dart, run on the
/// test host so it guards every `flutter test` run.
void main() {
  testWidgets('sign in, book a hotel and a flight, see both in My Trips', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 860);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await runBookingJourney(tester);
  });

  testWidgets('sign in, book a car, cancel it and see it in My Trips', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 860);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await runCarJourney(tester);
  });
}
