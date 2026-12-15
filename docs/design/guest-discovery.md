# Native guest discovery

This revision covers the Flutter My Trips, Account and flight results screens. It preserves the three-tab shell, the sign-in sheet, checkout, the existing light-only theme, Geist typography, Hugeicons, Ink, Lemon, and the 44 pt or 48 dp platform touch targets. The starting screens put the same sign-in block on both tabs and offered only one way out of an empty flight search. The redesign shifts visual emphasis to travel imagery and actions that work before signing in.

The design settings are 7 for visual variety, 4 for motion and 4 for density on the requested ten-point scales. Discovery has space for photography. Results keep the route editor, filters, amount and travel times together. Motion follows tab selection, press state and date selection. The illustrations settle over 320 ms and DjlMotion disables transitions under reduced motion.

## Guest entry and personal tools

| Before | After |
|---|---|
| Two signed-out screens shared a single generic invitation. | `ui/travel_welcome.dart` gives My Trips a suitcase illustration and Account a passport. `ui/notices.dart` keeps the checkout invitation independent. |
| Small sign-in pill and text link. | Sign in and Create account share a row and stack for narrow widths and larger type. Both preserve the app's button semantics, focus rules and press feedback. |
| No suggestions when hotel inventory was disabled. | In the provider sandbox, the horizontal destination list in My Trips opens a one-way flight search in Explore. The hotel board remains in mock mode. Destination imagery makes no claim about fare availability. |
| Account tools were nested in separate raised panels. | Flat rows group help and local search history. Travelers can inspect and remove individual searches. Saved details and sign-out remain authenticated. |
| The account name and local environment had little context. | The signed-in name appears on a Lemon profile surface. The environment row explains that the demo creates no real charges or reservations. |
| A separate gray strip was visible behind the status bar. | The shell uses Paper above guest My Trips and Account to match their page backgrounds. |

## Flight comparison and recovery

| Before | After |
|---|---|
| The title repeated two airport codes. | A destination photograph and city title sit above the accessible route heading. The fallback shows an airplane wing. |
| Supplier cabin codes and app labels were matched literally. | The controller normalizes case, spaces and underscores. Distinct fare families stay distinct, and fare cards display human-readable cabin names. |
| Empty results only opened the search editor. | Nearby dates search the same itinerary. Restricted results offer Clear filters, retaining the price sort. Invalid departures and dates that would force a return change are excluded. Change search still opens the full editor. |
| The chip stability test could tap outside its viewport. | The test brings Lowest total into view, asserts that it is selected, then checks the row and count stayed in place. |

## Research and rights

The existing mobile research records the [Booking.com empty trips screen](https://mobbin.com/screens/7a000076-59f5-4208-905d-46f897338966), [Navan personal information flow](https://mobbin.com/flows/fc52b7b3-f29d-485f-8487-f9a4c8a0075e) and [Skyscanner sorting flow](https://mobbin.com/flows/b86cff27-87db-4b9e-9f55-23241d079e3d). This pass used those prior observations and the supplied screenshots. No new Mobbin search was available. No reference artwork was copied.

The two original generated illustrations are bundled as `assets/images/home/bag.webp` and `passport.webp`. The six full-size destination photographs and wing photograph are unchanged copies from the traveler's existing [licensed web photography](licenses/photo-credits.md). Screenshots in the [run record](../qa/guest-discovery.md) come from the running Flutter app.
