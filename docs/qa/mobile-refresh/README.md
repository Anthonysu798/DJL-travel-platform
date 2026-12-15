# DJL Travel mobile review · December 14, 2026

Local engineering review of V12-MOB-EXPLORE, V12-MOB-TRIPS and V12-MOB-ACCOUNT. All three remain in progress for release. Source fingerprint `892bcc98e9f24c73` covers mobile library code, guide data, API source, contract and message catalogs from the [file inventory](files.md). No Git metadata is present. The native screenshots span the review iterations. The final language bundle adds translations to the same implementation.

**[24-screen native contact sheet](contact-sheet.jpg) · [Before and after](before-after.jpg) · [Design study and illustration prompts](../../design/mobile-refresh.md) · [Photo credits](credits.md)**

### What to inspect

The upper row of the comparison shows the previous Home, Explore, guest Trips and notifications. The lower row shows the corresponding revised surfaces. Fixtures and selected filters differ. Native captures use a compact iPhone SE simulator and a 1080 × 2400 Android emulator. Guest and synthetic traveler A used isolated review bundle IDs against local PostgreSQL and the mock service. Jamie is the test display name. Native captures use December 14 in Toronto. Flutter fixtures use a January 7, 2027 clock.

| Area | Native evidence and result |
| --- | --- |
| Launch | [Horizon to restored Home](video/launch.mp4), [loading](ios/home-loading.png), [loaded](ios/home-final.png), [first launch](ios/launch-check.png), [tour replay](video/tour.mp4). Native assets hand off to a matching Flutter mark. The returning profile keeps its saved avatar. Guest, sign-in and account creation paths are distinct. Signed-in replay ends with Done. |
| Explore | [Browse tabs and collections](video/browsing.mp4), [filter](ios/active-final.png), [region restored](ios/region-final.png), [Surprise](video/surprise.mp4), [search](ios/lisbon.png), [detail](ios/destination.png), [regional list](android/browse-final.png). [Spanish Explore](ios/spanish.png) and [saved Lisbon](ios/saved-spanish.png) displayed translated labels. Europe showed ten matches in the observed state. Surprise selected Amsterdam from that set. The Lisbon photo loaded and the detail indicated unavailable flights. |
| Identity | [Save and return Home](video/identity.mp4), [edit](ios/avatars.png), [success](ios/updated.png), [dark settings](ios/dark-settings.png). After editing the local profile, Home displays Jamie and the chosen suitcase. Dark mode applies to profile and settings. |
| Notifications | [Unread](android/unread-final.png), [reveal](android/swipe-final.png), [empty](android/empty-final.png), [restored](android/undo-final.png), [recording](video/undo.mp4). Removing the Lisbon notification cleared its unread indicator. Undo restored the row and count. |
| Trips | [Guest](ios/trips.png), [member](android/latest-trips.png), [itinerary](android/itinerary-final.png), [receipt](android/booking.png), [open itinerary and receipt](video/itinerary.mp4). The Jan 18 hotel displayed local check-in at 3 pm. The pending flight stayed under Other bookings. Reference numbers are masked and the receipt transition is cut to protect them. |

### Controlled renders

[Loading video](video/loading.mp4) uses actual Flutter widgets rendered at 24 frames per simulated second with a controlled two-second transport delay. [Before](renders/guide-012.png) and [after](renders/guide-070.png) share the same hero height. Delays of 0, 500, 2,000 and 5,000 ms were exercised. [Empty](renders/empty.png), [upcoming](renders/upcoming.png) and [past](renders/past.png) use synthetic repositories. Past means dates have elapsed. A completed stay cannot be inferred from a confirmation. These are widget captures, separate from the native evidence.

Explore renders cover 320 × 568, 375 × 667, 390 × 844, 393 × 852, 430 × 932, 360 × 800, 412 × 915 and 820 × 1180. Examples include [French at 200%](renders/filters-320-fr.png), [Spanish at 130%](renders/root-360-es.png), and [tablet](renders/root-820-en.png). Device coverage is narrower than the render matrix.

### Progress and review passes

1. **Audit and integration.** Inspected the Flutter shell, identity, receipts, generated clients, published catalog and feature flags. Captured the [previous app](before/). Replaced the twelve-entry client list with a cursor-based public guide, added editorial fields and photo credits, rebuilt generated clients and checked the published data. Moved the former fixture into tests. Preserved separate booking controllers, server capability checks and checkout.
2. **Visual review.** Revised the initial plain Home loading block after inspecting a cold start. Applied the shimmer within the search surface. Replaced the small second-tour icon strip with the illustrated hotel scene, consolidated duplicate geographic selectors, and replaced the original tall [two-event sheet](android/itinerary.png) with the [compact timeline](android/itinerary-final.png). The flight, stay and car illustrations identify event types. Longer lists use the large scrollable sheet.
3. **Interaction and performance.** Updated the swipe threshold, animated collapse and expiry of Undo. Repeated the unread flow, profile save, session restoration, date and filter checks. Added pull-to-refresh and delayed additional guide pages. Checked a first-page-only request followed by concurrent requests for the rest, cache retention on failure and failure recovery. Updated old splash and guest-feed tests to exercise the new behavior. Reviewed the recordings and masked receipt identifiers.

### Data and capabilities

- `GET /v1/discovery/guide` returns public editorial records from a published revision. The endpoint accepts q, region, mood, locale, cursor and limit. Revision-bound cursors prevent mixing pages. API publication validates slugs, guide fields, photos and airport format. Mobile shares a repository, loads 12 records first, then continues in pages of up to 32 on demand. A search, restored filter, missing favorite or initial browse can request all remaining metadata. Full-resolution images are requested as needed, with a 320 px variant for compact rows. Twelve existing images are bundled. The 42 additional images come from the DJL media route. First use requires a published guide and an enabled service.
- **54 places, 32 countries or territories, 14 regions.** Canada, United States, Mexico, Caribbean, Europe, Southeast Asia, East Asia, South Asia, Middle East, Africa, South America, Australia, New Zealand and Pacific islands. Four travel moods cover cities, coast, mountains and road trips. Additional controls cover origin, trip length, date window, saved places, geographic scope and a test-fare ceiling when applicable. The guide itself publishes no fare or availability data. English, French, Spanish and both Chinese scripts cover current place names, regions, countries and editorial suggestions. New entries can ship without a client update. New editorial translations need matching catalog keys to avoid English fallback.
- Local DJL API and PostgreSQL provide the guide, favorites, profile sessions, inbox, mock search and synthetic bookings. The existing Duffel flights, Duffel Stays and Stripe adapters were not exercised with production credentials. The historical Stays 403 was not rechecked. No real supplier availability, payment, car reservation or ticket issuance was verified. The app does not query Wikimedia or Unsplash at runtime. See [sources and licensing](credits.md).
- Avatar and display name are device-local, stored securely per API origin and signed-in alias. The greeting follows local time, including resume and a minute ticker. Guide preferences are device-scoped. The platform inbox uses existing account or guest identity. The local fallback retains device read and removal markers. Deletion is deferred for five seconds, so a process exit during Undo can leave the server record intact. No OS push integration was added.
- My Trips groups loaded reservations by status and dates. Search, type and date filters and the itinerary work on loaded pages. Load more remains available. Receipt, cancellation and refund logic remain server-authoritative. No automatically issued boarding passes, rebooking or fabricated completion status were added.

### Measurements and scope

| Measurement | Result |
| --- | --- |
| Local public HTTP, one warm-up then median of five warm reads | Existing unpaged destinations response 23,767 bytes and 1.73 ms. Twelve-place guide response 8,301 bytes and 0.37 ms. The first response is about 65% smaller. Payloads have different fields and coverage. This does not measure end-to-end startup or total catalog transfer. |
| Lisbon media | 18,568-byte thumbnail and 139,912-byte larger variant. |
| Android debug emulator, 60 Hz display | [66 presentation intervals](android-scroll-ms.csv) from the last continuous SurfaceFlinger sample during three Explore swipes. Median 36.2 ms, p95 51.7 ms, maximum 80.0 ms. This misses a 16.7 ms target. A point-in-time Android memory report showed 475,092 KB total PSS. This is not a leak test. |
| Android cold launch | The last isolated debug install reported 7,739 ms through Android activity manager. Simulator and emulator timings include debug overhead. No physical profile or release performance claim. |

The screen recordings include normal interaction delays. The iOS launch still shows the Home background and avatar filling in after the first frame. Shared skeletons cover loading sections, photos, Home, guide, and inbox, with existing booking loaders retained. Full layout parity for every nested booking, checkout and error surface is still open. Remaining checks include physical-device haptics and rendering, TalkBack and VoiceOver, high-refresh hardware, more landscape and large-text journeys, offline photo persistence, translation review and production supplier, storage and payment access. The full repository and release gates were not run.

### Run and verify

Use an isolated development instance with PostgreSQL, Node, project dependencies, Flutter and the native SDKs installed. The local API command seeds mock providers and bootstraps the guide for this instance.

```sh
DJL_INSTANCE=travel-refresh DJL_LOCAL_DB_PORT=55486 DJL_LOCAL_API_PORT=4386 DJL_PLATFORM_ENABLED=1 DJL_DISCOVERY_ENABLED=1 python3 infra/local/stack.py api
python3 packages/contracts/generate.py --check
python3 infra/local/validate-tracker.py
node --test tests/contract/mobile-guide.test.mjs tests/contract/openapi-conformance.test.mjs tests/unit/api/route-table.test.mjs
node --test tests/integration/traveler-platform.test.mjs
cd apps/mobile
flutter run --dart-define=DJL_API_URL=http://127.0.0.1:4386 --dart-define=DJL_PLATFORM_ENABLED=true
```

Use `http://10.0.2.2:4386` for an Android emulator. The test commands below use shell brace expansion from the mobile directory.

```sh
flutter analyze --no-pub lib test/{mobile_refresh_test,inbox_swipe_test,tour_test,organizer_test,guide_repository_test,refresh_review,explore_review}.dart test/features/trips test/features/account/system_pages_test.dart
flutter test --no-pub -r expanded --concurrency=3 test/{mobile_refresh_test,inbox_swipe_test,tour_test,organizer_test,refresh_review,explore_review,place_sheet_test,explore*_test,guide*_test}.dart test/features/{home_interactions,reference_home,home_inbox}_test.dart test/features/home/home_browse_test.dart test/features/account test/profile_flow_test.dart test/auth_flow_test.dart test/core/language_test.dart test/features/trips/
```

Results on the review build were 323 Flutter tests including controlled render checks, 39 contract and HTTP route tests, five PostgreSQL integration tests, scoped Flutter analysis with no issues, current generated clients, valid tracker, successful Xcode simulator and Gradle debug builds. Review installations used separate bundle IDs. No commit, push or production deployment.
