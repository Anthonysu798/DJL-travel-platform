# Interactive Home verification

Build a6636fc5f2259383, debug kernel SHA-256 prefix. Guest preview on iPhone 17 Pro, iOS 26.5, English, default text, system clock 2026-12-13 at 22:46–22:48 Toronto. Local DJL test API with Duffel sandbox. The recent searches are test searches. No payments or reservations were made.

| Journey | Expected and observed |
|---|---|
| Home avatar | The [Profile tab](screenshots/ios/dynamic-home/profile.png) opened on tap. |
| Planning | See all displayed [recent flight searches and stay ideas](screenshots/ios/dynamic-home/planning.png). |
| Destinations | See all opened a [draggable sheet with saved filtering](screenshots/ios/dynamic-home/destinations.png). Save, filter and apply were also exercised in widget tests. |
| Pull to refresh | The Home gesture updated the shared API fares. Six route changes appeared in the [inbox](screenshots/ios/dynamic-home/inbox.png). |
| Notification | Tap the YVR–YYC row. A [fresh search](screenshots/ios/dynamic-home/route.png) returned 20 fares. As expected, prices can change between requests. Back showed [five unread and the new route](screenshots/ios/dynamic-home/final.png). |
| Discovery | Scroll below the fold. The [carousel and weekend choices](screenshots/ios/dynamic-home/discover.png) appeared. Selecting the Calgary drive filled the correct rental counter and dates on the development build. |

The first booking regression exposed a scroll controller shared briefly across sign-in. The revised parallax follows the nearest scroll position. The repeated suite passed. Flutter analysis was clean. There were 73 passing tests in the standard run and two profile-specific skips. The supplier run passed 12 tests including those two checks. The two configurations overlap. Signed-in notification behavior was tested with synthetic fixtures. Native Android, physical haptic feel and production inventory remain unverified.

From apps/mobile run

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=3 test/features/{home_inbox_test,home_interactions_test,reference_home_test,app_shell_test,booking_journey_test,supplier_search_test,home/home_browse_test,home/explore_page_test}.dart
flutter test --no-pub --dart-define=DJL_PROVIDER_SANDBOX=true test/features/{home_inbox_test,home_interactions_test,reference_home_test,supplier_search_test}.dart
flutter run --no-pub -d "iPhone 17 Pro" --dart-define=DJL_PROVIDER_SANDBOX=true --dart-define=DJL_TRAVELER_NAME=Toni
```

## Continue planning spacing

Build 4eb184376a68fac7 with travel_home.dart hot reload 22baa5ee156f, 2026-12-13 at 23:56 Toronto. Guest preview on iPhone 17 Pro, iOS 26.5, default English, test API and recent flight searches. Open Home with Flights selected. The [two cards](screenshots/ios/continue-planning/section.png) have increased internal padding, a wider gutter and separated captions. On the [full screen](screenshots/ios/continue-planning/home.png), swipe to see the destination labels below. Flutter analysis and six tests in home_interactions_test.dart and reference_home_test.dart passed.

### Larger cards

Build 4eb184376a68fac7+69980144fe39, December 13 2026 at 23:58 Toronto, iPhone 17 Pro simulator, guest with DJL sandbox recent flights. Open Home. [Larger cards](screenshots/ios/continue-planning/larger-home.png) show two routes with more space. Destination photos now require scrolling. Six Home tests and analysis passed.
