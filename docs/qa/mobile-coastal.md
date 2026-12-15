# Coastal mobile verification

Flutter uses the shared coastal palette for Material controls, Cupertino presentation, and native launch chrome. The generated launcher uses harbor and seafoam. Property photographs use their original files. Checkout messages and live-region behavior were preserved.

## Tested builds

| Surface | Runtime | Verification |
| --- | --- | --- |
| iOS | DJL VoiceOver QA iPhone simulator on iOS 27.0, 1206 × 2622 | Launched the signed arm64 simulator candidate. Hotel discovery and the flight board use the coastal palette. Selected and unselected trip modes both render dark readable labels. The Cupertino date picker uses a lagoon action and tinted selection. Its bottom safe area renders the same white as the picker surface. |
| Android | Spare Android API 36 emulator at 160% text, 1080 × 2400 | Installed and launched the Debug APK. Hotel discovery, the harbor flight board, and both trip mode labels remain legible at larger text. The calendar month header contains the exact secondary foreground `#475F5A` and retains the contrasting lagoon selected day. |

The native test opened hotel discovery, opened and dismissed the check-in picker, then opened Flights with the synthetic Belize City and YYZ–BZE fixture defaults. The isolated mock API reported `synthetic` mode. Both QA targets retained their pre-test accessibility settings.

## Native screenshots

| Screen | iOS | Android |
| --- | --- | --- |
| Hotel discovery | [Screenshot](screenshots/ios/coastal-theme/hotel-search.png) | [Screenshot](screenshots/android/coastal-theme/hotel-search.png) |
| Date picker | [Screenshot](screenshots/ios/coastal-theme/date-picker.png) | [Screenshot](screenshots/android/coastal-theme/date-picker.png) |
| Flight discovery | [Screenshot](screenshots/ios/coastal-theme/flight-search.png) | [Screenshot](screenshots/android/coastal-theme/flight-search.png) |

## Build and handoff checks

- Mobile source fingerprint `ab8a600feb363ef8`.
- Flutter analysis and all 14 tests passed. The tests cover rendered label foregrounds for selected and unselected ChoiceChip, a selected FilterChip, palette contrast, and existing booking and checkout recovery cases.
- Generated palette drift check passed. Both native packages compiled, were installed, and were checked on their respective QA targets before replacing the release copies.
- [Android handoff APK](../../artifacts/local/release/djl-travel-debug.apk) SHA-256 `3dfe4ca76d7410e939021e32823c72600bb43b1e668810a95d2760d48e773deb`.
- [iOS handoff app](../../artifacts/local/release/Runner.app) bundle SHA-256 `4af12d09eb1a29106ce4b906cae2346f8f78ec8d93635b7f3fb03b16d63b6803`. Runner executable SHA-256 `f19b8dca7865c1ec1686e9094ff8bbbcc5941af7c1b3e235104b90b44573f5d4`. Strict recursive code-signature verification passed.
- The Android checksum covers the APK bytes. The iOS bundle checksum covers sorted relative file paths and content digests, including symbolic-link targets. The copied outputs match the installed build candidates.
