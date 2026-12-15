# Trips, cancellation and refunds: mobile research (cluster r5)

Owner: UX research, cluster r5-trips-cancel. Date: 2026-12-09. Surface: the Flutter traveler app (`apps/mobile`), iOS and Android.

Scope: My Trips (upcoming, past and cancelled grouping, per-kind cards for hotel, flight and car), trip detail and receipt, refresh status, cancellation entry, cancellation quote with fee, refund and deadline, confirm cancellation, cancelled state, refund pending and refund settled tracking, booking help.

Mode: Operate. The traveler comes here to check a booking, cancel it, or see where the money is. Brand shows up in type, palette, density and one signature move; navigation and controls stay native.

## 1. Method

- Mobbin MCP, used through the `mobbin:search` skill rules: one target per query, at most three constraints, `deep` mode for constrained screen queries.
- **Platform limit.** The Mobbin tools accept only `ios` and `web`. There is no Android filter, so every app reference below is the iOS version of that app (sections are web). No Android screen is cited. Android decisions are translated from these iOS flows through Material 3 rules (predictive Back, modal bottom sheet, top app bar, 48 dp targets), not copied from Android screenshots.
- Real sequences were read, not hero screens: what the entry row says, what opens on tap, what the confirm step shows, what happens after confirm, where Back or Done lands, and how the list shows the cancelled item afterwards.
- Apps from outside travel (Rivian, Uber, Lyft, Zomato, Fresha, Too Good To Go, Vinted, CRED, Urban Company, ClassPass, Yellowbird) are cited for structure only and are marked as such.
- Mobbin images are reference only. Nothing was downloaded into the repository. DJL layout, copy and artwork stay original.

### Searches run

| # | Tool | Platform | Query | Mode |
|---|---|---|---|---|
| 1 | search_flows | ios | travel app cancelling a hotel booking | flows |
| 2 | search_flows | ios | viewing upcoming and past trips in a travel app | flows |
| 3 | search_flows | ios | cancelling a flight booking and getting a refund | flows |
| 4 | search_flows | ios | car rental app managing and cancelling a reservation | flows |
| 5 | search_screens | ios | refund status tracker with progress steps | deep |
| 6 | search_flows | ios | travel app getting help with a booking | flows |
| 7 | search_screens | ios | travel app trips list with upcoming, past and cancelled tabs | deep |
| 8 | search_screens | ios | flight booking details with booking reference and departure and arrival times | deep |
| 9 | search_screens | ios | booking cancellation review showing cancellation fee and refund amount before confirming | deep |
| 10 | search_screens | ios | hotel cancellation policy timeline with free cancellation deadline | deep |
| 11 | search_screens | ios | travel app trips tab with no upcoming trips | deep |
| 12 | search_screens | ios | cancel reservation screen warning that a cancellation fee applies with partial refund | deep |
| 13 | search_flows | ios | checking the refund status of a cancelled travel booking | flows |
| 14 | search_sections | web | travel booking help section for managing and cancelling bookings | sections |
| 15 | search_flows | ios | Airbnb cancelling a reservation as a guest | flows |

Distinct apps studied: 31 (travel: Tripadvisor, Navan, Trip.com, World of Hyatt, Marriott Bonvoy, Booking.com, Qantas, Expedia, Agoda, American Airlines, Viator, Turo, Klook, Singapore Airlines, Scoot, IHG, Trainline, Shangri-La Circle, Vrbo, GetYourGuide, Airbnb; structure only: Rivian, Uber, Lyft, Zomato, Fresha, Too Good To Go, Vinted, CRED, Urban Company, ClassPass, Yellowbird).

## 2. Product truth for this cluster

Read from `packages/contracts/openapi.json` (contract 1.2.2) and `packages/contracts/examples`.

| Available, may be shown | Source |
|---|---|
| Trip id (booking reference), kind, title, status, paymentStatus, supplierStatus, currency, totalMinor, refundedMinor, version, terms | `Trip` |
| Trip status values: pending, held, declined, confirmed, ticketed, recovery_required, cancellation_pending, cancelled | `TripStatus` |
| details.startDate, details.endDate (all three kinds) | trip details |
| Hotel: checkIn, checkOut, nights, room, destination, timeZone, localCheckInTime, localCheckOutTime | hotel details |
| Flight: segments (origin, destination, departureLocal, arrivalLocal, departureTimeZone, arrivalTimeZone, dayOffset, stops, durationMinutes), passengers, baggage | flight details |
| Car: pickup, dropoff, pickupLabel, dropoffLabel, pickupLocal, dropoffLocal, zones, rentalDays, vehicleName, vehicleClass, supplier, counter, pickupInstructions, depositMinor, depositCurrency | `CarDetails` |
| details.passengerName (owner only), details.capabilities (cancel), details.refundStatus (pending, settled) | trip details |
| details.cancellation: tier (free, fee, late, none), feeMinor, deadlineAt, lateFeeMinor (cars) | `CancellationStatus` |
| Quote: id, feeMinor, refundMinor, currency, tier, deadlineAt, expiresAt (at most five minutes), lateFeeMinor | `CancellationQuote` |
| Errors to branch on: QUOTE_EXPIRED, CANCELLATION_DEADLINE, STALE_REQUEST, RATE_LIMITED, SERVICE_BUSY (Retry-After) | `Error` |
| List: cursor pages, newest booking first (`ORDER BY created_at DESC`) | `GET /v1/trips` |

| Not available, never shown or invented |
|---|
| Trip photos or destination imagery, maps, pins |
| Star ratings, review scores (hotel details carry `rating`; it has no place on a trip) |
| Refund arrival dates, "3 to 10 business days" style estimates, per-step refund timestamps |
| Cancellation reasons (the cancel request takes only `quoteId`) |
| Support channels: chat, phone, email, response times, "24/7" |
| Cancellation confirmation number separate from the booking reference |
| Card brand or last four digits of the original payment |
| Trip counts that span unloaded pages |

## 3. Current DJL screens in scope

| Our screen or state | Code | Current evidence |
|---|---|---|
| My Trips list | `lib/features/trips/presentation/pages/trips_page.dart` | `artifacts/local/native-evidence/wave2ij/ios/car-book-cancel-refund/11-my-trips-car-listed-once.png`, `.../android/purchase-two-offers-same-account/08-my-trips-three-trips-each-once.png` |
| My Trips, cancelled item | same | `.../ios/car-book-cancel-refund/16-my-trips-car-cancelled-listed-once.png`, `.../android/car-book-cancel-refund/19-my-trips-car-cancelled.png` |
| Receipt, confirmed | `lib/features/trips/presentation/pages/receipt_page.dart` | `.../ios/car-book-cancel-refund/08-receipt-booking-confirmed.png` |
| Receipt, cancellation terms and entry | same, plus `car_kind_view.dart` tier steps | `.../android/car-book-cancel-refund/12-receipt-paid-cancellation-terms.png` |
| Cancellation quote | same (inline section) | `.../ios/car-book-cancel-refund/12-cancellation-quote-free-refund-usd-132.21.png` |
| Cancelled, refund pending | same | `.../android/car-book-cancel-refund/15-after-confirm-refund-pending.png` |
| Refund settled | same | `.../ios/car-book-cancel-refund/15-refresh-payment-refunded-usd-132.21-refund-settled.png` (the iOS file `13-after-confirm-refund-pending.png` also shows the settled state) |
| Booking help | same (toggle and Notice) | `docs/qa/screenshots/ios/native-routes/booking-help-expanded.png` |
| Status, tier and ended-tier logic | `lib/core/cancellation.dart`, `lib/core/deadline_watch.dart`, `shared/offer_kinds/offer_kind_view.dart` | unit and widget tests |

### Why these screens read as generic

1. Each trip is a stock Material `ListTile` inside `Card.outlined`: a 24 px icon and three lines of equal-weight text (title, status, price). Nothing tells you **when** the trip is. A list of trips with no dates is the biggest functional gap.
2. Confirmed, cancelled and declined trips sit interleaved in booking order. A cancelled Kia Rio and a confirmed one differ by one grey word.
3. The first thing under the title is a full-width outlined "Refresh trips" button, a web control. Mobile users expect pull to refresh, and the button pushes content down.
4. Two titles stack on every tab: the app bar "DJL Travel / Local demo" and a giant "My Trips" headline.
5. Flight trips are titled by carrier ("North Atlantic Air"); the route, the thing a traveler recognises, is missing from the card.
6. The receipt is one long two-column key and value table. Right-aligned values wrap into three or four ragged lines ("Toronto Pearson Airport (YYZ) / Fri, Jan 8, 2027 · 10:00 / (Toronto time)").
7. Status is a full-width lemon box ("Booking confirmed", "Refund settled"). That spends the brand's one accent on success, which DESIGN.md gives to mint (Money Signal Rule) and reserves lemon for "selected or next".
8. The booking reference is a raw id in a value cell with no formatting and no copy action.
9. "Review cancellation" opens the quote inline at the bottom of a long scroll, below the terms and above "Booking help". The destructive decision has no focus and no frame.
10. The generic terms paragraph appears twice on the car receipt (in the car section and again under payment).
11. Floating centred text buttons ("Keep booking", "Booking help", "Hide booking help") with no container or grouping.
12. The tier timeline uses identical black dots on a grey rule, so the tier in force now is not marked.
13. Refund state is a single grey or lemon box. There is no sense of progress from cancelled to refunded.
14. System fonts render on both platforms (Geist is not bundled yet), and the shell is a stock Material 3 `NavigationBar` on iOS too.

## 4. Citation table

All app references are iOS. Sections are web. "Structure only" marks apps outside travel.

| App | Platform | Flow or screen | Link | Observation | Decision for DJL |
|---|---|---|---|---|---|
| Tripadvisor | iOS | Canceling a booking (flow, 7 screens) | [flow](https://mobbin.com/flows/f599fd5c-bbfc-447e-8956-a34eddee7e7a?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Booking details lists confirmation number, check-in/out pair, payment total and plain text links (Cancel, Change reservation, Contact support). Cancel opens a sheet with numbered consequences, a "Refund Amount" box, a black "Confirm cancellation" and an outline "No, go back". Success is another sheet with a mini booking card tagged Cancelled and a Done button. | Adopt the paired full-width Ink and outline pills and the identity card inside the sheet. Reject the second success sheet: the receipt itself becomes the confirmation. Reject the "processed in 7 to 10 business days" claim. |
| Tripadvisor | iOS | Cancel sheet (screen) | [screen](https://mobbin.com/screens/260c5b5c-96e2-4be8-8b89-df68c4a7238b?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Bold "Cancellations can't be reversed" line before the money box. | Candidate copy for our quote sheet (needs PM approval, see open issues). |
| Tripadvisor | iOS | Canceling a booking (hotels) (flow) | [flow](https://mobbin.com/flows/71981c94-f439-4e95-b157-426d70863431?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | After cancelling, the stay sits under Past with a Cancelled badge, name, place, check-in and check-out columns and the confirmation code. | Adopt this card anatomy for cancelled stubs: badge, title, date pair, reference. |
| Navan | iOS | Cancelling a reservation (flow, 9 screens) | [flow](https://mobbin.com/flows/187c952e-572b-48d6-8ae7-08d9f14752ce?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Trip page ends in a stack of outline buttons (Cancel hotel, Call hotel, Rideshare, Navigate, Receipt) under a promo card. "Change / cancel hotel" opens a confirm sheet with original total, amount paid and a green "Fully refundable until" line. After cancel, the reservation card is greyed under an uppercase "SUCCESSFULLY CANCELED" ribbon. | Adopt the muted itinerary after cancel. Avoid the action-button stack, the promo inside a trip and the uppercase ribbon. |
| Navan | iOS | Confirm cancellation sheet (screen) | [screen](https://mobbin.com/screens/41f3c954-558c-43b0-b0a8-9a1270720887?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Money rows above the tier sentence, one filled confirm button at the bottom. | Order for our sheet: identity, money, tier and expiry, then actions. |
| Navan | iOS | Contact support (flow) | [flow](https://mobbin.com/flows/4161bd3e-0dd5-469b-a690-c07434835ce2?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Chat, Call and Email as three large icon cards. | Avoid: DJL has no support channel in the contract, and DESIGN.md bans icon tiles on cards. |
| Trip.com | iOS | Canceling booking (flow, 5 screens) | [flow](https://mobbin.com/flows/c923674b-0cb0-41c0-882f-3542c0f6e156?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Status leads the detail ("Confirmed"), the free cancellation deadline is stated in the hotel's local time, and a sticky bar holds "Cancel Booking" next to "Options". Cancelling requires a reason radio list with an estimated refund pinned at the bottom. Afterwards the header reads "Canceled" with "Processing Refund" and an amount. | Adopt status-first header and local-time deadline wording (we already say "(Toronto time)"). Avoid the mandatory reason (no API field) and a persistent sticky cancel button. |
| Trip.com | iOS | Cancellation status (screen) | [screen](https://mobbin.com/screens/8e72b294-a62b-46ff-b4b7-f4613f4260ab?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | "Booking Canceled and Refund Sent" headline over a vertical status list (Submitted, Property verifying request, Canceled, Refund sent) with a timestamp on each step. | Adopt the vertical step list for refund tracking. Avoid timestamps: the server gives none. |
| Trip.com | iOS | Refund details (flow) | [flow](https://mobbin.com/flows/2471f4c3-2b18-4b23-aadb-2f1db8435527?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | The cancelled header switches from "Processing Refund" to "Refunded" with the amount; "View Details" opens a two-step tracker sheet. | Adopt: the receipt header follows the refund state. Keep the tracker on the receipt, not behind a sheet. |
| Trip.com | iOS | Customer support (flow) | [flow](https://mobbin.com/flows/b0e60342-a837-4b4a-819b-7d2ee8eee9f3?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Help is organised by booking: each recent booking shows its status (Confirmed, Canceled) followed by questions that fit that state ("When will I receive my refund?"). | Adopt booking-scoped help placed on the receipt. Avoid "Support in approx. 30s" and live chat. |
| World of Hyatt | iOS | Cancelling a reservation (flow, 3 screens) | [flow](https://mobbin.com/flows/71e9e653-5933-492a-b6e9-01548a10b5a3?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Supplier policy in capitals, a red outline "Cancel Reservation", then a system alert repeating the policy with no amounts, then a second alert with a cancellation number and "Ok". | Anti-reference: never confirm money decisions in a system alert without the fee and refund. |
| Marriott Bonvoy | iOS | Canceling a trip (flow, 6 screens) | [flow](https://mobbin.com/flows/a88ecbbf-2e00-4be7-989a-7b6230d078ce?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Trip page row "Modify or Cancel Reservation"; a Yes/No alert; the Trips tab then offers Current, Past and Canceled with the cancelled stay keeping its confirmation number. | Adopt three-way grouping and keeping the reference on cancelled items. Avoid Yes/No labels. |
| Marriott Bonvoy | iOS | Are you sure alert (screen) | [screen](https://mobbin.com/screens/fde741df-34f5-48a1-a44d-4b5e857cbf36?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | "Are you sure you want to cancel this reservation?" No / Yes over a paragraph that names a JPY fee. | Anti-reference: buttons must name the action ("Confirm cancellation", "Keep booking"). |
| Marriott Bonvoy | iOS | Trips empty (screen) | [screen](https://mobbin.com/screens/cf4b3cf1-5e65-46d4-873c-a15a43267996?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Current, Past, Canceled tabs; dashed-outline empty box with one black "Book a Trip" pill under a large illustration. | Adopt the dashed outline and single Ink pill (matches DESIGN.md dashed empty states). Drop the illustration. |
| Booking.com | iOS | Bookings (flow, 4 screens) | [flow](https://mobbin.com/flows/8910aa8e-ce5c-4b8d-be13-a4baca62520e?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Trips uses Active, Past, Canceled pill filters. Active trips are destination photo cards with "Mar 19–20, 2026 · 1 booking". Canceled items are grouped by city with date, price and "Canceled". | Grouping adopted, tabs rejected (see D2). Photos rejected (no data). Date range on every card adopted. |
| Booking.com | iOS | Booking detail (canceled) (flow) | [flow](https://mobbin.com/flows/b35f7c47-3441-47db-89e4-6ab3848c489d?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Cancelled detail keeps payment info (total cost, total paid) and a confirmation number with a copy icon. | Adopt a copy action on the booking reference. |
| Booking.com | iOS | Trips empty (screen) | [screen](https://mobbin.com/screens/7a000076-59f5-4208-905d-46f897338966?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Globe illustration, "Where to next?" headline. | Avoid: illustration and a marketing headline on an Operate screen. |
| Qantas | iOS | Upcoming (flow, 3 screens) | [flow](https://mobbin.com/flows/15868133-041a-45e3-9c61-d211fb6309c8?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Trips list grouped under date headers ("Sat, 27 Dec"); flight cards lead with the route ("Sydney to Dallas Fort Worth", "Departs 14:05"); a cross-sell block sits between trips. | Adopt route-first flight cards and date-ordered upcoming trips. Avoid cross-sell inside My Trips. |
| Qantas | iOS | Trips empty (screen) | [screen](https://mobbin.com/screens/5f43544a-93c0-431b-8d42-252aab272f07?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | "No upcoming trips" with one primary action and a secondary row. | One action only in our empty state. |
| Qantas | iOS | Flight trip detail (screen) | [screen](https://mobbin.com/screens/d2f7b740-f99c-4ffb-9bba-43cbb0ab8bfa?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Departure and arrival times set large with city names, a duration chip on the route line, and "Updated just now" at the foot. | Adopt time-led segment layout and a quiet last-checked stamp. Avoid the hero city photo. |
| Expedia | iOS | Trips (flow, 6 screens) | [flow](https://mobbin.com/flows/8a071805-f84a-4d12-94a5-a72dc0380359?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Booked and Saved tabs; empty "No bookings yet" card with one "Start exploring" pill; "Find your booking" row. | Adopt one-action empty state. Avoid "Find your booking" (no lookup API). |
| Expedia | iOS | Trips empty (screen) | [screen](https://mobbin.com/screens/7abc4046-27f5-4b14-a480-3df0ea2ea95b?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Muted panel, short sentence, one pill. | Same as above. |
| Expedia | iOS | Canceling a booking, car (flow, 6 screens) | [flow](https://mobbin.com/flows/011b31b3-bd5a-472b-acdd-bd9206240b6d?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Car card with mint "Booked" badge and "Pick up on Mon, Jul 15 at 10:30pm". Manage booking shows "Free cancellation", then an alert "Yes, cancel now / No, don't cancel", then "Your booking was canceled" with "Refund and support". | Adopt the pick-up line on car cards and a mint confirmed pill. Avoid the amount-free alert. |
| Agoda | iOS | Trips (flow, 4 screens) | [flow](https://mobbin.com/flows/a58d96ab-9906-4361-9a0d-c752eb41c6e4?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | "All bookings" row above Upcoming trip cards with thumbnail and date range; cross-sell carousel below. | Avoid cross-sell and thumbnails. |
| Agoda | iOS | Trips empty (screen) | [screen](https://mobbin.com/screens/7a4629b6-4449-4937-baa4-451c025f992a?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Mascot illustration, "No bookings, no trips!", WhatsApp floating button. | Avoid mascots and floating chat. |
| Agoda | iOS | Ticket policies (flow) | [flow](https://mobbin.com/flows/da263644-b37f-457f-a31d-4fa4c789459a?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Flight booking detail in grouped blocks; a mint "Booking was paid" badge on the payment block; policies open in a sheet. | Adopt grouped receipt blocks and a mint paid state on the payment block. |
| Agoda | iOS | Flight details sheet (screen) | [screen](https://mobbin.com/screens/71289003-46bf-402e-b427-002a068f118c?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | "Booking confirmed" badge, route title, booking ID with a copy icon, timeline of departure and arrival. | Adopt copy on reference and the vertical segment timeline. |
| Agoda | iOS | Cancel booking sheet (screen) | [screen](https://mobbin.com/screens/ccdf194b-a86e-450c-af05-7bbd2805d658?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | "Free cancellation" label over a three-row table (total charged, cancellation fee, refund) with a currency code column, then "Continue with cancellation" and "Close". | Adopt the money rows with currency codes (our format is "USD 132.21"). Avoid the required reason field. |
| Agoda | iOS | Booking conditions (screen) | [screen](https://mobbin.com/screens/dc33e8ed-7f29-4182-8886-214b94e58a54?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Horizontal progress bar from Today to the free deadline to Arrival. | Avoid: a horizontal bar implies proportional time and breaks at large text. Use a vertical list. |
| American Airlines | iOS | Cancel a trip (flow, 3 screens) | [flow](https://mobbin.com/flows/339b5c1d-1fdf-446d-903a-2d62adffe299?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Trip action row "Cancel trip" with the subline "Review before you cancel"; then a web view with a live "48 hours 9 minutes" countdown, refund rules and "Cancel for a Refund" / "Go back". | Adopt the review-first wording (our "Review cancellation"). Avoid web views and live countdowns. |
| Viator | iOS | Canceling a booking (flow, 10 screens) | [flow](https://mobbin.com/flows/fe3e0b1c-994d-4f62-9422-cce26f76d112?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | The entry row itself carries the deadline ("Cancel booking: Cancel for free before Thu, Feb 26, 2026 at 11:00am PST"). The sheet shows "Amount you paid" and "Your total refund" and keeps the button disabled until a reason is chosen. Cancelled bookings list under a year header. | Adopt the deadline beside the entry. Avoid gating on a reason and refund timing claims. |
| Viator | iOS | Cancel sheet (screen) | [screen](https://mobbin.com/screens/2abc66a2-4d44-4d03-8f17-bfa3554662b8?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Paid and refund rows with the refund in bold above the action. | Refund row carries the emphasis in our sheet. |
| Viator | iOS | Help center (flow) | [flow](https://mobbin.com/flows/06824ed7-2641-4bdc-b93e-83432f1cf15d?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Help sits in Profile and opens a searchable help centre. | Avoid: DJL has no help content source; help stays on the booking. |
| Turo | iOS | Canceling a trip (flow, 10 screens) | [flow](https://mobbin.com/flows/42f6717d-17fe-4055-ac75-a096e97f8e94?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Booked trip header shows a large pick-up to drop-off date pair joined by an arrow. "Change trip" opens an action sheet with a red "Cancel trip". After cancelling, both dates are struck through and a paragraph states the refund amount. | Adopt the large pick-up and drop-off pair for cars and struck dates as a secondary cancelled cue. Avoid hiding cancel in an action sheet and the "starts in 38 hours" relative countdown. |
| Turo | iOS | Non-refundable trips sheet (screen) | [screen](https://mobbin.com/screens/c31d1591-0c4f-467e-b4c7-26f5e1e1379b?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Within and After rows with check and cross icons. | Avoid meaning carried by icons alone; every tier row is a sentence. |
| Klook | iOS | My bookings (screen) | [screen](https://mobbin.com/screens/4444ae9a-fd89-47c2-bfb0-2721873d8807?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Per-kind glyph on each card, a date line, "Total paid", a green status line, and a quiet end-of-list marker. Tabs include "To review". | Adopt kind glyph, date line and total on every stub. Avoid the review tab (no reviews in DJL). |
| Singapore Airlines | iOS | My Trips, next trip (screen) | [screen](https://mobbin.com/screens/cdce3bb6-cb16-4b76-9d77-263212700fc6?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | "Last updated 12:26, 8 Feb 2024" under the title; the next trip is promoted above the list. | Adopt a last-checked stamp and a single "next" emphasis. |
| Singapore Airlines | iOS | My Trips empty (screen) | [screen](https://mobbin.com/screens/d88d471d-5467-4017-9091-fd8d1f1a4f95?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Tells the user "You can also swipe down to refresh" while still offering buttons. | Pull to refresh plus a visible labelled refresh action. |
| Singapore Airlines | iOS | Trip summary (screen) | [screen](https://mobbin.com/screens/2d4fcaae-4b0a-4a82-8fd6-0cbd91c56ffe?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Large times (09:25 to 17:30) with dates beneath and airport codes on a rule line. | Adopt for the flight stub. |
| Scoot | iOS | My Trips empty (screen) | [screen](https://mobbin.com/screens/c98d94a7-43fd-406e-b87d-ee15a5226d30?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | "Pull to refresh · Last updated: Jun 16 at 10:43 PM" at the top; a mascot below. | Adopt the stamp. Avoid the mascot and a full lemon-like ground. |
| IHG Hotels & Rewards | iOS | Stays (screen) | [screen](https://mobbin.com/screens/e84d2315-5b01-4d81-a46c-36d2bb39256a?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Tab label carries a count ("2 upcoming stays"). | Avoid counts: our list is paginated, so a count would be wrong. |
| Trainline | iOS | Ticket (screen) | [screen](https://mobbin.com/screens/c44adfe2-654a-49d9-84af-3fdae5518c85?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Ticket with side notches and a dashed perforation; journey times on a vertical line; "Manage my booking" with the booking reference. | Adopt the notched stub, which DJL already owns as its web ticket card. |
| Trainline | iOS | Refund overview (screen) | [screen](https://mobbin.com/screens/1650f9a6-33ae-482f-8f8e-378c7dea3ac8?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | A small ticket stub identifies the trip at the top of the refund sheet with an "Eligible for refund" badge, then a summary ending in a bold total refund, then one primary action and fine print. | Adopt the identity stub at the top of our quote sheet and the bold refund row. |
| Shangri-La Circle | iOS | Cancel reservation sheet (screen) | [screen](https://mobbin.com/screens/217e5f80-6a5d-4086-a054-60fe3ebd52cd?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Policy text and "Cancellation Penalty: There will be no charge" with No and Yes buttons. | Avoid No and Yes labels. |
| Vrbo | iOS | Cancellation policies (screen) | [screen](https://mobbin.com/screens/57662d0e-7ce7-4b29-bc93-f0ded42fa3dd?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Vertical timeline anchored on "Today" (filled dot) to the deadline to check-in (hollow dot), then Before and After rows with the property's local time noted. | Adopt: vertical tier timeline with the tier in force marked. |
| GetYourGuide | iOS | Past and canceled bookings (flow, 3 screens) | [flow](https://mobbin.com/flows/2362b3a3-f573-4553-9625-e13fcfe19f9f?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | History grouped by year with a red Canceled badge; the cancelled detail opens on "You were refunded $2.15" before any other content. | Adopt: the refund outcome leads the cancelled receipt. Avoid the "should arrive by Nov 8" estimate. |
| Airbnb | iOS | Cancelling a reservation (flow, 6 screens) | [flow](https://mobbin.com/flows/1fc3307f-6975-43c7-a067-5b35865f3dbd?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Reservation rows (Change, Cancel, Get receipt); the refund step sets "You've paid" and "Your refund" as two large figures, then a breakdown, an explanation and a black "Cancel Reservation" pinned to the bottom. A "Get support anytime" block closes the reservation page. | Adopt the two large figures and the pinned confirm. Avoid "within 10 business days". |
| Airbnb | iOS | Cancelation policy (flow) | [flow](https://mobbin.com/flows/da793adc-1939-4f78-85af-d0d7f25ac858?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Two-column rows: date and time on the left ("Before Sep 4, 7:00 PM"), outcome and sentence on the right ("Full refund"). | Adopt for tier rows. |
| Uber (structure only) | iOS | Cancel reservation sheet (screen) | [screen](https://mobbin.com/screens/452cde4a-8c5b-4df0-82d6-4f6307e7b6de?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | One sentence about the fee ("You won't be charged a cancellation fee"), then "Cancel reservation" and a black "Keep reservation". | Adopt the one-sentence tier statement above the buttons. Keep Ink on "Confirm cancellation" (see D10). |
| Rivian (structure only) | iOS | Cancel a drive (flow, 3 screens) | [flow](https://mobbin.com/flows/d40e081f-2e21-45d9-ade8-f552aab3a392?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Confirm screen pins two full-width pills at the bottom: black "Cancel reservation", outline "Keep reservation". | Adopt the symmetric action pair. |
| Lyft (structure only) | iOS | Ride history (screen) | [screen](https://mobbin.com/screens/70a9c4d6-8e37-4b3f-833d-5cda1105c610?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Heavy date headers, rows with right-aligned tabular prices, "Canceled by you" as a secondary line. | Adopt heavy section headers and right-aligned tabular totals. |
| Zomato (structure only) | iOS | Your bookings (screen) | [screen](https://mobbin.com/screens/b2da1a7b-4031-4299-88e6-4942956cd1bc?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Upcoming and history in one scroll separated by section dividers; status line in red. | Adopt one scroll with sections. Avoid uppercase tracked dividers. |
| Fresha (structure only) | iOS | Cancellation policy (screen) | [screen](https://mobbin.com/screens/533711bd-8bd8-4eec-a67d-70ff37ea5f7c?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Before and After rows with the amount you get back, and "Policy agreed by you on" a date. | Amounts on tier rows only where the server sends them (cars). |
| Too Good To Go (structure only) | iOS | Cancellation status (screen) | [screen](https://mobbin.com/screens/acfd8d83-7da5-4fee-97ba-93f70147bde6?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Three steps: request received, processed, reflected on bank account (estimated date), with "Need help?" under the card. | Adopt three-step tracker. Avoid the estimated date. |
| Vinted (structure only) | iOS | Refund progress (screen) | [screen](https://mobbin.com/screens/d17a9028-4e07-4dff-98a6-ea88a232e50c?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | "Total refund amount" first, then progress updates. | Amount first when the server has set it. |
| CRED (structure only) | iOS | My trips empty (screen) | [screen](https://mobbin.com/screens/14ae27c2-b7f7-408a-b255-a5d109923892?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Monochrome line drawing, two-line message, one black pill. | Restraint level to match: monochrome, one action, no mascot. |
| Urban Company (structure only) | iOS | Help (booking) (flow) | [flow](https://mobbin.com/flows/a4d9b68e-8488-4a92-be56-b27e2e88e09f?tab=screens&utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | A "Help" pill in the booking header leads to a hub that starts from recent bookings. | Help belongs to the booking; we keep it on the receipt. |
| ClassPass (structure only) | Web | Common questions (section) | [section](https://mobbin.com/sites/sections/6a491ca0-b5ec-43ff-8584-4d9870f881ed?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Question rows that expand in place, one open at a time, including "What happens if I cancel a reservation?". | Adopt a disclosure row that expands in place for booking help. |
| Yellowbird (structure only) | Web | How can we help (section) | [section](https://mobbin.com/sites/sections/91febe29-8dfa-4e7f-8ece-a6dba29a62c6?utm_source=claude&utm_medium=ai-assistant&utm_source_platform=mcp) | Accordion with a plus that turns into a close mark on the open row. | Icon change on expand: chevron rotation, 200 ms, reduced motion instant. |

## 5. Patterns that hold across the references

1. **Status leads.** Every strong detail page opens on the booking state (Trip.com, Agoda, Booking.com, GetYourGuide). After cancelling, the header changes to the refund state.
2. **Dates on every trip card.** Lists that work show a date range or a departure time on each card (Qantas, Booking.com, Klook, Tripadvisor). DJL's current cards show none.
3. **Kind-specific anatomy.** Flights lead with route and times, stays with check-in and check-out columns, cars with pick-up and drop-off (Singapore Airlines, Tripadvisor, Turo, Expedia car).
4. **Cancelled trips stay visible and keep their reference** in a separate group (Marriott, Booking.com, Tripadvisor, GetYourGuide).
5. **The deadline sits next to the entry point** ("Cancel for free before ..."), not only in the policy (Viator, Trip.com, Airbnb).
6. **Money before the button.** Good confirm steps show what you paid and what comes back, with the refund emphasised, then a pinned pair of actions (Airbnb, Trainline, Agoda, Navan, Tripadvisor). Weak ones use a system alert with Yes and No and no amounts (Hyatt, Marriott, Expedia car).
7. **The safe way out is a full button**, not a link: "Keep reservation", "No, go back", "Close" (Rivian, Tripadvisor, Agoda, Uber).
8. **Refund progress is a short vertical step list**, two to four steps (Trip.com, Too Good To Go, Vinted). Most add timestamps or arrival estimates; DJL has no data for either.
9. **Freshness is visible.** Airline apps print "Last updated" or "Updated just now" next to pull to refresh (Singapore Airlines, Scoot, Qantas).
10. **Help is scoped to the booking** and sits at the end of the booking page (Trip.com, Airbnb, Urban Company).
11. **Category noise to refuse:** reason surveys, cross-sell inside trips, mascots, destination photography, uppercase ribbons, relative countdowns, refund time promises.

## 6. Per-screen decisions

Common rules for every screen in this cluster: Geist only; tabular figures for every amount, date, time and reference; sentence case; lemon only for "selected or next"; Ink pill for the primary action on white; mint, amber and rose speak only about status and refund terms; 44 pt (iOS) and 48 dp (Android) minimum targets; polite live regions; reduced motion replaces movement with a crossfade or an instant change.

**Signature move for this cluster: every trip is a route.** One stub grammar for all three kinds: a left anchor and a right anchor joined by a dashed Control Border rule, with the span in the middle. Flights: origin and destination codes with duration. Cars: pick-up and drop-off counter codes with rental days. Stays: check-in and check-out days with nights. It reuses DJL's own notched fare ticket (DESIGN.md "Ticket Card"), so it is ours and not a borrowed look.

### D1. My Trips: shell, title and refresh

- Large title "My Trips" (iOS large title that collapses to inline on scroll; Android large top app bar that collapses). The "DJL Travel / Local demo" bar does not repeat on this tab; the environment label is a shell decision (open issue 9).
- Refresh: pull to refresh (`RefreshIndicator.adaptive`) plus a labelled refresh icon action in the app bar whose semantics label stays "Refresh trips". Optional caption under the title: "Updated 09:41" from the last successful list read (needs copy approval).
- First load: three skeleton stubs. Refresh with a list on screen: a 2 dp progress line under the app bar; the list stays and keeps focus and scroll position.
- Avoid the full-width outlined refresh button as the first content.
- Cited: Singapore Airlines next trip and empty, Scoot empty, Booking.com Bookings.

### D2. Grouping: Upcoming, Past, Cancelled

- One scroll with section headers, in this order: "Upcoming", "Past", "Cancelled and declined" (label to confirm, open issue 4). Headers in Geist 680, 17 pt, no counts, no uppercase.
- Tabs or segmented filters (Booking.com, Marriott, Tripadvisor, Klook) were considered and rejected: the API pages trips by booking time, newest first, so a tab can look empty while its trips sit on an unloaded page, and tabs hide the pending purchase banner context. One scroll keeps "each trip listed once" true at a glance and leaves "Load more trips" at the end.
- Rules, from server fields only: status cancelled or declined goes to the last section. Every other trip goes to Upcoming when its end date (fallback start date) is today or later, otherwise to Past (the "today" basis is open issue 2). A trip without dates goes to a final "Other bookings" section, never dropped. `cancellation_pending` stays in its date section with an amber pill.
- Sort: Upcoming by start date ascending; Past and Cancelled by start date descending.
- Cited: Qantas Upcoming, Zomato bookings, Lyft history, Marriott trips, IHG stays (counts rejected).

### D3. Trip stub card, per kind

- Anatomy: kind glyph (hugeicons stroke-rounded, 20 px, ink, no tile) and status pill on the first row; title; the route row (anchor, dashed rule with the span, anchor); one meta line; total right-aligned in Price style (tabular). Whole card is one target, Soft shadow at rest, hairline border, press scale 0.96. Accessible name in the web's pattern: "View trip: <title>, <kind> on <date>, reference <first 8 characters>".
- Hotel: anchors are check-in and check-out days ("Sat 6 Feb", "Sun 7 Feb"), span "1 night"; meta: destination · room.
- Flight: anchors are origin and destination codes (34 pt, 750, as on the web fare ticket), span is duration and stops; meta: "Depart" local date and time; title stays the carrier from `trip.title`. A return segment adds a second route row.
- Car: anchors are pick-up and drop-off counter codes, span "3 days"; meta: pick-up local date and time; title is the vehicle.
- Unknown kind: generic row with the receipt glyph, title, status and total (the contract requires tolerance).
- Status pill labels are exactly `tripStatus()`: confirmed and ticketed in mint; pending, held, cancellation pending in amber; declined and needs attention in error; cancelled neutral. A second pill carries "Refund pending" (amber) or "Refund settled" (mint).
- The first Upcoming stub is "next": a lemon disc behind its glyph. One per screen.
- Cancelled stubs: text in secondary ink (#5C5E66, AA on white), dates struck through as a second cue; "Booking cancelled" always present as text.
- Avoid photos, ratings, relative countdowns ("starts in 38 hours"), uppercase ribbons.
- Cited: Tripadvisor hotels past card, Klook bookings, Singapore Airlines trip summary, Qantas flight detail, Expedia car flow, Turo cancel flow, Trainline ticket.

### D4. Pending purchase retry on My Trips

- Above the sections: an amber panel with the exact sentence "Payment confirmation is pending. Retry to check the same purchase." and an Ink pill "Retry same purchase". Single flight: every action on the screen is disabled while it runs. On IDEMPOTENCY_CONFLICT or QUOTE_USED the list reloads once and the server message stays visible.
- No Mobbin reference covers this DJL-specific recovery; it keeps today's behaviour with the new surface.

### D5. Empty, signed out, error and session ended

- Empty: dashed Control Border outline in the shape of a stub, the exact sentence "No bookings yet. Search Hotels, Flights or Cars to plan a trip.", and optionally one Ink pill that opens Explore (new action, open issue 5). No illustration, no cross-sell, no "find your booking".
- Signed out: the inline traveler sign-in stays where the list would be.
- Error: inline error notice under the title (polite live region), last loaded list kept. Retry-After shows the shared `RetryWait` countdown and the retry stays disabled until it ends.
- Session ended: "Your session ended. Sign in again." then sign-in; no stale trips remain on screen.
- Cited: Marriott empty, Expedia empty, CRED empty; rejected Scoot, Agoda, Booking.com illustrations.

### D6. Load more

- Keep "Load more trips" as an outline pill after the last section. New trips merge into their sections; focus stays on the control's position. No infinite auto-load (behaviour and screen-reader order would change).

### D7. Trip detail and receipt

Top to bottom:

1. Navigation bar: back and the inline title "Trip receipt" (kept).
2. Header: kind glyph and trip title (Geist 720, 28 pt, balanced), status pills, and the "Refresh status" text action with its glyph directly under the status (it must wrap there at 200% text, as today). Optional "Updated 09:41" caption.
3. Route stub, larger version of D3, with kind details below it: stay times and room; flight segments as a vertical timeline (time, airport, day offset "Next day"); car counters, instructions and the deposit hold sentence.
4. Booking reference block: label "Booking reference", value in tabular slashed-zero figures, copy action (44 pt). Traveler or "Lead driver" line.
5. Payment block: "Accepted total" in Price style, the "Payment" label from the existing mapping, "Refunded" amount when above zero, the stay's pay-at-property split unchanged.
6. Refund tracker (D12, D13), only after a cancellation.
7. Cancellation block (D8, D9).
8. Booking help (D14).

- Grouped blocks replace the single key and value table. When a value wraps, the label sits above the value, so there is no ragged right column.
- The lemon status box goes. Status lives in pills.
- Back: from a fresh purchase, Back lands on the offer detail (unchanged); from My Trips, Back returns and the list reloads once.
- Avoid a sticky bottom "Cancel Booking" (Trip.com), stacked action buttons (Navan), cross-sell (Navan, Expedia).
- Cited: Trip.com cancel flow, Agoda ticket policies and flight sheet, Booking.com cancelled detail, Qantas flight detail, Airbnb reservation rows.

### D8. Cancellation terms on the receipt

- Section "Cancellation": the "Cancelling now" line with the exact strings the code builds ("Free until ...", "USD 15.00 fee until ...", "USD 15.00 late fee until ...", "Not available online"), the late-tier sentence "The free cancellation window has ended.", the ended sentence from `cancellationEndedSentence` with "Refresh status to see the current terms.", and the generic terms paragraph once.
- Visual: a vertical timeline. The tier in force gets a lemon dot with an Ink ring (the web's own cancellation timeline), later steps hollow Control Border dots, ended steps muted. Left column: date and time with the place ("Thu, Jan 7, 2027 · 10:00 (Toronto time)"); right column: the outcome sentence.
- Only steps the server gives: hotels and flights show the current tier row plus the terms; cars show the three steps their kind view already draws.
- Pending or held trips show no tier line. Tier none hides "Review cancellation".
- A watched deadline that passes while the receipt is open swaps the line for the ended sentence in place (DeadlineWatch, unchanged).
- Avoid horizontal progress bars (Agoda), icon-only meaning (Turo), supplier capitals (Hyatt).
- Cited: Vrbo policies, Airbnb policy, Fresha policy, Viator entry row.

### D9. Cancellation entry

- "Review cancellation" as a full-width outline pill at the end of the Cancellation section, directly under the "Cancelling now" line, so the cost is read before the tap. Not red, not sticky, not in an overflow menu.
- Tap requests a quote (single flight, inline progress in the button). The quote sheet opens when the quote returns. A failure stays on the receipt under the button.
- Cited: American Airlines "Review before you cancel", Viator entry row; rejected Turo action sheet.

### D10. Cancellation quote sheet

- Presentation: a modal sheet. iOS: sheet with grabber at the large detent, content height, scrolls at large text. Android: modal bottom sheet with drag handle and predictive Back. A protected surface is justified here: it is a money decision bound to one quote.
- Content order: title "Cancellation quote"; a small stub that names the trip (title, kind glyph, dates); "Fee tier" (cars); two figures, "Fee" and "Refund to original payment", the refund in Price style; one plain sentence for the tier; "Quote expires <Wed, Dec 9, 2026 · 08:47 (Toronto time)>" in the existing format, with no countdown.
- Actions pinned at the bottom, full width, stacked: Ink "Confirm cancellation", outline "Keep booking". The confirm stays Ink: the traveler asked for this quote, and DESIGN.md's Black Action Rule gives Ink to the surface's primary action.
- Keep booking, swipe down, scrim tap and Android Back all mean "Keep booking": the quote is cleared and focus returns to "Review cancellation".
- While confirming: the sheet cannot be dismissed (no drag, no scrim, Back blocked), both buttons are disabled, the confirm shows progress in place and keeps its label for screen readers.
- Quote expires while open: the actions are replaced in place by the exact sentence "This cancellation quote expired. Review cancellation again to see the current fee." and a "Review cancellation" pill that fetches a fresh quote. The sheet reads the receipt's state, never a copy, so DeadlineWatch and single flight still govern it.
- Errors: a definite failure clears the quote and shows the server message with a way back to the receipt; an uncertain one (lost connection, 5xx) keeps the quote and message and lets the traveler confirm the same quote again; CANCELLATION_DEADLINE shows the server message and the receipt refreshes to tier none; Retry-After shows `RetryWait` under the buttons.
- Avoid reason surveys (Trip.com, Viator, Turo, Agoda), Yes and No alerts (Hyatt, Marriott, Expedia car), refund time promises, "estimated" wording (our quote binds the fee).
- Cited: Airbnb cancel flow, Trainline refund overview, Agoda cancel sheet, Navan confirm sheet, Tripadvisor cancel sheet, Rivian confirm, Uber cancel sheet.

### D11. Confirm, then the cancelled state

- On success the sheet closes with the platform's dismissal, and the receipt updates in place: the status pill crossfades to "Booking cancelled" (or "Cancellation pending"), focus moves to the status, and the change is announced politely.
- No separate success sheet or celebration (Tripadvisor and Navan were considered): the receipt is the record, it saves a Done tap, and it avoids refund timing claims.
- Cancelled receipt: the route stub is muted with struck dates, the refund tracker appears above the Cancellation section, "Review cancellation" is gone, and the terms stay as the record.
- Back to My Trips: the list reloads once and the stub sits in the cancelled section.
- Cited: Navan cancelled receipt, Trip.com cancelled header, GetYourGuide refund sentence, Turo struck dates.

### D12. Refund pending

- An Ink panel with a three-step tracker derived only from server state: "Booking cancelled" (status), "Refund pending" (`refundStatus` pending), "Refund settled" (`refundStatus` settled). On Ink the current step dot is lemon; later steps are hollow at 30% white; text is white and 74% white. This follows DESIGN.md's own Ink refund-steps card.
- Show the refunded amount only when `refundedMinor` is above zero. No dates, no estimates.
- Foreground auto-refresh every four seconds while the refund is pending (unchanged); "Refresh status" stays available.
- Cited: Trip.com cancellation status, Too Good To Go, Vinted.

### D13. Refund settled

- All three steps filled; the last one carries a lemon check on Ink. The Payment block shows the server's label ("Refunded" for a full refund, "Paid" for a late-tier partial one) and the "Refunded" amount. Pill: "Refund settled" in mint.
- Motion: the step fill runs once (240 ms, ease-out) when the state changes during the session; never on first render; instant with reduced motion.
- Cited: Trip.com refund details, GetYourGuide cancelled detail.

### D14. Booking help

- A disclosure row at the end of the receipt labelled "Booking help" (48 dp, chevron rotates). It expands in place to the exact existing paragraph and the label becomes "Hide booking help". The booking reference with its copy action repeats inside the panel, since the paragraph tells the traveler to keep it handy.
- No chat, call or email cards, no "24/7", no response times, no help-centre search: the contract has no support channel.
- State-specific help lines (for example after cancelling) are a copy decision, open issue 5.
- Cited: ClassPass common questions, Trip.com customer support, Airbnb reservation page, Urban Company help; rejected Navan contact support and Viator help center.

### D15. Motion, text size and accessibility across the cluster

- Motion: trip stubs enter with a short stagger (60 ms, at most six items) on first load only, never on refresh. Status pill crossfade 200 ms. Sheet uses the platform transition. Press scale 0.96. Reduced motion: no stagger, no fill animation, crossfades only.
- 200% text: route anchors stack, labels sit above values, sheet content scrolls while actions stay pinned, pills wrap.
- Focus: after refresh, focus stays on the control that started it; after "Keep booking", on "Review cancellation"; after a confirmed cancellation, on the status.
- iOS: large titles, edge-swipe back on the receipt, sheet grabber. Android: predictive Back on the receipt and the sheet, top app bar collapse, edge-to-edge insets, 48 dp targets.

## 7. Behaviour and strings that must survive unchanged

Presentation may change; these may not.

- Strings asserted by tests or parity rules: "My Trips", "Trip receipt", "Refresh trips", "Refresh status", "Load more trips", "Retry same purchase", "Payment confirmation is pending. Retry to check the same purchase.", "No bookings yet. Search Hotels, Flights or Cars to plan a trip.", "Booking details", "Booking reference", "Accepted total", "Payment", "Refunded", "Refund pending", "Refund settled", "Cancelling now", "Cancel before", "Review cancellation", "Cancellation quote", "Fee tier", "Fee", "Refund to original payment", "Quote expires", "Confirm cancellation", "Keep booking", "Booking help", "Hide booking help", the help paragraph, "This cancellation quote expired. Review cancellation again to see the current fee.", "The free cancellation window has ended.", "Refresh status to see the current terms.", "Your session ended. Sign in again.", every `tripStatus()` label and every payment label.
- Formats: deadlines and expiry as "Wed, Dec 9, 2026 · 08:47 (Toronto time)"; amounts as "USD 132.21"; no ISO dates, no IANA zone ids, no "UTC".
- Tier rules: ended tiers worded as ended; late and none never show a free promise; pending and held show no tier line; tier none hides the cancel action.
- Single flight on refresh, quote, confirm and purchase retry; keep the quote on an uncertain cancel; release the purchase key on IDEMPOTENCY_CONFLICT or QUOTE_USED; Retry-After respected.
- Receipt Back lands on detail after purchase; My Trips lists each trip once and reloads once after returning.
- Polite live regions, focus retention, 44 pt and 48 dp targets, AA contrast, text scaling, reduced motion.

## 8. Open issues for the PM

1. Mobbin's tools have no Android platform, so no Android screen could be studied. Android choices come from Material 3 rules applied to the iOS flows above.
2. Grouping basis: the web account page counts a trip as upcoming when `startDate` is on or after the UTC date. A stay in progress would then read as Past. Proposal: end date (fallback start date) against the device's local date. Needs a decision so web and mobile agree.
3. Pagination and grouping: trips come newest-booked first, so an upcoming trip booked long ago can arrive on page two and land in Upcoming after "Load more trips". Options: keep the button (status quo) or load all pages as the web account page does. PM call.
4. Section label for declined bookings: "Cancelled and declined" is proposed; the web groups cancelled, failed and declined as closed.
5. New copy that needs approval before use: "Updated HH:MM" stamp, an empty-state action that opens Explore, an irreversibility line on the quote sheet (Tripadvisor pattern), state-specific help lines, a "Copied" confirmation for the reference.
6. Label parity, unchanged by this redesign: web says "Refunded" for a settled refund and "Confirmed" for a confirmed trip; mobile says "Refund settled" and "Booking confirmed".
7. The pending refund amount is not available: `refundedMinor` is set by the server and the quote's `refundMinor` is not kept after confirming. The tracker cannot show an amount while pending unless the API adds one.
8. Moving the quote into a sheet puts it on an overlay route. Widget finders still reach it, but integration tests that scroll the receipt to find "Cancellation quote" will need updating by the build team.
9. The "DJL Travel / Local demo" app bar on each tab and the bottom navigation belong to the shell cluster.
10. Evidence labelling: iOS `wave2ij/ios/car-book-cancel-refund/13-after-confirm-refund-pending.png` shows the settled state, not pending.
11. Geist is not bundled in the current build; both platforms render system fonts.
12. Dark appearance was out of scope for this research; the Ink refund panel needs a dark-scheme counterpart.
