# Home reference review

Build bc19a5203d9566d6, debug kernel SHA-256 prefix. Guest on iPhone 17 Pro, iOS 26.5, English, simulator clock December 13, 2026 at 21:57 Toronto. Local DJL provider sandbox. Optional guest display name supplied through the [mobile launch command](../../apps/mobile/README.md).

On a fresh app launch [the installed screen](screenshots/ios/reference-home/home.png) shows the Vancouver waterfront, hotel card, planning rows and three destination cards above the full-width four-tab bar. The native status icons remain visible and the selected Home tab shows the green marker. Pass for the reviewed portrait layout. The phone clock, font rendering and safe insets differ from the reference.

The following interaction checks used the preceding development build with hot reload. The final rebuild included an adjustment to the destination sheet thumbnails.

- Submit Vancouver for Jan 13–15 and two guests. The [unavailable state](screenshots/ios/reference-home/hotel.png) reflects the API response. No hotel offer was fabricated.
- Return and tap Québec City. The [form](screenshots/ios/reference-home/quebec.png) changes to February 5–8 as expected.
- Select Flights and submit YYZ to YVR. The [results](screenshots/ios/reference-home/fares.png) show 20 test fares.
- Save Banff and open See all. The [list](screenshots/ios/reference-home/saved.png) marks Banff. The test favorite was then removed.
- Select Profile. The [account screen](screenshots/ios/reference-home/profile.png) opens with its tab selected.

Flutter analysis passed. The independent shell suite passed 34 checks. The guest, trips, reference and simulated booking suite passed 27 checks. The provider configuration suite passed six checks, including running the two layout cases with the provider flag. No native Android run, full legacy golden suite or live bookings were performed. Legacy tests and snapshots that expect the previous capsule and initial Explore screen require review.

```sh
cd apps/mobile
flutter analyze --no-pub
flutter test --no-pub test/features/app_shell_test.dart
flutter test --no-pub test/features/{reference_home_test,booking_journey_test,guest_redesign_test,trips/trips_places_test,account/guest_account_test}.dart
flutter test --no-pub --dart-define=DJL_PROVIDER_SANDBOX=true test/features/{reference_home_test,supplier_search_test}.dart
```
