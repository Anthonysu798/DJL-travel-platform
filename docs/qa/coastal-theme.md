# Coastal theme review

Review scope covers the shared visual roles and the affected rendered UI states. The browser checks used the local mock stack, with traveler web at `127.0.0.1:3000` and staff at `localhost:3001`. Native evidence comes from the themed Flutter candidates running on the separate iOS 27 simulator and Android API 36 emulator-5582. The Android device capture uses 160% text.

## Traveler web

Brave showed the dark harbor hero with seafoam emphasis and a mint selection. Clicking Flights moved the pressed state and the flight form rendered. Keyboard navigation to a search control applied the shared 2 px teal outline. At a measured 390 CSS px the hotel results fit without horizontal overflow, and prices used `#125F59` on the paper background. A fresh mock quote showed disabled Pay before acceptance. Visiting the sold-out Caye House fixture produced the visible and focused terracotta-on-rose error. The console had no application errors or warnings during these checks. [Home and focus](screenshots/mobile_web/coastal-theme/home-keyboard-390.png), [hotel results](screenshots/mobile_web/coastal-theme/hotel-results-390.png), [checkout](screenshots/mobile_web/coastal-theme/checkout-390.png).

## Staff web

The sign-in and signed-out denial routes rendered on the final icon-inclusive build, web `9207fe3ecd5fbd88` and staff `7ddaaae0bc111d0b`. Brave reported the shared harbor and soft-white header colors. Tab to the wordmark showed the seafoam outline against harbor. The generic denied route used the same alert colors as traveler checkout. Browser zoom produced 433 CSS px for the direct narrow staff check and the page fit. The isolated specialist Chromium captures at 390, 768 and 1440 CSS px provided visual confirmation of the signed-in role locations, current-module mint fill and underline, selected action treatment, positive badge, seafoam header focus and alerts. [Workspace and header focus](screenshots/staff_web/coastal-theme/staff-workspace-1440.png), [390 px case and selected action](screenshots/staff_web/coastal-theme/staff-masked-case-390.png), [record denial](screenshots/staff_web/coastal-theme-regression/refund-denied.png).

## Native apps

The genuine hotel-search PNGs from both devices used exact matching palette samples: paper `#F6F8F5`, primary teal `#125F59`, and selected tint `#D9ECE6`. At 160% in Android, the dates stacked vertically and the inputs, primary action, and navigation labels remained readable and within the device. [iOS hotel search](screenshots/ios/coastal-theme/hotel-search.png), [Android hotel search](screenshots/android/coastal-theme/hotel-search.png).

The first Android date-picker capture exposed a 4.00:1 active month-header color against white. Flutter defaulted to a 60% on-surface tint for this control. The mobile owner applied the shared secondary foreground. In the corrected emulator frame at 09:59, the rendered label was exactly `#475F5A` on white, yielding 6.88:1. The corresponding iOS frame confirmed the sheet's white surface extends behind the bottom safe area. [Android picker](screenshots/android/coastal-theme/date-picker.png), [iOS picker](screenshots/ios/coastal-theme/date-picker.png).

Live flight inspection also found that Flutter resolved active chip labels to white on a light background. The corrected builds show readable dark labels on both platforms. The reviewer independently sampled both final PNGs: the route board is harbor `#123C39` with a seafoam icon, the selected chip is mint `#D9ECE6`, and the unselected chip is white. In Device Hub, tapping Round trip selected it and returned a visible Return field. The native airport input showed the teal focus border and caret. The iOS device was returned to One way. [Final iOS flight search](screenshots/ios/coastal-theme/flight-search.png), [final Android flight search](screenshots/android/coastal-theme/flight-search.png).

`flutter test --no-pub test/coastal_theme_test.dart` passed all three targeted tests. This covers rendered ChoiceChip and FilterChip labels, disabled and pressed button roles, picker roles and focus contrast. The live checkout alert, disabled Pay and status regression samples for this theme pass came from browser and staff. Native themed live inspection covered search, picker, selection, and input focus. [Flutter palette tests](../../apps/mobile/test/coastal_theme_test.dart).

## Shared contrast

`python3 packages/design-tokens/verify.py` passed generated CSS and Dart synchronization and the UI contrast assertions. Representative active pairs were 7.48:1 for white on teal, 7.81:1 for selected mint text, 7.97:1 for seafoam focus against harbor, 6.35:1 for alert text against rose, and 5.90:1 for muted disabled labels. The input boundaries were 3.69:1 against white and 3.45:1 against paper. Statuses and selections also carried a visible label or semantic selected state.

[Native build checks, six device captures and package hashes](mobile-coastal.md). The disposable clean-stack check also passed traveler checkout, staff approval, cold restart and local reset.
