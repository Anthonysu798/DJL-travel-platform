# Guest discovery verification

The December 12-13, 2026 Toronto session used the Pixel 9 Pro Android 16 emulator. Source fingerprint `mock-85b203df18b40407`, mobile `b6df9b1a00aa0757`. The build identifier has a fixed mock prefix. The traveler client used the local sandbox API, Duffel test inventory and no production funds. The integration test used an isolated session store, guest and synthetic Traveler B, an unpinned clock and a separate deterministic empty response.

| Task and state | Action and observed result | Evidence |
|---|---|---|
| V12-MOB-TRIPS.1 guest | Open My Trips, select Tokyo and check that Explore opens YVR to HND. The flight search returned results. | [My Trips](screenshots/android/guest-discovery/trips.png) |
| V12-MOB-ACCOUNT.1 guest | Open and close Recent searches. Repeat after the destination shortcut. The last route was listed. | [Account](screenshots/android/guest-discovery/profile.png) |
| V12-MOB-ACCOUNT.1 Traveler B | Sign in and check the profile and Traveler details row. Sign out. | [Signed in](screenshots/android/guest-discovery/member.png) |
| V12-MOB-FLIGHTS.1 supplier search | Confirm that the Economy selection displays lowercase supplier fares. The January 17 search showed 13 fares at capture time. | [Tokyo results](screenshots/android/guest-discovery/fares.png) |
| V12-MOB-FLIGHTS.2 forced empty response | Use the same results page with the device test's empty fixture. Select January 18 and assert the repository received that day. Activate Nonstop, clear restrictions and verify the controller state. | [Nearby dates](screenshots/android/guest-discovery/empty.png) |

The Android integration test passed in 29 seconds. The normal ARM64 debug APK was then installed and opened. Computer Use verified New York results in the regular app. The test runner does not ship in the APK.

Run from `apps/mobile` with the sandbox stack running.

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=2 test/features/flights/flight_results_states_test.dart test/features/flights/flight_search_controller_test.dart test/features/flights_refundable_test.dart test/features/account/account_page_test.dart test/features/account/sign_in_sheet_test.dart test/features/trips/trips_page_test.dart test/features/trips/trips_places_test.dart test/features/results_routes_test.dart test/features/booking_journey_test.dart test/features/r9_fix_test.dart test/features/r6_l3_test.dart
flutter test --no-pub test/features/guest_redesign_test.dart test/features/flights/flight_results_states_test.dart
flutter test integration_test/guest_discovery_test.dart -d emulator-5554 --no-pub --dart-define=DJL_PROVIDER_SANDBOX=true
flutter build apk --debug --target-platform android-arm64 --no-pub --dart-define=DJL_PROVIDER_SANDBOX=true
```

Analysis was clean. The targeted regression run passed 308 tests. A focused rerun with a strengthened chip interaction and new small-screen tests passed 19 tests, including overlapping flight checks. The widget cases used Android and iOS themes at 320 logical pixels with bold text, reduced motion and scales of 100%, 200% and 312%. No iOS device run, production conversion measurement or complete release verification was performed. Repeat the guest discovery journey on an iOS simulator before closing the cross-platform gate.
