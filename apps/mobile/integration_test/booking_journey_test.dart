// Device journey for the iOS Simulator and Android emulator. It needs a
// running target and does not run under plain `flutter test`:
//
//   flutter test integration_test/booking_journey_test.dart -d <device-id>
//
// The app runs against an in-memory synthetic backend (no network, no real
// accounts), so the journey is deterministic. It complements, and does not
// replace, the Computer Use evidence AGENTS.md requires for native journeys.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/booking_journey.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('sign in, book a hotel and a flight, see both in My Trips', (
    tester,
  ) async {
    await runBookingJourney(tester);
  });

  testWidgets('sign in, book a car, cancel it and see it in My Trips', (
    tester,
  ) async {
    await runCarJourney(tester);
  });
}
