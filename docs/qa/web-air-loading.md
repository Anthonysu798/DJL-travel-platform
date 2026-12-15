# Flight loading states

Build web-dev-baa665a05e92 ran on December 13, 2026 using the Toronto clock, guest traveler web and Duffel test data. Implementation self-check.

The live Toronto to London request for January 17, 2027 showed a pending layout and then 20 fares. Changing a nearby date on a Vancouver search replaced the previous results. The discovery page showed available routes without an itinerary placeholder.

A test-only local relay held the second HTML segment for measurement. The app adds no timer. At 1214 CSS pixels wide, the first fare began at the same vertical position before and after resolution. Both states measured 240 pixels high for one way and 359 pixels for the January 25 return. Long policies and multi-stop offers can change the final content height. Checked the loading state from 320 through 1440 CSS pixels, including reduced motion.

With tile requests blocked, 20 fares still arrived, the map showed the unavailable state and fare details opened. A same-airport request replaced the loading UI with an error. Tests covered empty results, clearing filters, retryable and non-retryable errors, invalid codes, inactive placeholders and both itinerary directions. The full traveler suite passed 685 tests before the final CSS-only transition adjustment. TypeScript and token checks passed. The layout checks were repeated after the adjustment.

[Desktop](screenshots/traveler_web/web-air-loading/one-way.png) · [Loaded](screenshots/traveler_web/web-air-loading/settled.png) · [Phone](screenshots/traveler_web/web-air-loading/one-way390.png) · [Return on phone](screenshots/traveler_web/web-air-loading/round-trip390.png)
