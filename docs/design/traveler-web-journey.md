# Traveler website redesign

The brief covered flight discovery and results, accommodation search, car rental, My trips, login, registration, navigation and the footer. The original form treated an airport, a pair of dates and a two-letter country code as equivalent inputs. Trip history repeated each reservation in full. The revised layout puts route, dates, status and total first. Policy, confirmation and cost detail remain available without a separate search.

## Identity and assets

The folded flight path in the DJL monogram also serves as the site icon. The website uses Geist, Hugeicons, deep green ink and the existing Lemon accent. New imagery for the cove, airliner, mountain drive and illustrative vehicle categories was generated for this project. These images identify the type of search, not a promise of a particular rental model. The suitcase art is shared with the native app. The [existing photo credits](licenses/photo-credits.md) cover the destination photography.

The [Aceternity UI World Map](https://ui.aceternity.com/components/world-map) component was adapted from the [component registry](https://ui.aceternity.com/registry/world-map.json). The background was precomputed using dotted-map 3.1.0 with a diagonal grid at height 90. The coordinates in `airport-points.json` are the result of projecting the API's airport coordinates with the same grid. See the [dotted-map license](../../apps/web/public/images/journey/dotted-map-LICENSE.txt). The curved lines are schematic, not flight tracks. The shared animation uses GSAP for image and content entrances, Motion for the map and tabs, and reduced-motion alternatives. Existing shadcn form, menu and button components remain in use.

The project's [previous web research](marketplace-redesign.md) includes [KAYAK search](https://mobbin.com/screens/89307915-8f3b-4ab1-b6ee-4ee01298ced9), [Mindtrip flight results](https://mobbin.com/screens/8f31c0ed-f92d-42d2-ab42-299700ace18c) and [Perk hotel prices](https://mobbin.com/screens/ba4331ed-3c86-4c7b-bd19-7153a30b5b8b). This pass used those records and the supplied browser comments. The Mobbin connector was unavailable for a fresh search.

## Booking experience

| Before | After |
|---|---|
| Home and search pages used unrelated layouts. | Consistent photo headers and a shared, responsive search area. The navigation uses product icons and a moving active state. The footer groups routes, booking actions and support. |
| Airport inputs relied on native suggestions. | Search by name or code, choose with arrows and Enter, or swap airports. The results include nearby departure dates and shortcuts for price and duration. |
| Car rentals used a grid of five controls. | Date range selection and driver settings share a concise search row. Airport shortcuts retain the current criteria. Rates can be sorted and filtered to reservable inventory. |
| The signed-out trip page had an empty outlined panel. | An illustrated invitation shows how to sign in or create an account. Login and registration use a destination photograph that follows the active tab. |
| Every reservation displayed all text at once. | Active and historical trips can be separated. Rental summaries include category art and duration. Expand itinerary and costs for the pickup timeline and itemized totals. Only matched sums in the quote currency produce a chart. |
| Canceled reservations still prompted payment at the counter. | Canceled reservations show the original price and no online payment. Cancellation requires the existing free-cancellation capability and explicit confirmation. |
