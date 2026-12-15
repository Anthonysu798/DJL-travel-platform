# Home search and navigation

Build a077ee0309d21cda, debug kernel SHA-256 prefix. Guest, iPhone 17 Pro simulator, iOS 26.5, English, default text, December 13 2026 at 22:20 Toronto. DJL provider sandbox and local guest preview. Launch as in the mobile README.

Open [Hotels](screenshots/ios/compact-home/hotel.png), tap [Cars](screenshots/ios/compact-home/cars.png), then [Flights](screenshots/ios/compact-home/flight.png) without scrolling. All three display the black selected tab and three rows. The [comparison](screenshots/ios/compact-home/comparison.png) shows a stationary planning section. Pixel hashes of the 1206 × 960 region beginning at (0, 1360) were identical for all three native captures. Pass.

From apps/mobile run the following checks.

```sh
flutter analyze --no-pub
flutter test --no-pub test/features/{reference_home_test,app_shell_test,booking_journey_test}.dart
flutter test --no-pub --dart-define=DJL_PROVIDER_SANDBOX=true test/features/{reference_home_test,supplier_search_test}.dart
```

Analysis passed, 38 standard and six sandbox configuration tests passed. The 402-point widget test also checks identical geometry with a return trip, swapping airports, date and party sheets, and black selection across all four tabs. Android was checked in widget tests only. Native Android and the full release suite remain open.
