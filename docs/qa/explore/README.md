# Explore guide QA · 2026-12-14

[Before and after](before-after.jpg) · [16-screen review, 3184 × 5624](contact-sheet.jpg) · [Design rationale, sources, artwork prompt and changed files](../../design/explore-guide.md)

## Device runs

All booking responses in this review use the isolated local synthetic API on port 4381. Guest sessions, device calendar December 14, 2026, sample fare date February 6, 2027. No supplier or payment requests were made against production. No purchase was attempted. Native captures span the initial build, two rounds of feedback and the final save regression fix. Hash prefixes for the final iOS simulator kernel and Android review APK are f70ec468ff55 and a578360fc9e0. The Android review package used a temporary Gradle application ID suffix to protect the existing installation.

| Check | Expected and observed | Evidence |
|---|---|---|
| Original iPhone SE | Home already has the three booking verticals. Explore opened another stay or flight search. | [Home](ios/home-before.png), [Explore flights](ios/before-flight.png), [Explore stays](ios/before.png), [destinations](ios/destinations-before.png), [Trips](ios/trips-before.png), [Profile](ios/profile-before.png) |
| iPhone SE, 375 × 667 | A photograph and reason to visit appear immediately. Mountains and Coast narrow the list. | [First screen](ios/final.png), [Mountains](ios/mood.png), [Coast](ios/coast.png) |
| Controls and pricing | The local Toronto one-way economy sample dropped from 11 editorial matches to 2 priced city matches at USD 500. No price was inferred for a road destination. | [Departure](ios/origin.png), [Dates](ios/dates.png), [Filters](ios/budget.png), [Live count](ios/active-budget.png), [Applied](ios/filtered.png) |
| Saved list | Save, open, remove and reopen. Banff stayed saved across restart. | [Saved](ios/saved.png), [Empty](ios/empty.png), [Reopen](ios/latest.png), [Save recording](video/save.mp4) |
| Surprise | With Mountains selected, draw Banff followed by Whistler. Open details, search its gateway from YYZ on Jan 14, then return to Mountains. | [Reveal](video/surprise.mp4), [Detail](ios/detail.png), [Synthetic results](ios/flight-results.png), [Return](ios/returned.png) |
| Final detail | Scroll Tofino to booking actions, then use Back to restore Coast. | [Photo](ios/tofino.png), [Pinned controls](ios/planning-final.png), [Restored](ios/restore-final.png) |
| Android API 36, 1080 × 2400 | Scroll through both collections and the separate fare list. Swipe Banff to Tokyo, open planning and return to Tokyo. | [Scroll video](video/scroll.mp4), [First](android/final.png), [Short trips](android/scroll1.png), [Longer](android/scroll2.png), [Fares](android/scroll3.png), [Tokyo](android/swipe.png), [Detail](android/actions.png), [Back](android/returned.png) |
| Cross-tab regression | Tokyo was absent from Home’s original five names. A regression test reproduced a negative image index. Save Tokyo on Android and open Home’s saved list after the fix. The correct card now appears. | [Explore](android/tokyo-save.png), [Home](android/home-tokyo.png) |

## Refinement

1. [Initial device pass](ios/pass1.png) and [initial filters](ios/filter1.png). Replaced the duplicate balloon with a globe for All. Brought the fare ceiling above the fold, grouped remaining places by trip length and allowed the departure controls to wrap. A 200% filter heading had split words.
2. [Intermediate compact render](flutter/pass2.png). Adjusted the Surprise me label, reduced unnecessary wrapping, made the fare constraint explicit, improved large-text price rows and pinned detail navigation after checking a return from results. [Final compact render](flutter/root-320-en.png) and [French at 200%](flutter/filters-320-fr.png).

The flutter directory contains Flutter-engine renders from the test harness, separate from native device captures. [Loading](flutter/loading-390-en.png) uses an explicitly held fare phase. The journey test holds a pending request, simulates failure, retries and verifies zero matches and reset. The videos are captures of real simulator or emulator gestures, with idle intervals shortened on iOS.

## Automated checks

From apps/mobile, 174 tests passed in the following focused run. Targeted analysis passed. The suite includes 320 × 568, 375 × 667, 390 × 844, 393 × 852, 430 × 932, 360 × 800, 412 × 915 and 820 × 1180. French 200% and Spanish 130% were rendered separately. The guest and account save boundary test switches synthetic session identities. Three separate tests open the existing flight, hotel and car result flows.

```sh
flutter analyze --no-pub lib/features/home test/{explore*,guide*}.dart
flutter test --no-pub -r expanded --concurrency=2 test/{explore*,guide*}.dart test/features/{home_interactions,reference_home,home_inbox}_test.dart test/features/home/home_browse_test.dart test/features/account test/profile_flow_test.dart test/auth_flow_test.dart
```

## Limits

* The local readiness check passed. The optional discovery feed returned 404. The offline guide works from bundled photography and editorial copy. Fares use the existing shared sample requests and test currency. The feature is not a flexible-date market search. Next weekend and Next month propose editable dates. Suggested nights are editorial. Search results recheck supply. No paid map or location permission was introduced.
* Full live supplier, remote guest merge, production hotel availability, physical haptics, hardware screen readers and native 200% testing on every size are unverified. iOS debug sync emitted a native_assets SdkRoot warning. Simulator launch and interaction succeeded.
* This is not the whole repository suite. Legacy R13 tests such as explore_first_screen_test.dart, explore_tabs_fit_test.dart and parts of app_shell_test.dart still assert the removed booking form. Their historical release criteria remain superseded and unverified. No historical results were marked current.

## Collection update · December 14, 2026

[Final collection screens](collections/overview.jpg) · [Save, page and expand recording](collections/collections.mp4) · [Saved after relaunch](collections/saved.png) · [Test fare handoff](collections/results.png)

The image strip, expandable panoramas and ticket previews supersede the earlier list and flight-row captures. The final iPhone SE debug kernel starts with fdedfa6c91. Used the local guest fixture, saved Québec City and New York from the weekend strip and Whistler from the longer collection, confirmed three saves after restarting and removed those three test saves. A Feb 6 YYZ to JFK preview opened the same one-way route and date in synthetic results. No reservation was made. The recording omits idle time between actions.

The focused run above now includes explore_collections_test.dart and passed 178 tests. Targeted analysis was clean. The new checks cover 320, 390, 412 and 760 logical pixels, large text, reduced motion, separate save and open controls, haptic callbacks with feedback on and off, preview and fare search. The test harness uses an unavailable preference store to exercise the temporary failure notice. This update was reviewed on iPhone SE and in Flutter renders. The earlier Android device evidence predates the collection change. Physical haptic strength was not tested.

## Explore navigation and library · December 14, 2026

[Final iPhone SE captures](library/review.jpg) · [Search result restored on Back](library/restored.png) · [Saved item restored](library/undo.png) · [Direct photo selection](library/tokyo-feature.png)

The current guide has a pinned Explore header with separate search and saved actions. The preview bars at the foot of a featured photograph jump directly to the other choices. Search indexes localized and English guide content, airport codes, names and activities locally. It uses the 12 editorial destinations, independent of fares or active mood. Saved places show all hearted locations, including ones outside the current filter. The user can sort by trip length and undo an individual removal for five seconds. The active session generation guards undo.

Verified on the iPhone SE simulator, Flutter kernel 3513c9c9dc, synthetic guest. Opened the app with two local saves, removed and restored Banff, cleared both test favorites, typed HND, opened Tokyo, returned to the same query and directly selected Tokyo from the featured image control. The targeted suite above with explore_library_test.dart included passed 180 tests. Home feature and Explore test analysis passed. The compact test exercised the keyboard inset and reduced motion. Android hardware, Android emulator, and physical haptics were not tested for this revision. The earlier release limitations still apply.
