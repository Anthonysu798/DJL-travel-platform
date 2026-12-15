# DJL Travel · Loading and scrolling review

December 14, 2026 · Toronto · Local review build `a00ee9f76aaadcbc` · [Changed Dart files](files.md) · [Previous iteration](../mobile-refresh/README.md)

[Native captures](native.jpg) · [Loading and loaded pairs](loading.jpg) · [iOS launch](ios/launch.mp4) · [Android Home and Explore](android/open-explore.mp4) · [Controlled guide transition](flutter/guide.mp4)

## What changed

1. Home uses the search form's actual row, date, and action constraints, including stacked dates at large text sizes. The public catalog now enables search before device persistence and guest favorite synchronization complete. A pending account lookup cannot hold the search controls. The guest import checks for unresolved local favorites before issuing another account refresh.
2. Explore mounts on first selection. Profile and Trips follow the same rule. Home keeps the shared inbox available, and inactive tabs pause Flutter tickers. A return to a tab preserves its state. The shell warms public artwork during launch and Home preloads only the leading bundled destination photo after paint. Full image and collection loading remain demand-driven.
3. A shared finite animation drives related placeholders. In reduced motion the sweep stops and the disabled search action stays hidden. Explore reserves room for the first photo and rail. Search and saved places now announce destination loading, use photo-sized placeholders and distinguish failed requests from empty results. The retry path retains the typed search.
4. My Trips reserves the update line, controls, heading and the 140-point lead image. Hotel cards and loaders share the same 1.7 aspect ratio. Flight endpoints reserve space for the day. The rental loader includes specs, mileage, pickup and cancellation text. Property photos fade in when decoded. The checkout and receipt status logic stays explicit throughout payment, confirmation and cancellation.

## Native review

The first three rows of [native.jpg](native.jpg) are iPhone SE simulator captures. The last row is Android API 36 on a temporary, read-only 1080 × 2400 emulator. Both used debug builds and the local DJL mock service on port 4386. The screens shown here use the device clock on December 14. Search prices and inventory are synthetic.

- The iOS review opened Home, Explore, the library, My Trips and Profile. Guest screens showed the pilot. Signing in as the test traveler restored Jamie and the suitcase in [Profile](ios/member.png) and [Home](ios/member-home.png). Guest favorites stayed separate. No merge was accepted.
- The iOS searches returned [one Vancouver stay](ios/hotel-results.png), [seven Toronto to Vancouver fares](ios/flight-results.png), and [13 Calgary rental options](ios/car-results.png). Returning to [Explore](ios/explore-return.png) retained the guide. These checks end at results. They do not establish checkout or supplier fulfillment.
- During the Android review the previous [first opening](android/explore-final.png) showed a blank hero behind the caption. After warming the leading photo, [first opening](android/first-open.png) showed Banff as soon as the tab appeared in this run. The weekend rail filled in later [on the same screen](android/explore-ready.png). Additional Android images without the ready suffix include earlier passes. The clips are trimmed at the ends. The Android clip starts near the end of native launch.
- The background and avatar can still finish decoding after the first Home frame on cold launch. The final Android activity manager cold launch measured 10,971 ms with test and capture overhead. This remains a debug emulator measurement.

## Controlled visual checks

[loading.jpg](loading.jpg) pairs the initial and loaded states of Home, Explore, My Trips, hotels, flights and rental cars. These are direct Flutter widget renders at 390 × 844 using synthetic repositories, captured separately from the native runs. The fixtures deliberately omit some image URLs to show fallback behavior. The [guide video](flutter/guide.mp4) uses a simulated two-second delay at 24 frames per second. The widget fixtures use January 7, 2027. Rows with variable-length text, extra fees, stops or multiple legs can still change height.

| Check | Observed |
| --- | --- |
| Home search card and first planning card | Positions within two logical pixels at 320 and 390 points, plus 360 at 130% text and 375 at 200% |
| First upcoming trip | Photo start within two logical pixels, same width |
| Hotel photo | First measurement 167 vs 196.47 points, now within one point |
| Flight card | First measurement 152 vs 168 points, now within eight points |
| Rental card | First measurement 280 vs 358.4 points, now within eight points |

## Explore profile workload

The [profile tool](../../../apps/mobile/tool/guide_profile.dart) runs the real Explore page with a fixed twelve-place local fixture. No service or credentials are needed. The two Android profile builds differ in photo decoding, page retention, overlay and repaint work. Measurements isolate those rendering changes. They precede the later shell, loading and account refinements. The Android emulator uses software graphics. This test exercises the scroll, not the whole app or network. Keep production builds pointed at the normal main entry point.

The profile workload scrolls 752.42 logical pixels down and back in three seconds. It runs one initial pass and three warm passes on each build. The following table uses the median of the three per-pass metrics from [baseline](profile/base.json) and [updated](profile/after.json). Pass zero is included in both raw files. Flutter framework and raster durations are separate engine timings. These are different from the SurfaceFlinger intervals in the previous report.

| Metric | Before | After |
| --- | ---: | ---: |
| Flutter image cache | 31,844,800 bytes | 16,481,600 bytes |
| Median UI build | 0.569 ms | 0.377 ms |
| Median raster | 40.279 ms | 33.124 ms |
| 95th percentile raster | 67.191 ms | 51.443 ms |
| Raster frames above 16.67 ms across warm passes | 222 of 243 | 280 of 291 |

The cache shrank by 48.2% and the median raster time fell by 17.8%. The proportion above budget increased. The emulator still misses the 60 Hz target. Physical-device profile runs, high-refresh displays, frame pacing, accessibility services and haptic quality remain open gates. No production integrations were exercised.

## Verification

All 900 selected Flutter tests passed with no tap warnings. Analysis of the mobile library, benchmark and scoped tests reported no issues. Both native debug builds succeeded. The initial run identified taps outside the rental filter and a finder that landed on the retry wrapper. The final checks scroll the Manual chip into view, assert selected and cleared states, and tap the actual Retry button.

## Reproduction

Run the following from the mobile directory with cached dependencies and a compatible target. The last command uses a separate test device or application ID because the tool is a benchmark entry point.

```sh
flutter analyze --no-pub lib test/{loading_review,loading_geometry_test,place_sheet_review,mobile_refresh_test,inbox_swipe_test,tour_test,organizer_test,guide_repository_test,refresh_review,explore_review}.dart test/features/cars/car_redesign_test.dart test/support/drivers/hotel_search_driver.dart test/features/hotels/hotel_results_test.dart tool/guide_profile.dart test/features/trips test/features/account/system_pages_test.dart
flutter test --no-pub -r expanded --concurrency=3 test/{mobile_refresh_test,inbox_swipe_test,tour_test,organizer_test,loading_geometry_test,loading_review,refresh_review,explore_review,place_sheet_review,loading_review,refresh_review,explore_review,place_sheet_review,place_sheet_test,explore*_test,guide*_test}.dart test/features/{home_interactions,reference_home,home_inbox}_test.dart test/features/home/home_browse_test.dart test/features/account test/profile_flow_test.dart test/auth_flow_test.dart test/core/language_test.dart test/features/trips/ test/features/{hotels,cars,flights,checkout} test/features/platform_discovery_test.dart test/ui/components_test.dart test/traveler_session_test.dart
flutter run --profile -t tool/guide_profile.dart
```

The native builds used the [local mock setup](../mobile-refresh/README.md). Render outputs land in `artifacts/local/refresh/renders` and the other existing review folders. [Scoped analyzer output](analysis.txt) and [selected test log](flutter.txt) accompany this run. The complete repository suite and production release gates are outside this evidence.
