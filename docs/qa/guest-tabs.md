# Guest tabs on iPhone 17 Pro

Run on 2026-12-13 in Toronto using the simulator clock, iOS 26.5, English, default text size, guest role, no account or booking. The build identifier is the first 16 characters of the SHA-256 digest of the debug kernel. The local service returned NOT_SUPPORTED for the default hotel sample. The test payment profile was confirmed before switching the Flutter client to the provider sandbox. No backend settings changed.

From apps/mobile run the following checks.

```sh
flutter analyze --no-pub
flutter test --no-pub test/features/account/ test/features/trips/trips_{page,places}_test.dart test/features/guest_redesign_test.dart test/features/integration_wiring_test.dart test/features/integration_review_test.dart
flutter run --no-pub --dart-define=DJL_PROVIDER_SANDBOX=true -d "iPhone 17 Pro"
```

The widget suite uses local fixtures including a fixed 2027-01-07 clock for guest Account. An independent reviewer repeated the 16 guest and general Account widget cases after the redesign. The final shell color adjustment followed that review.

This check covers guest navigation only. Signed-in native journeys, Android device verification, booking, refunds and release goldens remain outside the run. Repeat the guest steps on Android before closing the cross-platform criteria.

## Build ebd7cfec4cf91f37

The [sign-in sheet](screenshots/ios/guest-tabs/signin.png) opened from Account and closed without a submission. The first capture showed a gray status area. After hot reload of travel_app.dart (SHA-256 prefix f7560487f0), the simulator showed white through both safe areas.

| Case | Device Hub steps | Expected and observed | Result |
|---|---|---|---|
| V12-MOB-TRIPS.1 guest | Tap My Trips | Luggage, both account actions and Tokyo and Paris flight suggestions appear above the tab bar | [Pass](screenshots/ios/guest-tabs/trips.png) |
| V12-MOB-ACCOUNT.1 guest | Tap Account | Passport, both account actions, language, history, help and demo disclosure are visible | [Pass](screenshots/ios/guest-tabs/account.png) |
