# Mobile research r3: flights and car rentals

Cluster: flight search, airport picker, trip type, dates, passengers and cabin, flight results, fare detail; car search, counter picker, pick-up and drop-off dates and times, driver age, one-way return, car results, vehicle detail.

Researcher role, 2026-12-09. Input for the Flutter traveler app redesign (`apps/mobile`, iOS and Android). The brand world stays "Lemon Light on Misty Water" from [DESIGN.md](../../../DESIGN.md): Ink, Lemon for selected or next only, paper, Geist only, Hugeicons stroke rounded, no lemon text, no uppercase kickers, no icon tiles on feature cards, no invented ratings, reviews, counts or claims.

Mobbin references are for flows and interaction patterns only. All DJL layout, copy and artwork are original. Mobbin images are not copied into the repo.

## How the research was done

- Mobbin MCP worked. Every reference below was opened as a preview image before it was cited.
- **Android:** the Mobbin tools only offer the `ios` and `web` platforms, so every reference here is an iOS capture. Android decisions translate each iOS pattern into its Material 3 equivalent (segmented button, modal bottom sheet with drag handle, full-screen dialog search, predictive Back, shared-axis and container-transform motion) using `impeccable` `android.md` and `adapt.native.md`. No Android-native capture is cited.
- `search_sections` (web marketing sections) was run once for the car search block. It returned restaurant and generic travel heroes with no native interaction value, so nothing from it is cited.
- Current DJL screens were read from code (`apps/mobile/lib/features/{flights,cars}`, `shared/widgets`) and from the device captures in `artifacts/local/native-evidence/wave2ij/{ios,android}/`.
- Data truth was read from `packages/contracts/openapi.json` (v1.2.2) and `services/api/src/integrations/travel/kinds/flight.mjs`.

### Searches run

| Tool | Platform | Query |
|---|---|---|
| search_flows | ios | searching and booking a flight in a travel app |
| search_flows | ios | booking a rental car (pages 1 and 2) |
| search_flows | ios | choosing a fare type for a selected flight |
| search_flows | ios | filtering and sorting flight search results |
| search_screens | ios | flight app airport search with suggestions list |
| search_screens | ios | flight search results list with filter chips |
| search_screens | ios | flight booking passengers and cabin class selector in a bottom sheet |
| search_screens | ios | flight booking calendar for selecting departure and return dates |
| search_screens | ios | flight itinerary details with layover timeline and baggage info |
| search_screens | ios | travel app flight search with no results |
| search_screens | ios | flight search results loading |
| search_screens | ios | flight search form with an inline error message |
| search_screens | ios | car rental pick-up and drop-off date and time picker |
| search_screens | ios | car rental search results list |
| search_screens | ios | rental car details with what's included and deposit information |
| search_screens | ios | car rental pick-up location search |
| search_screens | ios | car rental driver age selection |
| search_sections | web | car rental search section (nothing relevant; not cited) |

Apps studied (21): American Airlines, Agoda, Booking.com, CLEAR, Expedia, Fly Delta, Klook, Natural AI, Navan, Qantas, Scoot, Shopee, Singapore Airlines, Skyscanner, Trip.com, Turo, Uber, plus BlaBlaCar, Polarsteps, Viator and Vrbo, which are outside flights and cars and are cited for their structure only.

## What the API gives us (product truth for this cluster)

Only these fields may appear. Anything a reference shows that is not in this list is marked "avoid" below.

**Flight offer** (`Offer` plus `details`): `title` (carrier display), `subtitle` ("Toronto · Belize City"), `currency`, `totalMinor` (trip total), `baseMinor`, `taxMinor`, `unitMinor`, `terms`, `capabilities`; `details.carrier`, `details.cabin` (fare name: Economy Light, Economy, Premium Economy, Business), `details.baggage` ("Cabin bag only" or "Cabin bag and one checked bag"), `details.passengers`, `details.startDate`, `details.endDate` (round trip), `details.durationMinutes`, `details.cancellation` (tier free, fee or none, `feeMinor`, `deadlineAt`), and `details.segments[]` with `origin`, `destination`, `originLabel`, `destinationLabel`, `departureLocal`, `arrivalLocal`, `departureTimeZone`, `arrivalTimeZone`, `dayOffset`, `durationMinutes`, `stops`, `layover`, `layoverMinutes`.
Search parameters: origin, destination, startDate, endDate, guests (1 to 9), cabin, stops, `refundable=true` (free or fee tiers), sort (recommended, price, price_desc, rating, duration).
**Not in the contract:** flight numbers, aircraft, terminals, seat maps, amenities, on-time data, airline logos, price calendars, per-day fares, children or infants, scarcity ("2 left"), fare-family comparison data.

**Car offer** (`CarDetails`): pick-up and drop-off codes, labels, local wall times and zones, `rentalDays`, `vehicleClass` (economy, compact, midsize, fullsize, suv, premium, minivan), `vehicleName` ("Kia Rio or similar"), seats, bags, doors, transmission, `fuelPolicy` (full to full), `airConditioning`, mileage (unlimited or limited, `includedKm`, `extraKmMinor`), `counter` (in terminal or shuttle), `supplier` (display name), `driverAgeBand`, `depositMinor` and `depositCurrency` (held at the counter, never charged online), `youngDriverFeeMinor`, `oneWayFeeMinor`, base, fee and tax, `pickupInstructions`, `lateCancellationFeeMinor`, `cancellationDeadline` and zone, `cancellation` tier (free, late, none), and `refundable`.
Search parameters: pickup, dropoff (same country), pickupDate and time, dropoffDate and time (07:00 to 23:00, 1 to 30 started days), driverAge band, vehicleClass, transmission, supplier, seats, `refundable=true` (free tier only), sort (recommended, price, price_desc).
**Not in the contract:** vehicle photos, supplier logos, ratings or reviews, maps or distances, insurance packages, extras, "instant confirmation".

## Current DJL screens in scope

| DJL screen | Code | Device captures |
|---|---|---|
| Flight search and results (one scroll) | `features/flights/presentation/pages/flights_page.dart` | `android/flights-filter-updating-normal/01-…png`, `android/flights-filter-timeout-retry/06-…png` |
| Airport picker | `features/flights/presentation/pages/airport_picker_page.dart` | none |
| Fare detail | `shared/widgets/offer_details.dart`, `features/flights/presentation/widgets/flight_kind_view.dart` | none |
| Car search and results (one scroll) | `features/cars/presentation/pages/cars_page.dart` | `ios/car-book-cancel-refund/01-…png`, `02-…png`; `android/car-book-cancel-refund/02-…png`; `android/cars-filter-timeout-retry/05-…png` |
| Counter picker | `features/cars/presentation/pages/counter_picker_page.dart` | none |
| Vehicle detail | `features/cars/presentation/widgets/car_kind_view.dart` | `ios/car-book-cancel-refund/03-…png`, `04-…png` |

### Why they read as generic

1. **Search and results share one long scroll under the Explore mode tabs.** The first flight card starts about 1,300 px down on Android, below the whole form, and the filter chips scroll away with it. No travel app in the references does this. They push a results screen with a compact summary of the search on top.
2. **Stock Material form controls everywhere.** Outlined text fields with floating labels ("Passengers", "Cabin / fare", "Pick-up time", "Vehicle class", "Rental company", "Seats", "Sort by"), dropdown carets and 1 px grey outlines are the most recognisable default-Flutter look. On the car results there are four dropdowns, three choice chips and a filter chip before the first car.
3. **No typographic hierarchy for the data people scan.** Times are buried inside sentences ("Depart Sat, Jan 9, 2027 · 22:30"). The airline name is the biggest text on the card, the duration is missing from the card, and stops are a sentence. The price is body-weight text ("USD 438.50 trip total"). In every strong reference the departure and arrival times are the largest elements on the card, and duration and stops sit on a route line between them.
4. **Every card is the same outlined box.** Flight, car and notice cards all use one outlined container with uniform padding. Each car card has a generic car glyph as an icon tile beside the title.
5. **Detail pages are label and value tables ported from the web.** On the vehicle detail, right-aligned values wrap over four lines ("Toronto Pearson Airport (YYZ) / Fri, Jan 8, 2027 · 10:00 / (Toronto time)"). The black "Economy" panel with a lemon car icon is an icon tile used as decoration and breaks the One Lemon Rule.
6. **Repetition and verbosity.** "Local time at Toronto Pearson Airport (Toronto time). Counters open 07:00–23:00." is printed under both date and time pairs. Every date carries its year. The driver age paragraph sits fully open on the form.
7. **Errors are a full-width pink slab with a loose "Retry" text link**, with no button shape. On cars it sits above four dropdowns, far from the "Free cancellation only" chip it belongs to.
8. **No loading identity.** A first search shows a bare LinearProgressIndicator. There are no skeletons shaped like results, and the route the traveler typed is not echoed back.
9. **Shell chrome is the default.** There is a centred "DJL Travel" title with a "Local demo" text action, outlined rectangular mode tabs (not the DESIGN.md pills), and a stock three-tab NavigationBar with a lemon indicator.

## Patterns that recur in the best references

| ID | Pattern | Seen in |
|---|---|---|
| P1 | Search is its own focused screen. Results are pushed, with a tappable summary header ("YYZ → BZE · Sat, Jan 9 · 1 passenger") that returns to the kept form. | American Airlines, Agoda, Booking.com, Trip.com, Klook, Shopee |
| P2 | Large airport codes with the city beneath, and a round swap button between From and To. | Fly Delta, American Airlines, Agoda, Natural AI |
| P3 | Trip type is a two-option segmented control at the top of the search card, never a dropdown. | American Airlines, Fly Delta, Agoda, Skyscanner |
| P4 | Passengers and cabin are one summary row ("1 passenger · Economy") that opens a sheet with a stepper and a single-select list, and a sheet title that reflects the choice. | Agoda, Booking.com, Skyscanner, Singapore Airlines |
| P5 | One calendar sheet for the whole range. A header shows which end you are setting, Ink end-points and a tinted band mark the range, and a pinned confirm. One-way offers "Add return". | Navan, Skyscanner, Agoda, Singapore Airlines, Turo |
| P6 | Car times are picked as horizontal 30-minute slot rails under the range calendar, not wheels or sliders. | Turo |
| P7 | Itinerary row: big departure and arrival times, small codes under them, and duration plus stops on a route line between. Round-trip cards stack both legs. Next-day arrival is marked on the arrival time. | Skyscanner, Booking.com, Agoda, Shopee, Singapore Airlines, Scoot |
| P8 | One horizontal chip row above results for quick filters and sort. Multi-option filters go in a sheet with Clear and an Apply that states the outcome. | Expedia, Skyscanner, Klook, Trip.com, Booking.com |
| P9 | First-search loading keeps the summary header and shows skeletons shaped like result cards. | Skyscanner, Vrbo |
| P10 | Detail is a vertical stop timeline (time, place, duration between, layover callouts). | Trip.com, Agoda, BlaBlaCar, Booking.com car confirmation |
| P11 | The detail page has a sticky bottom bar with the total and one primary action. | Booking.com, Trip.com, Klook, Turo |
| P12 | Rental terms are a checklist, with included and not-included items in one list. | Viator, Turo, Booking.com, Trip.com |
| P13 | "or similar" is set lighter than the model name, and the vehicle class is a small label above it. | Booking.com, Klook, Trip.com, Navan |
| P14 | Driver age is a compact row or chip that opens a picker. It is not a paragraph on the form. | Booking.com, Uber, Trip.com, Klook |
| P15 | Location lists are code first and fully listed before the traveler types, with the matched text in bold. | CLEAR, Agoda, Skyscanner, Trip.com |
| P16 | Fare families are compared only for one and the same flight (horizontal cards or rows, with fare conditions in plain rows). | Singapore Airlines, Fly Delta, American Airlines, Navan |

## Citation table

All platforms are iOS (Mobbin has no Android). "Structure only" marks a product outside flights and cars.

| # | App | Flow / screen | Link | Observed | Decision for DJL |
|---|---|---|---|---|---|
| 1 | American Airlines | Searching a flight (flow, 10 screens) | [flow](https://mobbin.com/flows/c3e5d399-71f0-40d6-8c47-a891f9f9e8c3) | Segmented Round trip / One way / Multi city. From and To with a swap. Tapping Depart raises a calendar sheet with Cancel and Done. Search pushes a results screen titled "SFO - LAX" with a Sort action, a date strip with prices, and cards with time → time, duration, Nonstop and price on the right. | **Adopt** the two-option segmented control (no multi city: the contract has none) and the push to a results screen with a summary header. **Avoid** the price date strip (no per-day fare data) and "mm/dd/yyyy" placeholders. |
| 2 | Agoda | Searching flights (flow, 12 screens) | [flow](https://mobbin.com/flows/e46417f7-0fe0-49e8-9e5b-830834ee3904) | Filled grey rows with leading icons and a vertical swap button. The calendar is full screen with a "Departure Jun 18 / + Add return" footer and Continue. The passengers sheet uses cabin chips and steppers, and its title shows the choice. Results have a search pill header, Filters / Sort / Direct only, and cards that expand inline to a timeline with Select. | **Adopt** "Add return" in the one-way calendar (it switches the trip to round trip) and the live sheet title. **Avoid** strike-through prices, colour-coded price calendars, and children and infants (the contract has adults only). |
| 3 | Navan | Searching flights, personal (flow, 23 screens) | [flow](https://mobbin.com/flows/3481bbb3-76d6-4536-a310-9151e3eb69cf) | Roundtrip is a dropdown, and airports are full names truncated mid-word. While searching, a modal draws an SFO → JFK arc. Results have Sort / Fares / Airlines / Stops chips and fare rows with cabin photos and "See 3 more fares". | **Adopt** the route arc idea as DJL's own route line drawn inline over the results area, not a blocking modal. **Avoid** the trip-type dropdown (it hides the state), truncated airport names and cabin photography. |
| 4 | Qantas | Book (flow) | [flow](https://mobbin.com/flows/dd8e3138-5d31-4b05-b085-2c2742151ed0) | The Book tab has a horizontal category chip row (Flights, Hotels, Transport, Insurance) and one large "Search car hire / Enter a pick-up location" pill that opens the real form. | **Adopt** a single search entry pill per product on Explore that opens the focused search screen. **Avoid** marketing cards between entry and task. |
| 5 | Shopee | Searching flights (flow) | [flow](https://mobbin.com/flows/fb471e56-236a-4338-9408-39ef81fb621a) | Result rows put large times on both sides of "1h 25m / Direct", with codes in grey capsules. A top note says "Time shown in airport's local time". Sort / Filter / Direct Only sit in a bottom toolbar. | **Adopt** one quiet note that times are local to each airport. **Avoid** the bottom toolbar (it collides with the filter row and focus rules) and orange per-pax prices. |
| 6 | American Airlines | Flight details / Choose class (flow) | [flow](https://mobbin.com/flows/c07b9719-4573-41ce-969c-73d8c74f8225) | One itinerary summary, then fare families as rows with a one-line benefit and price, expandable. A "View details" sheet lists meals and booking codes per fare. | **Adopt** fare rows only when several offers share the exact same flight (P16, open issue). **Avoid** on-time statistics, amenities and booking codes (no data). |
| 7 | Singapore Airlines | Compare fare types (flow) | [flow](https://mobbin.com/flows/fed4f2c1-22a3-4db3-9690-b226e431108f) | Horizontal fare cards with the selected one filled. Below them, "Fare Conditions" as plain icon rows: Baggage 25 kg, Cancellation Not Allowed, Booking change SGD 70. | **Adopt** plain fare-condition rows on the fare detail, limited to what we have: cabin, baggage, passengers, and the server's cancellation tier. **Avoid** uppercase fare names and miles rows. |
| 8 | Fly Delta | Searching flights (flow, 19 screens) | [flow](https://mobbin.com/flows/0e3f78ec-3eb2-4912-ae0a-751a454826ff) | Very large "NYC ⇄ SFO" codes with the city under each. Search toggles include "Refundable Only". Results have cabin tabs, a fare-family card carousel, a "Nonstop" tag and coloured cabin price bands. | **Adopt** the big codes with a swap. **Keep** "Refundable only" as a results chip (it is a server re-search that must keep results; PM decisions 25 and 30), not a form toggle. **Avoid** coloured cabin bands, "Most Popular" and "4 left at this price". |
| 9 | Natural AI | Choosing a flight (flow, 14 screens) | [flow](https://mobbin.com/flows/8a707090-759b-4e25-a7b4-d383687e3510) | Segment blocks with large codes and times. A "Layover 59m" separator sits between blocks. A floating "Place Order ($156.62)" pill, and glassy gradients. | **Adopt** the layover separator between segment blocks. **Avoid** the floating pill over content (use a sticky bottom bar) and glass and gradient styling. |
| 10 | Expedia | Filtering and sorting flight search (flow) | [flow](https://mobbin.com/flows/a9f9759e-fd4d-4fc9-8e3a-f30bf3b3d253) | A chip row (filter icon with count, Stops, Airlines, Departure time) above results. A full "Sort & Filter" sheet with Clear and Done. After applying, the chip reads "Stops (1)" and the icon "(3)". | **Adopt** a count on the chip that opens the car filter sheet. **Avoid** price-tracking modules and ads above results. |
| 11 | Skyscanner | Sorting flights (flow) | [flow](https://mobbin.com/flows/b86cff27-87db-4b9e-9f55-23241d079e3d) | Sort is a short sheet list with a check on the current choice. The filter sheet's primary reads "Show 10 of 10". | **Adopt** sort as a check-row sheet for cars (Recommended, Lowest price, Highest price). "Show N cars" only for client-side car filters, where the count is real. |
| 12 | Singapore Airlines | Sorting search results (flow) | [flow](https://mobbin.com/flows/846d5ccc-1e32-40ee-9843-55573c37d24b) | Sort opens an iOS wheel picker over the list. | **Avoid** wheels for three or four options. |
| 13 | Booking.com | Booking a car (flow, 13 screens) | [flow](https://mobbin.com/flows/0b2907c9-62ea-4197-a296-79113439ae9f) | Detail: a green "Free cancellation" tag, the name with "or similar" lighter, doors and seats, the location, a "Car Details" two-column icon list and a "What's included" checklist. A sticky "Total rental price / Next step" bar. Extras upsell. The confirmation shows a pick-up → "1 day" → drop-off timeline with dates, places and instruction links. | **Adopt** the sticky total bar, the two-column spec list and the pick-up → duration → drop-off timeline. **Avoid** the extras upsell, loyalty modules and supplier logos. |
| 14 | Trip.com | Searching a car rental (flow) | [flow](https://mobbin.com/flows/35cb1f80-58bc-43c2-8a86-3226476aa774) | One card: a "Drop off at a different location" switch on top, a pick-up row, one combined row "10:00, Mar 14 - 10:00, Mar 17 · 3 days", a "Driver's Age 30~60" row and Search. Results have Sort / Supplier / Capacity / Filters chips and a class rail (All Models, Small, Medium, SUV, Van). | **Adopt** the combined date-time row with a day count, the age row and the class rail. **Avoid** promo-code and "recommended location" blocks. |
| 15 | Trip.com | Book a car rental (flow) | [flow](https://mobbin.com/flows/a64cc1cf-7849-45b0-b108-69ab4fbd5f76) | Offer rows carry a checklist ("Cancellation with fee", "Full to Full", "Unlimited Mileage"). A coverage-package table. The booking header card labels "Pick-up" and "Drop-off" with tags, and the bar shows "Prepay Online $203.83 / Pay". | **Adopt** a short checklist of rental terms on the detail (fuel, mileage) and labelled Pick-up and Drop-off rows. **Avoid** coverage packages and rating badges. |
| 16 | Klook | Car rental detail (flow, 8 screens) | [flow](https://mobbin.com/flows/2b1037f7-3ea1-4c9b-a0e6-b5ab7aecc2ac) | Results: a class label, then the name "or similar", spec icons and "Free cancellation" tags. Detail: term tags, then pick-up and drop-off details with "- 3 Days -" between the dates. "Booking Terms" lists required documents (ID, driver's licence, deposit payment). The bar shows "Total (3 days)". | **Adopt** a "What to bring" block built from `pickupInstructions` (licence, card for the deposit) and the day count between dates. **Avoid** star ratings, "Sale" tags and "Prices from". |
| 17 | Klook | Car rental, search (flow) | [flow](https://mobbin.com/flows/2dd23c22-b8bf-48f3-aa28-5aa430509e61) | A "Return car to a different location" checkbox, pick-up location, dates with "3 Days" centred between them, and "Driver's Age 30-65 · Change". | **Adopt** the centred day count. **Avoid** the licence-country row (not in the contract). |
| 18 | Navan | Book a car (flow, 10 screens) | [flow](https://mobbin.com/flows/7b9486a5-7619-47af-a87f-1cb52cceefe0) | "5 car types" grouped by class, with a neutral car placeholder in a muted square where no photo exists. "$25/day / $203 total incl. tax & fees". The checkout has a required "I acknowledge that I need to present a card at pick-up" toggle. | **Adopt** a neutral, labelled placeholder when there is no vehicle image. **Keep** the total as the primary figure. **Avoid** adding a new required acknowledgement (a behaviour change). Surface the deposit prominently instead. |
| 19 | Booking.com | Car rental, search (flow) | [flow](https://mobbin.com/flows/30e90e6f-cb1f-430d-af89-e017183d697e) | A search card made of rows: a "Return to same location" switch, a Pickup location row, a date-time range row, a "Driver's age: 30–65" row and Search. | **Adopt** the row-list search card. **Avoid** the marketing blocks under it. |
| 20 | Skyscanner | Airport picker "Where from?" | [screen](https://mobbin.com/screens/e72e45bb-edd7-4ca3-a152-02c9e5c869e9) | A sheet with the field prefilled and a clear button. Rows mark city vs airport with an icon, plus "Airport • United States". | **Adopt** a sheet presentation with a clearable field. |
| 21 | Agoda | Airport picker "Flying from" | [screen](https://mobbin.com/screens/9701e1eb-1fb9-45b9-b7f7-de55517424b7) | Matched characters are bold. The airport code is right-aligned on each row. | **Adopt** bold match highlighting. |
| 22 | Fly Delta | Select Origin | [screen](https://mobbin.com/screens/32a9f986-f589-4a3a-8dc1-f53ee5332952) | Nav bar with "Nearby" and Cancel. Plain rows "New York-Kennedy, NY (JFK)". | **Adopt** Cancel in the sheet bar. **Avoid** "Nearby" (no location data, and no location permission wanted). |
| 23 | Navan | From airport | [screen](https://mobbin.com/screens/d164de99-b14c-43f7-9ccd-f49909e1236a) | Code inline before the name, with Done top right and the keyboard up. | **Avoid** a Done that commits a typed query. A choice is a row tap. |
| 24 | CLEAR (structure only) | Locations list | [screen](https://mobbin.com/screens/a200f1c2-fc39-460c-8b6b-2c0c3dc6d481) | The code in bold above the full name. The whole list shows before typing. | **Adopt** code-first rows and the full list before typing (6 airports, 8 counters). |
| 25 | Trip.com | Search airports | [screen](https://mobbin.com/screens/f7464a40-b948-4b1b-aedb-ffe6d88d6278) | Airports grouped under country headers with flags. | **Adopt** country groups for rental counters (Canada, Belize, United States, United Kingdom). **Avoid** flags. |
| 26 | Booking.com | Flight results | [screen](https://mobbin.com/screens/7c5ed1ec-c33a-4fe3-b73a-62bba6cc2414) | A summary header, Sort and Filter pills. Cards show large times, a route line with a "Direct" pill and the duration under it, dates under the codes, baggage icons, the price right with "Round-trip", and a "Cancellation possible" tag. | **Adopt** the route line with the stop pill and duration. **Avoid** a cancellation tag on flight cards: mobile flight cards show no cancellation line (PM decision 26 record). Open issue. |
| 27 | Skyscanner | Flight results | [screen](https://mobbin.com/screens/592257d1-e720-4af2-a7fc-33a8c3322123) | The collapsed form stays above "Flights to London / 1424 results sorted by Best". Chips: Cheapest / Fastest / Direct / All filters. Round-trip cards stack both legs with "+1" and Direct, and the price shows "2 travelers: $3,688". | **Adopt** both legs in one card, the count headline, and the total for the whole party under the price. **Avoid** sponsored cards. |
| 28 | Trip.com | Flight results | [screen](https://mobbin.com/screens/2912fe1e-1379-4f94-a989-735b52866b18) | A quiet "Carry-on baggage included" capsule per card, terminals after codes, relative prices "+$3". | **Adopt** the baggage capsule from `details.baggage`. **Avoid** relative prices and terminals (no data). |
| 29 | Agoda | Flight results with filters | [screen](https://mobbin.com/screens/decb275b-170b-4577-a5da-27c1c7f3e50c) | "Filters 3" count, "Price per passenger, taxes and fees included" note, "Cheapest" and "Best" tags. | **Adopt** one price-basis caption under the count. **Avoid** "Cheapest" and "Best" tags. |
| 30 | Singapore Airlines | Results with sort | [screen](https://mobbin.com/screens/bad90e9f-3f17-4d7c-9251-37add09658c2) | Time, date and weekday stacked under each time, and a gold route line SIN —— HND. | **Adopt** the weekday and date under each time. |
| 31 | American Airlines | Choose departure | [screen](https://mobbin.com/screens/37860e8d-38d0-4413-943e-66ac01f4c97d) | Header "SFO - LAX" with Sort. Cards show time → time, duration, Nonstop, a price link, and Details and Seats links. | **Adopt** the minimal header. **Avoid** in-card secondary links (the whole card is one target). |
| 32 | Agoda | Passengers and cabin sheet | [screen](https://mobbin.com/screens/01e71834-816b-486a-93eb-fdb673c72beb) | 2×2 cabin chips, steppers, and the title "2 Passengers, Economy". | **Adopt** the live title. |
| 33 | Booking.com | Who's flying? | [screen](https://mobbin.com/screens/739a9be7-e220-4efc-84d0-53b43ed64f19) | An adults stepper, a radio list for cabin class, and Done. | **Adopt** the radio list for the five cabin choices (Any cabin first). |
| 34 | Skyscanner | Travelers sheet | [screen](https://mobbin.com/screens/4cafb66a-2f57-462d-911c-a6f61f6bd28a) | A cabin dropdown inside the sheet, above the steppers. | **Avoid** a dropdown nested in a sheet. |
| 35 | Singapore Airlines | Cabin class and passengers | [screen](https://mobbin.com/screens/6a96e764-48fa-4ed0-a814-94ad7795ab0a) | Radio cabins, then steppers, then a plain rule note at the foot of the sheet. | **Adopt** the rule note position ("Up to 9 passengers"). **Avoid** uppercase "DONE". |
| 36 | Navan | Dates (range) | [screen](https://mobbin.com/screens/7a89bc41-7cb1-4bb8-8341-85bd3ad70ff5) | Filled end-point circles, a tinted band between them, today ringed, and Apply. | **Adopt** Ink end-points with the Lemon range band (DESIGN.md calendar) and a ring for today. |
| 37 | Skyscanner | Dates | [screen](https://mobbin.com/screens/2c10a6c0-1e46-42c6-ba49-9ab8ed55de70) | Two clearable date fields at the top, estimated prices under days, and a "Roundtrip from $459 / Done" bar. | **Adopt** the two-field header that shows which end is being set. **Avoid** estimated prices. |
| 38 | Agoda | Select departure date | [screen](https://mobbin.com/screens/0c3b5ecf-b918-4210-b94c-a62a13a95353) | A "Departure Jul 02 / + Add return" footer and a colour price legend. | **Adopt** "Add return". **Avoid** colour price coding. |
| 39 | Singapore Airlines | Calendar | [screen](https://mobbin.com/screens/81e8ec70-3956-4c33-997d-9c617784e86e) | "Departure Date / Return Date" header tabs over the months. | **Adopt** (same as row 37). |
| 40 | Fly Delta | Choose Dates | [screen](https://mobbin.com/screens/072f3f5c-935f-487b-b7a9-cddd320b4ae1) | Pinned footer "Depart Sat, Jun 20" with Confirm Date and Clear. | **Adopt** a pinned summary and confirm. |
| 41 | Trip.com | Flight itinerary | [screen](https://mobbin.com/screens/3b492ed5-b5fa-45f0-a2ed-ad445147d581) | A vertical timeline: times left, airports bold, segment durations, transfer callouts ("Transfer in Muscat, 15h"), and a date-change marker above the next-day time. | **Adopt** the timeline, the layover callout and a next-day marker in the Warning tone (DESIGN.md: next-day arrivals are amber). |
| 42 | Agoda | Flight details sheet | [screen](https://mobbin.com/screens/323effd0-9127-4d76-9497-c843d6c006b8) | Route / Baggage / Policies tabs and a baggage table. | **Avoid** tabs for three short sections. Use one scroll with sections. |
| 43 | BlaBlaCar (structure only) | Ride details | [screen](https://mobbin.com/screens/35b3e73d-4ca8-467e-af9d-f586e01f1d0d) | A thick timeline with durations on the left, a "Connection" pill, and "1 passenger £8.00 / Book" at the bottom. | **Adopt** durations on the left rail of the stop timeline. |
| 44 | Turo | Trip dates | [screen](https://mobbin.com/screens/5290d23c-b924-4173-b863-0c009560b837) | Header "Wed, Apr 16 10:00 AM → Sat, Apr 19 10:00 AM", a range calendar, PICKUP and RETURN time-slot rails, Clear and Save. | **Adopt** the range calendar plus two 30-minute slot rails (07:00 to 23:00, 24-hour). **Avoid** uppercase rail labels and 12-hour times (copy rule). |
| 45 | Uber | Rental times | [screen](https://mobbin.com/screens/8f631f2a-1c92-4673-9298-8a9543bbe177) | Quick presets ("Tomorrow", "Fri - Sun") and sliders for times. | **Avoid** sliders (imprecise, poor with assistive tech). Presets are optional, see open issues. |
| 46 | Klook | Car search with drop-off | [screen](https://mobbin.com/screens/a984843e-2c02-4505-8975-53d49ee614e7) | Checking "Return car to a different location" reveals a Drop-off row. "3 Days" sits between the dates. | **Adopt** the reveal of the drop-off row in place. |
| 47 | Trip.com | Car search | [screen](https://mobbin.com/screens/09202483-5032-4a15-ad33-1d289fe7545a) | A selected pick-up with the city under it, the date-time row with "3 days", and the age row. | **Adopt** (as row 14). |
| 48 | Klook | Car results | [screen](https://mobbin.com/screens/84f3b138-5278-403e-920e-03caf5d02f9d) | Sort / Car type / Insurance chips and a filter icon. "8 cars available within 4 km". A class label, spec icons and "US$ 228.55/day, Total US$ 685.65". | **Adopt** the class label over the name and the spec icon row. **Avoid** distance claims and "Prices from". |
| 49 | Booking.com | Car results | [screen](https://mobbin.com/screens/0086805e-2955-4fa7-92f3-f469b13f5f59) | A summary header, Sort / Filter / Map, a green "Free cancellation" tag, the name with "or similar" lighter, specs, "In Terminal", a supplier logo, a rating, and "Price for 2 days $99 / Pay at pick-up". | **Adopt** the counter type line and the free-cancellation tag (Success tone, the server tier's own copy). **Avoid** ratings, maps and logos. |
| 50 | Skyscanner | Car provider | [screen](https://mobbin.com/screens/16b28cf3-4310-407a-8247-f73bbb30867c) | A spec pill row (Automatic, AC, 5, 2), "Pickup: Airport terminal (LAX)", "All 5 deals include: Unlimited mileage". | **Adopt** a compact spec row with numbers. |
| 51 | Turo | Included in the price | [screen](https://mobbin.com/screens/04a0a563-ec52-4b83-81a0-e080bb8817ba) | Grouped icon, title and caption rows, with a sticky "$45/day, $134 excl. taxes & fees / Continue". | **Adopt** grouped included rows. **Avoid** "excl. taxes" pricing: DJL shows the online total with tax. |
| 52 | Klook | Car detail | [screen](https://mobbin.com/screens/a80c3da2-4ed7-4b0d-84ed-bc3af6b71dd5) | Term chips under the name, "Pick up & drop off details" with "- 3 Days -", and a sticky "Total (3 days) US$ 685.65 / Continue". | **Adopt** the day count in the sticky bar caption. |
| 53 | Booking.com | Car detail | [screen](https://mobbin.com/screens/a9bc7b70-344d-485c-8e5f-d33aa27d2972) | The same as the first screen of row 13. | See row 13. |
| 54 | Viator (structure only) | What's included sheet | [screen](https://mobbin.com/screens/0f477de7-3381-49cc-9e1d-f41013463e56) | One list: ✓ included items in ink, ✗ excluded items in grey. | **Adopt** for "Included online" and "At the counter, not included". |
| 55 | Booking.com | Car search, age row | [screen](https://mobbin.com/screens/38333752-d639-4e38-844e-dcd546297e7c) | "Driver's age: 30–65" as one row in the search card. | **Adopt** "Driver age · 25–69" as a row. |
| 56 | Uber | Rental cars search | [screen](https://mobbin.com/screens/cf97d970-daf9-4948-b806-161774bf448f) | A compact chip "Main driver's age: 30+" under the dates, and a pinned "Find cars". | **Adopt** a pinned search action. |
| 57 | Turo | Driver age wheel | [screen](https://mobbin.com/screens/8134b2d4-771a-4517-ae98-d64a99a1356c) | A wheel of single ages with "Confirm age". | **Avoid**: DJL uses three bands and never asks for an exact age. |
| 58 | Klook | Driver's age wheel | [screen](https://mobbin.com/screens/48a2f7e9-c09a-4a9f-96b1-4ee12d22f0d5) | A wheel sheet with Done. | **Avoid** (same as row 57). |
| 59 | Skyscanner | Results loading | [screen](https://mobbin.com/screens/823e5f0f-da55-460a-ab3d-1f710f35c59d) | The form stays on top, with "Flights to London / Loading" and skeleton cards shaped like real cards. | **Adopt** a kept summary header and card-shaped skeletons on the first search. |
| 60 | Navan | Searching modal | [screen](https://mobbin.com/screens/04b06e3a-595b-4aaa-879c-3f7d190d0452) | A modal with an SFO → JFK arc and "Checking with United". | **Avoid** a blocking modal and supplier names we do not have. The route motif moves inline (row 3). |
| 61 | Booking.com | Searching illustration | [screen](https://mobbin.com/screens/582242e7-8e41-4a3f-bed5-1922408c5553) | A full-screen character illustration while searching. | **Avoid**. |
| 62 | Vrbo (structure only) | End of results | [screen](https://mobbin.com/screens/e81c55eb-fd17-4a4c-9541-c649f264fcfd) | "We don't have any more available properties…" with a "Change dates" button. | **Adopt** an action on the empty state that returns to the kept search ("Change search"). |
| 63 | Scoot | Departing flight | [screen](https://mobbin.com/screens/c21e1ea2-5ae9-406a-bfca-207841389945) | Oversized times joined by a plane, and a bottom error banner with Retry. | **Adopt** the confidence of oversized times. **Avoid** errors far from their control (PM decision 46: the failure sits under the filter row). |
| 64 | Polarsteps (structure only) | No airports found | [screen](https://mobbin.com/screens/efd5532d-bab6-49c1-83e7-66a88c04df35) | A centred icon and "No airlines or airports found". | **Avoid** centring. The empty line sits where the first row would be, so focus stays near the field. |
| 65 | Navan | Stops filter panel | [screen](https://mobbin.com/screens/2b78f7c7-127e-48d8-9b22-e54df9aa24b7) | A chip opens an inline panel that dims the results, with Reset and Apply. | **Avoid** for "Refundable only": it must stay a one-tap chip that keeps results visible. |

## Behaviour that must survive (this cluster)

Presentation may change. These may not (from `docs/qa/testing-strategy.md` decisions and the current code):

- **Flights "Refundable only"** re-searches on the server (`refundable=true`, tiers free or fee). It keeps the list, the count, the filter row and the chip's position and focus. It shows a polite "Updating results". The chip stays enabled and focused during the re-search (decision 25). On a timeout, network loss or 5xx it reverts the chip and shows the failure under the filter row with a working Retry and any Retry-After countdown. On a 4xx it reverts with no Retry. The search button label does not change during a filter re-search (decision 46). "Nonstop" and "Lowest total" are client-side.
- **Cars "Free cancellation only"** follows the same rules with `refundable=true` (free tier only), plus paging and stale-page cases (decision 30). Class, company, seats, transmission and sort are client-side filters over loaded cars.
- The count ("7 fares", "1 fare", "13 cars") is a polite live region.
- Exact copy, parity-tested with the web and the API (decision 40):
  - "No flights match. Remove a filter or choose different dates and airports."
  - "No cars match. Remove a filter or change the pick-up details."
  - "No matching airports. Try a city or airport code."
  - "No matching rental counters. Try a city or airport code."
  - "Enter a destination.", "Choose a different arrival airport.", "Choose a departure date from today onward.", "Choose a return date after departure.", "Choose a return date within 365 days of departure."
  - "Return the car in the same country as pick-up.", "Pick-up counters are open 07:00–23:00 local time.", "Choose a pick-up time in the future.", "Choose dates within the next 18 months.", "Choose a drop-off after pick-up.", "Choose a rental of 1 to 30 days.", the clock-change sentence, and the driver-age sentence.
  - "Same country only. A one-way fee applies." and "One-way rentals are not offered from this location."
  - "Local time at {counter} ({place} time). Counters open 07:00–23:00."
  - "Drivers aged 21 to 24 pay a young driver fee, included in the price. Drivers under 21 cannot rent through this app. We never ask for a date of birth."
- **Car card cancellation lines** (decisions 19 and 26): "Free cancellation", "Free cancellation has ended.", "The cancellation deadline has passed.", "No refund if cancelled now", "Prepaid, nonrefundable". Mobile hotel and flight cards show no cancellation line.
- **Detail pages:**
  - The server tier steps sit in one polite live region that is re-checked on resume.
  - A passed deadline never shows as a promise, and the ended state uses its own sentence.
  - Zones are shown as places ("Toronto time"), never as IANA ids or UTC.
  - Times are 24-hour, and every amount carries its currency code.
  - Counter amounts (deposit, extra km) use `depositCurrency`.
  - The primary action is "Review final quote".
  - An unavailable offer shows "This offer is unavailable. Choose another option."
- **Navigation:** Back from the receipt lands on the detail, and Back from the detail returns to results with focus on the card that was opened. Search inputs survive the trip to results and back.
- **Accessibility:** text scaling with no clipping, 44 pt / 48 dp targets, AA contrast, and reduced motion (crossfade or cut).

## Per-screen decisions

Mode: Operate for every screen here (the search screen's head may lean Persuade through its type only). The world lends type, palette, density and one signature move. Controls stay native.

**Signature move for this cluster: the route line.** A dashed Control Border rule that joins two places, taken from the web ticket card. On flights it joins two Geist codes, with a 28 pt Lemon disc carrying the plane at the midpoint (lemon = "next", allowed by DESIGN.md's ticket plane). On cars it joins the pick-up and drop-off stops, and the Lemon dot marks the next step. It appears on the search head, on every itinerary card, in the detail timeline and in the first-search loading state, where it draws in from the left (600 ms, once). Under reduced motion it appears already drawn.

Suggested mobile type roles (Geist, all scale with system text size, tabular figures for every time, price, count and date):

| Role | Size and weight |
|---|---|
| Search-head codes | 40 / 750, −0.04em |
| Card times | 24 / 700 |
| Codes and dates under times | 13 / 600, Secondary Text |
| Duration and stops | 13 / 500 |
| Card price | 20 / 720 |
| Card and sheet titles | 17 / 680 |
| Screen titles | 28 / 750 large title, collapsing on scroll on iOS |

### FL-1 Flight search

- A focused screen pushed from Explore's Flights entry (row 4). It has a large title "Find a flight" on iOS and a top app bar on Android.
- **Route head (P2):** From and To as two large codes with the airport name under each, joined by the route line. A 44 pt round swap button sits on the line and rotates 180° over 200 ms; the codes cross-fade. An empty To shows "Where to?" in Secondary Text at the code size.
- **Trip type (P3):** a two-segment control, One way and Round trip, at the top of the card. iOS uses a sliding-pill segmented control with the selected segment Lemon and Ink text. Android uses an M3 SegmentedButton themed the same way.
- **Card rows:** dates as one row with Depart | Return halves (P5). Below it, "1 passenger · Any cabin" as one row (P4).
- **Search:** an Ink pill pinned above the home indicator, or the nav bar on Android, label "Search flights". The paused Retry-After line sits directly under it.
- **Errors:** inline under the row they belong to, with the exact sentences above. The row turns Error Surface, and focus moves to the first invalid row.
- **Avoid:** multi-city, "redeem miles", promo blocks, and toggles inside the form (refundable lives on results).
- Cited: 1, 2, 3, 8, 14, 19, 56.

### FL-2 Airport picker

- iOS: a large-detent sheet titled "Where from?" or "Where to?". Android: a full-screen search dialog (M3 search view) with a back arrow.
- The field is autofocused and clearable, labelled "Search city or airport code".
- Before typing, all six airports show as code-first rows: code 17 / 700 tabular, airport name under it. The airport already chosen at the other end shows disabled with "Your departure" or "Your arrival" in Secondary Text, rather than being hidden, so the list does not jump.
- Typing bolds the matched text (P15).
- No match: the exact sentence, set in the first row's position.
- Choosing a row closes the sheet. If To is still empty after choosing From, the To picker opens next.
- Cancel (iOS) or Back (Android) leaves the value unchanged.
- Cited: 20, 21, 22, 23, 24.

### FL-3 Dates sheet

- One calendar sheet (P5) with vertically scrolling months.
- The header has two fields, Depart and Return. The active one is underlined in Ink. In one way, Return reads "Add return", and tapping it switches the trip type to Round trip.
- Start and end days are Ink discs with white figures, the range between is the Lemon band, and today has a ring.
- Days before today, and before the departure when picking the return, are disabled and struck in Control Border. The horizon is 550 days and the return is within 365 days.
- A pinned bar shows the summary "Sat, Jan 9 → Tue, Jan 12" and an Ink "Done" pill.
- Each day is a 44 pt target labelled with the full date and its role ("Departure", "Return", "in range").
- No prices in cells.
- Android may use M3 DateRangePicker full-screen theming with the same colours.
- Cited: 36, 37, 38, 39, 40.

### FL-4 Passengers and cabin sheet

- Medium detent.
- A Passengers stepper, 1 to 9. Minus is disabled at 1 and plus at 9. Targets are 44 pt and the value is tabular.
- A Cabin single-select list: Any cabin, Economy, Economy Light, Premium Economy, Business. Each is a radio row, and the selected row has a Lemon check disc.
- The sheet title tracks the choice ("2 passengers · Premium Economy").
- A footer note reads "Up to 9 passengers.", and the primary is an Ink "Done".
- These controls lock while a search runs (current rule).
- No children or infants.
- Cited: 32, 33, 34, 35.

### FL-5 Flight results

- A pushed screen with a summary header: "YYZ → BZE" plus "Sat, Jan 9 · 1 passenger · Any cabin". Tapping it returns to FL-1 with inputs kept (P1).
- Below the header: the count as a polite live region ("7 fares"), a one-line basis caption ("Trip totals for 1 passenger, taxes included" — new copy, PM to approve), and the filter row.
- **Filter row:** a horizontally scrolling chip row with "Refundable only", "Nonstop" and "Lowest total" (labels unchanged). Selected chips are Lemon with an Ink check. The row is keyed and stays put during re-search (P8).
- **Itinerary card (P7):**
  - Departure and arrival times at 24 / 700 tabular, each with its code and weekday and date under it.
  - Between them, the route line with the duration above it (from `durationMinutes`, "7 h 45 min") and "Nonstop" or "1 stop · MIA" below. The stop shows as a dot on the line.
  - A next-day arrival shows "Next day" as a small Warning chip by the arrival time.
  - Round trips stack the return leg under a hairline.
  - A foot row has the carrier and fare name ("Air Meridian · Economy") and the baggage capsule on the left, and the total right (20 / 720) with "trip total" under it.
  - No cancellation line (current rule).
  - The whole card is one target that scales to 0.96 on press.
- **First-search loading (P9):** the header is kept, three card-shaped skeletons show, and the header's route line draws once.
- **Filter re-search:** the list dims to 60% with "Updating results" (existing behaviour) and nothing above the chips changes height.
- **Filter failure:** a compact inline alert under the chip row (Error on Error Surface, 14 pt radius) with an outlined "Retry" pill and the Retry-After countdown inside it, not a bare text link.
- **Empty (P8, row 62):** the exact sentence plus an outlined "Change search" pill that returns to FL-1.
- **Motion:** first load staggers cards at 50 ms steps, once. Re-search and sort never animate positions.
- Cited: 5, 8, 26, 27, 28, 29, 30, 31, 59, 62, 63, 65.

### FL-6 Fare detail

- A pushed screen. Android uses a container transform from the card. iOS uses a standard push, with edge-swipe back kept.
- **Head:** the carrier and fare name, then the route head from FL-1 in read-only form.
- **Itinerary:** a vertical stop timeline per leg (P10). Each stop has the time (24 / 700), code and airport label, with the local zone as a place ("Toronto time"). Durations sit on the left rail. A stop shows as a "Layover in MIA · 1 h 35 min" callout block. A next-day arrival gets a Warning date marker above the arrival time.
- **"Your fare" rows (row 7):** Cabin, Baggage, Passengers.
- **"Cancellation terms":** the server tier steps in the existing live region, with the exact copy.
- **Price breakdown:** base, tax, trip total, then the terms text.
- **Sticky bottom bar (P11):** the total (20 / 720) with "trip total", and an Ink pill "Review final quote".
- Unavailable offer: the exact sentence replaces the bar's action.
- **Avoid:** amenities, aircraft, seat links and on-time data.
- **Fare families (P16):** only when several offers share the same carrier and identical segments. Then a "Fares on this flight" row list (name, baggage, total) lets the traveler switch offer in place. Otherwise the section is absent. See open issues.
- Cited: 6, 7, 9, 13, 41, 42, 43.

### CR-1 Car search

- A focused screen pushed from Explore's Cars entry, large title "Rent a car". The card is a list of rows (P14, rows 14 and 19).
- **Row 1, Pick-up:** the code at 22 / 700, the counter name under it, and a 44 pt row.
- **Row 2:** a "Return to a different location" switch (native Switch on iOS, M3 Switch on Android) with the existing subtitle. When on, a Drop-off row slides in under it (200 ms, crossfade under reduced motion) and only same-country counters are offered.
- **Row 3, dates and times:** "Fri, Jan 8 · 10:00 → Mon, Jan 11 · 10:00" with a "3 days" capsule. The count comes from the client's started-24-hour rule (`RentalRequest.rentalDays`), the same rule the server uses.
- **Row 4, driver age:** "Driver age · 25–69".
- The counter-hours sentence appears once, under row 3, not twice.
- **Search:** a pinned Ink "Search cars" pill.
- **Errors:** inline under the row they belong to, with the exact sentences, and focus moves to that row.
- Cited: 4, 14, 17, 19, 46, 47, 55, 56.

### CR-2 Counter picker

- Same container as FL-2, titled "Pick-up location" or "Drop-off location".
- Field label "Search city, airport or code".
- All eight counters show before typing, grouped under country headers in sentence case with no flags (row 25). Rows are code first, with the name and the zone place ("Toronto time") under it.
- For drop-off, only counters in the pick-up's country are listed. If there are none, the row 2 subtitle explains why (existing copy).
- No match: the exact sentence.
- Cited: 24, 25, 20, 21.

### CR-3 Rental dates and times sheet

- A large-detent sheet (P5 plus P6).
- **Header:** two fields, "Pick-up Fri, Jan 8 · 10:00" and "Drop-off Mon, Jan 11 · 10:00". The active one is Ink-underlined.
- A range calendar with the FL-3 styling.
- Under it, two horizontal slot rails labelled "Pick-up time" and "Drop-off time" in sentence case. Slots run every 30 minutes from 07:00 to 23:00 as 24-hour pills, each 44 pt, with the selected slot Lemon. Each rail scrolls the selected slot into view on open.
- Under the rails, the exact "Local time at … Counters open 07:00–23:00." sentence, once per counter (once if pick-up and drop-off share a counter).
- The pinned bar shows "3 days" and an Ink "Done".
- Errors raised by the date rules (order, length, clock change, horizon) show inline in the sheet above Done, with the exact sentences.
- Cited: 44, 45, 40.

### CR-4 Driver age sheet

- A small-detent sheet titled "Driver age".
- Three radio rows: 21–24, 25–69 (default) and 70+.
- The exact explanation sentence sits under the list, and the primary is an Ink "Done".
- No wheel and no exact age.
- Cited: 55, 56, 57, 58.

### CR-5 Car results

- **Summary header (P1):** "YYZ · Fri, Jan 8, 10:00 → Mon, Jan 11, 10:00". Tapping it returns to CR-1. The count is a live region ("13 cars").
- **Class rail:** chips built from the classes in the loaded results: "All classes", Economy, Compact and so on. This is client-side, matching today's class filter.
- **Chip row:**
  - "Free cancellation only": the server re-search, with the same keep, revert and retry rules as FL-5.
  - "Automatic" and "Manual": toggles. "Any transmission" becomes the absence of both.
  - "Sort": opens a check-row sheet (row 11).
  - "Filters": opens a sheet for rental company and seats, with a count badge when set (row 10). The sheet's primary reads "Show N cars", which is accurate because these filters are client-side over loaded pages, and it has a "Clear" action.
- **Car card (P13):**
  - The class label at 13 / 600 Secondary Text, then the vehicle name with "or similar" at regular weight in Secondary Text.
  - The right side holds a 4:3 class illustration on a Muted 20 pt panel inside the card's 8 pt inset (concentric radii), or a neutral labelled placeholder (open issue).
  - A spec row of seats, bags, doors, transmission and A/C as icon plus number (row 50).
  - The supplier name and counter type ("Maple Drive · Counter in the terminal").
  - The cancellation line in its exact copy. "Free cancellation" is a Success chip and the other lines are Secondary Text.
  - The foot holds the total (20 / 720) with "3 days · USD 39.00 a day" under it, from `unitMinor`.
- "Show more cars" stays at the end as an outlined pill, with its existing loading line.
- Loading, updating, failure and empty states follow FL-5. The empty state keeps its exact sentence and adds "Change search".
- Cited: 14, 16, 18, 48, 49, 50, 10, 11.

### CR-6 Vehicle detail

- **Head:** the class label, the vehicle name with "or similar" lighter, the class illustration on a Muted panel (no Ink panel, no lemon icon), and the supplier and counter type.
- **Specs:** a two-column icon list (row 13) of seats, bags, doors, transmission, air conditioning and mileage.
- **"Pick-up and drop-off":** a two-stop timeline (row 13, P10). Each stop has the date and 24-hour time with the zone as a place, the counter name and code. The rental length sits on the rail between them ("3 days"). Pick-up instructions sit under the pick-up stop as "What to bring" (row 16).
- **"Included" and "At the counter, not included":** one checklist with ✓ and – marks (row 54). The included side lists fuel policy, air conditioning, one driver, tax, and any young-driver or one-way fee with its amount. The counter side lists protection, extra drivers and seats, refuelling and extra kilometres.
- **Deposit:** its own bordered row, "Deposit held at the counter · CAD 200.00", with the exact hold sentence. It is never added into the total.
- **"Cancellation terms":** the server tier timeline in the live region, with the exact copy for each tier (free, late, ended, none, prepaid).
- **Price breakdown:** daily rate × days, fees, tax, rental total.
- **Sticky bar (P11):** the total with "Rental total · 3 days", and the Ink "Review final quote" pill.
- **Avoid:** ratings, maps, coverage packages, extras and supplier logos.
- Cited: 13, 15, 16, 18, 51, 52, 53, 54.

### Platform translation (iOS ↔ Android)

| Element | iOS | Android |
|---|---|---|
| Pickers | Sheets with grabber and detents; Cancel / Done in the sheet bar; swipe down cancels. | M3 modal bottom sheets with drag handle; full-screen dialogs for the two search lists; predictive Back cancels. |
| Trip type | Segmented control. | SegmentedButton. |
| Switch | Native Switch. | M3 Switch. |
| Navigation motion | Push and edge-swipe back. | Shared-axis X for search → results, container transform for card → detail. |

Both platforms use Ink pills for the primary action, Lemon only for the selected state or the next step, and no snackbars for filter failures: the failure stays inline under the chips.

## Open issues for the PM and design lead

1. **No Android captures.** Mobbin's tools offer iOS and web only. Android decisions are translations through Material 3 guidance, not observed Android apps.
2. **Fare families.** The API returns one offer per cabin, and the current fixtures give the two Air Meridian cabins different schedules. A "Fares on this flight" selector needs a PM rule: group only when the carrier and every segment's times match. Until then, it is one card per offer with the fare name shown.
3. **Vehicle imagery.** The contract has no image field. The proposal is seven original line illustrations, one per `vehicleClass`, as decorative artwork labelled by class that never implies the exact car. The alternative is a neutral labelled placeholder. This needs a brand decision and asset rights noted in `docs/design`.
4. **Flight card cancellation line.** Booking.com shows "Cancellation possible" on flight cards, but the decision 26 record says mobile flight cards show no cancellation line. Adding one needs a PM decision and parity copy.
5. **New copy.** "Change search", the results basis caption, "Your departure" / "Your arrival", "Fares on this flight", "What to bring", "At the counter, not included" and "Up to 9 passengers." are new strings. They need PM approval and web parity before they ship.
6. **Search and results split.** Moving results off the search scroll onto a pushed route changes the IA. Widget and integration tests that assume one scroll (filter-row position, focus after re-search, decision 46's "nothing above the chips grows") must be re-proven on the new results route. The rules themselves carry over unchanged.
7. **Sort by duration.** The flights API supports `sort=duration`, but the mobile app only offers "Lowest total". Adding "Shortest" is a scope change, so it is not proposed here. `sort=rating` must never be exposed, because there are no ratings.
8. **Date presets** ("This weekend", "Tomorrow", Uber row 45) are optional. They would need counter-local date logic and are not required for parity.
