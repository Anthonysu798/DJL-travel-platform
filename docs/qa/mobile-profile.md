# Traveler profile review

V12-MOB-ACCOUNT remains in progress. This pass covers the mobile profile tab, personal settings and the shared sign-in form. Explore, checkout, supplier activation and release certification are outside this pass.

## Design

The supplied second image sets the hierarchy. Profile and sign out share the top row. The avatar opens editing, with a separate photo sheet and save receipt. DJL uses its native Geist, ink, lemon, flight photography and existing app navigation. Personal settings support light, dark and device appearance. Other destinations keep the booking theme. See the existing [mobile design references](../design/mobile.md) for the shared account and sign-in patterns.

The built-in ImageGen tool generated the transparent artwork. Files are under `apps/mobile/assets/images/home/`.

* `pilot.png` — Premium stylized 3D character avatar portrait for a travel app. Charming smiling white polar bear pilot wearing classic black aviator sunglasses with a little reflected blue sky, a lemon yellow silk scarf fluttering to the right, and a black captain hat with a small gold wing pin. Big round sculpted head, white soft flocked toy texture, head and shoulders only, front view. No text. Square isolated on transparent background. Soft studio lighting. Fill frame, keep entire silhouette inside with 5% margins.
* `boarding.png` — A striking 3D product illustration of a single glossy lemon yellow ribbed hard-shell rolling carry-on, floating at a slight jaunty tilt, telescoping black handle, white boarding pass tucked under black strap, a tiny white jet flying past it to the right, carefully art directed playful luxury travel app, no readable text or logos. Square isolated on transparent background. Soft studio lighting. Fill frame, keep entire silhouette inside with 5% margins.

## Data and deployment

Personal details are scoped to the API origin and signed-in traveler in OS secure storage. They do not overwrite checkout details or verify a phone number. Biometric lock protects profile editing on supported devices. The app uses the existing in-app notifications inbox. No remote push delivery was added. The terms and privacy copy describes the test service and needs review before public release.

Apply migration 040 before starting the updated API. Deploy web and mobile support for authenticator codes before enabling enrollment. An authenticator setup key is shown during enrollment only. Keep it private. Losing the authenticator and its backup has no self-service recovery flow. Do not use the authentication test on real accounts.

## Reproduction

Run from the root with local synthetic data. The isolated instance uses its own database, synthetic credentials and live device clock for six-digit authenticator codes. No session material should be captured.

```sh
DJL_INSTANCE=profile-review DJL_LOCAL_DB_PORT=55481 DJL_LOCAL_API_PORT=4381 python3 infra/local/stack.py api
node --test tests/security/traveler-factor.test.mjs tests/contract/openapi-conformance.test.mjs
node tests/security/profile-authenticator-flow.mjs
cd apps/mobile
flutter test --concurrency=2 test/features/account test/profile_flow_test.dart test/auth_flow_test.dart
flutter run --dart-define=DJL_API_URL=http://127.0.0.1:4381
```

On the Android emulator use `http://10.0.2.2:4381`. Use the test traveler shortcut for UI review. Use a synthetic email account for authenticator enrollment. The server test checks unauthenticated rejection, invalid password rejection, enrollment, mandatory challenge, consumed-code rejection, fresh-code login, disabling the factor and revocation of the earlier session.

## Observations on 2026-12-14, Toronto time

[Native screen review](screenshots/profile-review.jpg) · [iPhone SE captures](screenshots/ios/V12-MOB-ACCOUNT/) · [Android captures](screenshots/android/V12-MOB-ACCOUNT/)

* iPhone SE 3rd generation, debug, 375 × 667, final Flutter kernel SHA-256 prefix faa4043e7c1c. Opened guest Profile, opened Sign in and used the Traveler A shortcut. Opened Edit, selected Andorra, chose the pilot, saved and dismissed the success sheet. Verified the flag and prefix changed together. Viewed Security, Language, Terms and Privacy. Guest and sign-in shots precede the picker and accessibility refinements. The later run confirmed the new picker, editor, avatar sheet, save receipt and explicit button roles. Xcode built and launched after a direct simulator run. Flutter logged a native_assets SdkRoot warning during sync.
* Medium Phone API 36 emulator, 1080 × 2400, debug review package with application ID suffix .profilereview, final APK SHA-256 prefix e2271091fbe1. Guest opened Language, selected Dark, changed haptic feedback to Off and opened Notifications. Confirmed all five language names rendered on both platforms. The final Android install retained Dark and Off. Other Android screenshots precede the country picker refinement.
* Flutter feature, auth and profile suite passed 129 tests. Widths 320 and 390 exercised invalid name, country search, invalid and valid phone numbers, saving and reopening. Guest actions also exercised at 200% on both platform themes. The two extra visual harness tests passed independently. The non-native harness lacks Chinese font fallback. Native captures are authoritative.
* 85 web account and gateway tests passed. 38 Node contract, route and authenticator tests passed. The separate synthetic Postgres/API authenticator lifecycle passed. Targeted Flutter analysis passed. A broader analysis reported three unrelated style findings in home/data/discovery.dart.
* Open checks include physical biometrics and vibration, personal gallery import, hardware authenticator app pairing, complete translation of new prose, legal review and hosted rollout. Do not mark the release gate verified based on this evidence.

## Illustrated sheets, December 14, 2026

The new [iPhone SE comparison](screenshots/ios/V12-MOB-ACCOUNT/profile-sheets.jpg) and [save interaction recording](screenshots/ios/V12-MOB-ACCOUNT/profile-saved.mp4) supersede the original profile confirmation, country and avatar captures. Kernel prefix 6721110e9e89, synthetic Traveler A, local device time. Opened Edit, previewed the suitcase, returned to the pilot, opened country selection, saved, replayed the flight and checked the empty Recent searches sheet. The recording is trimmed with a final still hold. Verified 131 Flutter tests including review renders, 320 × 568 reduced motion, 390 × 640 replay, phone validation and search with a keyboard inset. Scoped Flutter analysis passed. Android native retest and physical haptics remain open for this revision.

Built-in ImageGen transparent source prompts, encoded as WebP for the app in apps/mobile/assets/images/home/

* profile-flight.webp — Stylized-concept, isolated transparent PNG, wide landscape 3:2 composition for DJL Travel mobile profile save celebration. A delightful tactile high-end 3D miniature diorama: one gleaming ivory passenger airplane with tiny black oval windows, silver engines and a vivid lemon-yellow tail and wing tips, banking upward to the right across a cluster of three soft fluffy dimensional white and pale blue clouds. Beneath it floating at a slight tilt in foreground a small black leather passport with fine gold embossed globe and a bright lemon yellow boarding pass sticking out. Plane hero large and expressive, passport secondary. Art direction luxury playful stop-motion model, soft realistic lighting, beautiful finely detailed materials, studio ambient occlusion, clean silhouette, reads well at 230px wide. Compact horizontal arrangement. All objects fully visible, generous transparent margin around silhouette, no ground, no other background, no people, no text, no logos, no check marks, no border, no UI.
* profile-globe.webp — A single beautiful tactile 3D collectible travel icon isolated on transparent background: ivory desktop globe with light blue oceans, ivory raised land shapes, a slim polished brass meridian, black enamel pedestal and one bright lemon yellow location pin on its side. Front three-quarter angle, slight playful tilt, studio lit luxury stop-motion miniature, smooth surfaces and a strong clear silhouette, square, no type or lettering, no logos, no ground, no backdrop. Fills the frame with 5 percent clear margins. For a mobile travel app country chooser.
