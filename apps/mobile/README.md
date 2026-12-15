# DJL Travel for iOS and Android

Run the isolated PostgreSQL, mock provider and API stack using the root README. Both devices use the same traveler identities and booking ledger. In Debug builds the default local API origin is `http://127.0.0.1:4300` on iOS Simulator and `http://10.0.2.2:4300` on the Android emulator.

From `apps/mobile`, install dependencies and validate before building.

```sh
flutter pub get
flutter analyze
flutter test
tool/check.sh                 # analyze + release config check + tests + lib/ coverage threshold
flutter devices
flutter run -d <device-id>
```

## iOS provider sandbox

Start the [provider sandbox](../../docs/operations/switching-modes.md). Launch the client with the matching profile.

```sh
flutter run -d "iPhone 17 Pro" --dart-define=DJL_PROVIDER_SANDBOX=true
flutter test --dart-define=DJL_PROVIDER_SANDBOX=true test/features/supplier_search_test.dart
```

To reproduce the [Home reference](../../docs/design/reference-home.md) locally, append `--dart-define=DJL_TRAVELER_NAME=Toni` to the iPhone command. Home starts on the hotel form. Stays remain unavailable on the current test account.

The directory asset links to the web Duffel airport file. It supplies codes and labels only. Flight prices and currency come from DJL's /v1/flights. The provider profile requires unexpired offers. Cars uses /v1/car-rates and preserves empty results. The server must separately have access to Stays before enabling the hotel tab with --dart-define=DJL_SUPPLIER_STAYS=true. Keep DJL_TEST_FIXTURES off for manual searches. Test prices cannot establish production availability.

## Android provider sandbox

First start the [sandbox stack](../../docs/operations/switching-modes.md) on the Mac and verify its test profile. Use an ARM64 Android emulator with access to the host API on port 4300. From `apps/mobile`, choose the running emulator ID from `flutter devices`.

```sh
flutter pub get
flutter test --dart-define=DJL_TEST_FIXTURES=true integration_test/duffel_sandbox_test.dart -d emulator-5554 --dart-define=DJL_PROVIDER_SANDBOX=true
flutter run --debug -d emulator-5554 --dart-define=DJL_PROVIDER_SANDBOX=true
```

The opt-in test requires Stripe test mode. It uses a synthetic traveler, a real Duffel test rate and the native app screens to reserve, retrieve and cancel a pay-at-counter rental. It opens a flight quote and checks for the native Stripe card field without making a card payment. The regular app is separate from the integration test runner. Sign in from Profile to reserve. Signed-out users can browse rates. Airport searches and Duffel Test Drive are separate.

## API address and transport security

- Debug builds may use plain HTTP only to a loopback host (`localhost`, `127.0.0.1`, `::1`, `10.0.2.2`).
- Profile and Release builds require `--dart-define=DJL_API_URL=https://...`. Without an HTTPS address the app opens a configuration notice and sends no request. The notice does not repeat the configured address.
- iOS: `Info.plist` has no App Transport Security exception. The "Debug Local Networking" build phase adds `NSAllowsLocalNetworking` to the built app in the Debug configuration only.
- Android: cleartext traffic is enabled only by the debug manifest (`src/debug/AndroidManifest.xml`).
- `dart tool/verify_release_config.dart` checks this statically (no Gradle or Xcode): it fails if the Android release build type can fall back to the debug signing config or lose its signing guard, if cleartext traffic or a network security config appears outside the debug source set, or if an ATS exception can apply outside the Debug configuration (any plist, a non-Debug xcconfig, a build setting, or a script phase not guarded by `if [ "${CONFIGURATION}" = "Debug" ]`). `--self-test` applies 18 mutations to a temporary copy and checks each one fails, and checks 2 harmless script edits still pass; pass a directory to check another copy. `tool/check.sh` runs both.

## Release signing

Android release builds never use the debug key. Provide either `android/key.properties` (gitignored):

```properties
storeFile=upload-keystore.jks     # relative to android/
storePassword=...
keyAlias=upload
keyPassword=...
```

or the environment variables `DJL_ANDROID_KEYSTORE_PATH`, `DJL_ANDROID_KEYSTORE_PASSWORD`, `DJL_ANDROID_KEY_ALIAS` and `DJL_ANDROID_KEY_PASSWORD`. Without them `flutter build apk --release` and `flutter build appbundle` stop with instructions.

On iOS, the bundle identifier is `com.djltravel.djlTravel` with automatic signing. Set your team (`DEVELOPMENT_TEAM`) in Xcode or through `xcodebuild` for device and archive builds. Simulator builds need no team.

iOS requires deployment target iOS 15 or later. If the Xcode 27 Flutter simulator build reports a fat-binary architecture error, build the Runner workspace for the specific Apple Silicon simulator with `ARCHS=arm64 ONLY_ACTIVE_ARCH=YES`. Android requires API 23 or later, subject to the installed Flutter toolchain's minimum.

## Structure

- `lib/core`: configuration (`app_config.dart`), transport (`travel_api.dart`, `travel_failure.dart`), session, router (`app_router.dart`), services (`app_services.dart`), the product kind enum (`offer_kind.dart`) and validation rules (`validation/`).
- `lib/features/<feature>/data`: one repository interface per feature, with its API implementation. Widgets never call the generated client directly.
- `lib/features/<feature>/presentation`: screens and kind-specific widgets.
- `lib/shared/offer_kinds/offer_kind_view.dart`: how each kind renders in shared details, checkout, trips and receipt screens. An unknown kind fails closed: no booking, no cancellation, and a neutral notice.

To add a kind such as `car`: add one `OfferKind` case, an `OfferKindView` and screens under `lib/features/cars`, then register the view and the Explore entry. The exhaustive switches show each place the compiler requires.

## Accounts

Travelers sign in or create an account with an email and password (minimum 15 characters), using the same rules and wording as the web app. The session token is kept in OS secure storage. Passwords are never stored. The synthetic Traveler A/B shortcuts and the "Local demo" label appear only in Debug and Profile builds.

## Acceptance

Choose a supported origin and destination and reasonable local dates. Search defaults are based on today's date. Travelers A and B are separate mock identities. Checkout requires accepting the total and booking terms. The three test payment options exercise an approval, a decline, and a verification challenge. When the API runs Stripe payments (`GET /v1/payment-config` answers `stripe`), checkout shows Stripe's card field instead (`flutter_stripe`; card data stays in Stripe's SDK and only the PaymentMethod id is sent), and a 3-D Secure challenge is completed in the app before the same purchase is sent again under its key. Tests and synthetic builds keep the test options: `AppServices.cardPayments` is null there and only `main.dart` wires the Stripe implementation. Android needs `FlutterFragmentActivity`, a MaterialComponents theme and `android/app/proguard-rules.pro`; iOS 13 or later. Use My Trips to retry a still-unconfirmed purchase after an app restart. The recovery action replays the original request. Saved traveler details need both a name and an email. Tests and screenshots should use synthetic details only.

`integration_test/booking_journey_test.dart` runs the hotel and flight booking journey against an in-memory synthetic backend. It needs a simulator or emulator (`flutter test integration_test/booking_journey_test.dart -d <device-id>`). The same journey also runs on the test host as `test/features/booking_journey_test.dart`. Neither replaces the Computer Use evidence required for native journeys.

The generated API dependency is `packages/contracts/generated/dart`. Run the root client-generation command before building when the versioned contract changes. Booking data and transaction decisions come from the API.

Hotel photos are bundled, never fetched from the API host. `PropertyPhoto` maps the offer's `details.photoPath` (`/images/stays/<name>.webp`, the same path the web serves) to `assets/images/stays/<name>.webp`; a stay without a known photo shows the placeholder. When the synthetic catalog gains a photographed stay, copy its file from `apps/web/public/images/stays/` and add the name to `bundledStayPhotos`.

Quote expiry times are shown in the offer's own zone ("Thu, Jan 7, 2027 · 10:15 (Toronto time)") using the bundled IANA data from the `timezone` package; without a zone they read "(local time)".

The traveler API ends a session after 15 idle minutes. A request refused with 401 shows "Your session ended. Sign in again." Checkout signs in on its own page and keeps any purchase that may have been sent recoverable with its original key; other screens close and the sign-in screen opens.
