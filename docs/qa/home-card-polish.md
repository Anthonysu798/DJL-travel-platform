# Home cards and interactions

Guest, English, iPhone 17 Pro simulator iOS 26.5, local clock 2026-12-14 at 00:08–00:18 Toronto. Connected DJL test API, no checkout. Build aa808cf7994eb8b1, debug kernel prefix. Planning filters were exercised on the preceding hot restart of the same source.

- Open [Home](screenshots/ios/home-card-polish/home.png) and tap Continue planning, See all. The [complete list](screenshots/ios/home-card-polish/filter.png) fits the rows. Hotels narrows it to [two stays](screenshots/ios/home-card-polish/filtered.png). Choosing Québec City [restores February 6–9](screenshots/ios/home-card-polish/restore.png).
- [Toronto remained saved](screenshots/ios/home-card-polish/rail3.png) after the rebuild. Tap Banff and the heart counter. Both [saved destinations](screenshots/ios/home-card-polish/liked.png) show red hearts with no modal. Remove the test favorite, return to All and swipe left. The [last two cities](screenshots/ios/home-card-polish/last.png) appear and the original count is one.
- Select [December 25–27](screenshots/ios/home-card-polish/date.png), then Vancouver to Whistler. Cars [restores YVR and the selected dates](screenshots/ios/home-card-polish/drive-final.png).
- Flutter analysis passed. All 48 selected standard tests and 13 sandbox configuration tests passed. The two configurations overlap. Physical haptics and native Android remain unverified.

From apps/mobile run

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=3 test/features/{home_interactions_test,home_inbox_test,reference_home_test,app_shell_test,booking_journey_test}.dart
flutter test --no-pub --dart-define=DJL_PROVIDER_SANDBOX=true test/features/{reference_home_test,home_interactions_test,supplier_search_test}.dart
```
