# Home scroll layers

Guest, December 13, 2026, 23:30 Toronto, default text, iPhone 17 Pro simulator, iOS 26.5 and local DJL provider sandbox. Build e6db530bcfd7a7c3 with the final sky fade hot reloaded from travel_home.dart (SHA-256 prefix bf790e086e).

Open [Home](screenshots/ios/home-background/start.png) and swipe up on planning. The [scrolled page](screenshots/ios/home-background/scrolled.png) shows the cards over the waterfront. The logo, greeting and controls left the viewport, the status area stayed blue, and the bottom bar remained visible. Pass. The widget test checks the exact displacement of the bell and search card against the unchanged scene bounds. Native Android was not exercised.

From apps/mobile run `flutter analyze --no-pub` and `flutter test --no-pub test/features/{home_interactions_test,reference_home_test,app_shell_test}.dart`.

## Opaque scrolled view

Build 9bc60a4bba45b645, guest preview on iPhone 17 Pro simulator, iOS 26.5, English, December 13 2026 at 23:35 Toronto, DJL test API. Open [Home](screenshots/ios/home-background/default.png) and swipe up to [flight fares and weekend drives](screenshots/ios/home-background/opaque.png). The skyline is visible at the top and fully hidden behind the scrolled content. The blue status area stays visible. Pass. Flutter analysis and six Home tests passed, including transparency at zero, halfway through the fade, fully scrolled and back at zero.

## Status area correction

Build 4eb184376a68fac7, guest, iPhone 17 Pro simulator iOS 26.5, DJL test API, 2026-12-13 23:51 Toronto. Scroll down to fares. The [status area](screenshots/ios/home-background/clean-edge.png) matches the solid page and the blue overlay is gone. Passed six Home tests and Flutter analysis.
