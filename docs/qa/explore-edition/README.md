# Explore · iPhone SE review

December 14, 2026 · local build acdccf66ce78a82b · V12-MOB-EXPLORE.1

[SE before and after](se.jpg) · [SE collections and fares](se-sections.jpg) · [16 Pro Max before and after](pro-max.jpg) · [Small-screen and translated renders](responsive.jpg)

## Design decisions

Explore helps someone choose a place before they have firm dates. The iPhone SE baseline scattered the route and date controls above the photograph and the categories below it. The small type and several different kinds of illustration made the sections difficult to scan.

- The header keeps search and saved places pinned. Departure, timing, filters and travel categories now form one group. The controls measure the translated text and stack when needed.
- The destination photo carries the place name and trip length. The idea sits on white below it. A yellow ticket with a balloon marks Surprise me. The category icons use the app's rounded stroke family, with a yellow sun and an underline marking the selection.
- Two nights away keeps its swipe gallery and next action. A little longer uses expandable photo rows, with a separate night count. The sample fare list aligns each city and price, then its route and date. The vertical ordering of these sections and the regional groups is preserved.
- Main controls, category targets, carousel segments and favorite buttons have at least 48 logical pixels of touch area. The ticket moves off the image at larger text sizes. A horizontally scrollable category strip accommodates longer translations. Keyboard, haptic preference and reduced-motion paths remain in the existing controls.
- Corrected the English option in the [French](big-fr.png), [Simplified Chinese](big-language.png) and [Traditional Chinese](big-hant.png) language pickers. Verified these labels on the larger simulator and restored English. No supplier, booking, account or navigation contracts changed.

## Evidence

The left image in each native pair is the original. The right image shows the revision. The collection and fare comparisons use nearby scroll positions to show the same content. The devices ran a separate review installation on iOS 18 with the local API on port 4386 and synthetic fares. The SE used a guest with a saved place, while the larger simulator used a separate guest. Each native pair uses the same simulator and guest.

| Surface | Observed behavior |
| --- | --- |
| iPhone SE, 375 × 667 | [Search](se-search.png) and [saved places](se-saved.png) remain accessible deep in the feed. [Selecting Whistler](se-whistler.png) expands its preview and collapses Vancouver. [The fare preview](se-preview.png) retains the selected flight, date, test notice and search action. |
| iPhone 16 Pro Max, 440 × 956 | [Coast](big-coast.png) changes the selection to coastal places. [Surprise me](big-surprise.png) draws from the current results. [The filter sheet](big-filters.png) retains the route, budget, region and travel mood options. [Simplified Chinese](big-chinese.png) displays the same layout with localized names. |
| Flutter layout tests | English, French, Spanish, Simplified Chinese and Traditional Chinese were each exercised at 320 × 568 and 412 × 915 with 200% text, 375 × 667 with standard text, 440 × 956 at 130%, and 844 × 390 in landscape. Controlled renders include [tablet](compact/after-root-820-en.png) and [French at 200%](compact/after-root-320-fr.png). These use a smaller deterministic guide and exclude the native tab bar. |

## Verification

[Changed files](files.md) · [Analysis](analysis.txt) · [Test log](flutter.txt)

All 926 selected tests passed without tap warnings. Static analysis of the Flutter library and scoped tests reported no issues. Both simulator builds succeeded. The selected suite covers guide filtering, saved state, changing the featured destination, randomized recommendations, price previews, haptic preferences, navigation to search, date changes and the booking regressions listed in the log. The shell, API setup and previous rendering measurements are documented in the [prior review](../loading-review/README.md).

Reproduce from the mobile directory using the repository SDK and dependencies.

```sh
flutter analyze --no-pub lib test/{explore_edition_test,explore_library_test,explore_review}.dart
flutter test --no-pub -r expanded --concurrency=3 test/{mobile_refresh_test,inbox_swipe_test,tour_test,organizer_test,loading_geometry_test,loading_review,refresh_review,explore_review,place_sheet_review,place_sheet_test,explore*_test,guide*_test}.dart test/features/{home_interactions,reference_home,home_inbox}_test.dart test/features/home/home_browse_test.dart test/features/account test/profile_flow_test.dart test/auth_flow_test.dart test/core/language_test.dart test/features/trips/ test/features/{hotels,cars,flights,checkout} test/features/platform_discovery_test.dart test/ui/components_test.dart test/traveler_session_test.dart
```

Physical-device haptics, screen reader quality and frame pacing remain unverified. No live purchase, production deployment or changes to the underlying catalog were made.
