# Mobile research r4: checkout and receipt

Cluster: checkout (final price review, price changed, quote expiry, traveler and lead driver details, synthetic payment choice, terms acceptance, Pay and processing, pending confirmation, declined payment, purchase conflict, uncertain outcome with retry) and the booking receipt (confirmed, pending and other statuses, returning from the receipt).

Surface mode: Operate. The traveler came to pay for one exact quote and leave with proof. Ambition here shows as precision, calm and continuity. Brand world stays "Lemon Light on Misty Water" (DESIGN.md): Ink for type and the primary action, Lemon only for selected or next, Geist only, tabular figures for every amount, time and reference, mint, amber and rose only for refund terms, fees and status.

## Method and limits

- Mobbin MCP, 16 searches on 2026-12-09 (list in the structured result and at the end of this file). Every reference below was looked at in the preview images, not summarized from metadata. Images are reference only; none is stored in the repo. All DJL layout, copy and artwork stay original.
- **No Android search was possible.** The Mobbin tools accept `platform` `ios` or `web` only. Every reference here is an iOS capture. Android decisions are translated from them through Material 3 rules (impeccable `android.md`, `adapt.native.md`): predictive Back, 48 dp targets, Material radio and checkbox, bottom sheets and snackbars only where they fit, edge-to-edge insets.
- One `search_sections` call ("travel booking checkout order summary section") returned marketing-site sections (Swap, PayPal, Stripe, Revolut). None is a native checkout, so none is cited as a reference.
- Interaction sequences come from whole flows (what the screen does after Pay, on error and at the end), not hero screens alone. Mobbin shows still frames, so timing and gestures are inferred from the frame order and the controls present; that is stated where it matters.

## The current DJL screens in scope

Code: `apps/mobile/lib/features/checkout/presentation/pages/checkout_page.dart`, `features/account/presentation/widgets/traveler_fields.dart`, `features/trips/presentation/pages/receipt_page.dart`, `shared/widgets/{travel_widgets,retry_wait}.dart`, `core/{travel_failure,retry_gate,traveler_session,app_router}.dart`.
Screenshots: `artifacts/local/native-evidence/wave2ij/ios/hotel-purchase-then-second-offer/02,03,04`, `ios/car-book-cancel-refund/05,06`, `android/purchase-uncertain-timeout-retry-same-key/02,03,05`.

| DJL state | Where in code | What it shows today |
|---|---|---|
| Requesting quote | `_quoting` | Linear progress bar ("Requesting final quote"), then the error notice and "Request fresh quote" or the kind's choose-another label |
| Quoted review | `_quoted` | H1 offer title, subtitle, "Final total" row (or Pay now / Pay at property / Stay total), kind rows, "Quote expires" row, generic terms, cancellation tier row, then H2 "Traveler details" or "Lead driver", fields, H2 "Test payment", Material dropdown "Mock payment method", consent checkbox, "Pay USD 486.00" |
| Repriced | `_repriced` notice | "New quote. The previous total was USD …" as a grey notice above the total |
| Processing | `_paying` | Same page, everything read-only, button label "Checking payment", Back held by `PopScope` |
| Pending / uncertain | `_recovery` | Grey notice "Payment confirmation is pending. Retry to check the same purchase.", pink error notice under it, black "Retry same purchase", "Accepted online total" row; 60% of the screen empty |
| Declined | `_purchase` catch | Pink error notice at the top of the page; payment choice reset to none; name and email cleared; iOS VoiceOver announcement |
| Conflict | `_conflictState` | Pink notice, black "Check My Trips", outlined "Back to results" |
| Receipt | `ReceiptPage` | App bar "Trip receipt", H1 title, status as a Lemon-filled notice, "Refresh status" text button, H2 "Booking details", label/value rows, terms, "Cancelling now", outlined "Review cancellation", "Booking help" |

### Why the current screens read as generic

1. **Stock Material chrome on both platforms.** Default app bar with a centred "Checkout" title plus a second, larger H1 below it: two titles and no hierarchy between what you buy, what you pay and what you enter. The Android capture renders Roboto and the iOS capture San Francisco: Geist, the brand face, is not loaded on mobile at all.
2. **One undifferentiated column of label/value rows.** `BookingLine` right-aligns every value, so dates with a place label wrap into three ragged lines ("Wed, Dec 9, 2026 · / 08:59 (Toronto time)"). Nothing is grouped into a card, so the eye cannot find the total, the deadline or the form.
3. **Section labels shout louder than the money.** "Traveler details", "Test payment" and "Booking details" are set near 32 pt bold, larger than "Final total USD 486.00" (body bold). The price is the least prominent number on a payment screen.
4. **Default Material form controls.** Outlined fields with floating labels sitting in the placeholder position, an M3 dropdown for a three-option choice, a `CheckboxListTile` with a wide gutter. On iPhone this reads as "ported from Android"; on Android it reads as the Flutter template.
5. **The Pay action scrolls away from the total.** Pay sits at the end of a long document; the total is only visible again inside the button label. No persistent summary while the traveler fills the form.
6. **Notice soup.** States are expressed as stacked rounded boxes (grey pending box above a pink error box), and the recovery state replaces the whole page with them, leaving most of the screen empty and losing what is being paid for.
7. **Brand rules broken where they matter.** The receipt's "Booking confirmed" / "Ticket issued" notice is filled Lemon. Lemon means selected or next (One Lemon Rule); a confirmed status is a success signal (mint, Money Signal Rule).
8. **Duplicated cancellation wording.** The generic terms sentence and the "Cancellation" row restate the same fee one line apart.
9. **The booking reference is a plain row value.** No tabular or slashed-zero numerals, no visual weight, nothing that says "this is your proof".
10. **No state continuity or motion.** Quote, processing, recovery and receipt swap abruptly; nothing ties the checkout summary to the receipt that replaces it.

## Behaviour that must survive (presentation may change, these may not)

Exact copy (parity-tested with web and the API, decisions 13, 19, 24, 29, 40 and others):

| Context | Exact text |
|---|---|
| Lead driver missing | "Enter the lead driver's name as it appears on their licence." |
| Lead driver invalid | "Enter the lead driver's name as it appears on their licence (up to 80 characters)." |
| Traveler name short / long / hidden characters | "Enter at least 2 characters for the traveler name." / "Use 90 characters or fewer." / "Remove line breaks and hidden characters from the name." |
| Contact email | "Enter a contact email like name@example.com, or leave it blank." |
| Field labels and helpers | "Traveler name (optional)", "Lead driver name", "Contact email (optional)", "As shown on the travel document", "As written on the driver's licence" |
| Quote expiry | "Quote expires" + "Wed, Dec 9, 2026 · 08:59 (Toronto time)" (weekday, date · 24-hour time, place label; never UTC, ISO or 12-hour) |
| Repriced | "New quote. The previous total was USD 486.00." |
| Consent | "I accept the total of USD 486.00 and the booking terms." |
| Pay | "Pay USD 486.00"; in flight "Checking payment"; step-up "Complete test verification" |
| Test payments | "Approved test payment", "Declined test payment", "Test payment with verification"; group label "Mock payment method" |
| Expired | "This offer expired. Request a fresh quote or choose another offer." + "Request fresh quote" |
| Price changed (server) | "The price changed. Review a fresh quote before you pay." |
| Declined | "The test payment was declined. Choose another test payment and try again." |
| Step-up | "Complete mock payment verification to continue." |
| Pending / uncertain | "Payment confirmation is pending. Retry to check the same purchase." + "Retry same purchase" (in flight "Checking purchase") + "Accepted online total" |
| Correcting a pending purchase | "Correct the traveler details, then retry the same purchase." |
| Conflict | "This quote belongs to a booking. Check My Trips." / "This checkout already has a booking. Check My Trips." + "Check My Trips" + "Back to results" |
| Unavailable | "This offer is unavailable. Go back to choose another." + "Choose another room" / "Back to flight search" / "Back to car search" |
| Retry-After | "Try again in 12 seconds." (polite live region "Retry paused") |
| Session ended | "Your session ended. Sign in again." |
| Receipt statuses | "Booking confirmed", "Ticket issued", "Booking confirmation pending", "Ticket issuance pending", "Rental confirmation pending", "Booking under review", "Booking declined", "Booking cancelled", "Cancellation pending", "Booking needs attention" |
| Receipt money | "Accepted total" / "Accepted online total", "Pay at property", "Payment" (Paid, Authorized, Declined, Authorization released, Refunded, No payment collected, Pending, Awaiting update), "Refunded", "Refund pending", "Refund settled" |
| Receipt cancellation | "Cancelling now", "Free until …", "USD 25.00 fee until …", "USD 15.00 late fee until …", "Not available online", "The free cancellation window has ended.", ended sentences ("Free cancellation ended at …" / "The cancellation deadline passed at …" + "Refresh status to see the current terms.") |

Rules:

- Single flight: one purchase in flight; Back (app bar, Android system Back and predictive Back, iOS edge swipe) is held while it is (decision 20).
- Purchase key: kept while the outcome is uncertain (lost connection, 5xx, 401, 403); released on `IDEMPOTENCY_CONFLICT` and `QUOTE_USED`, which end the page in the terminal state with no quote, no Pay and no retry (decisions 23, 24, 29). An uncertain outcome never offers a different payment or a new key.
- Decline resets the payment choice to none and clears name and email; step-up swaps the Pay label.
- A watched instant (quote expiry or the tier's deadline) expires the quote in place, without movement, and shows the ended tier until a fresh quote (decisions 8 to 10, 22).
- The summary follows the quote, never the offer read when the page opened; late and none tiers hide the generic terms (decision 9).
- The receipt replaces every checkout route: Back from the receipt lands on the offer details, a second Back on results with no checkout (decision 20). The receipt refreshes every 4 s while pending and in the foreground.
- My Trips lists each trip once.
- Retry-After blocks the retry control and shows the countdown.
- Session end clears everything entered for that account; the page stays and shows sign-in (decision 15).
- Polite live regions for status and wait text, iOS announcements for decline and conflict, focus kept on the control that triggered a change, text scaling to 200%, 44 pt / 48 dp targets, AA contrast, reduced motion.

Contract truth (packages/contracts/openapi.json v1.2.2): `Quote` carries only `id, offerId, currency, totalMinor, expiresAt, terms, details.cancellation`. `Offer` carries `baseMinor`, `taxMinor`, `propertyFeeMinor`, `unitMinor`. `Trip` carries `status, supplierStatus, paymentStatus, riskStatus, totalMinor, refundedMinor, version, terms, details` (passengerName, refundStatus, cancellation, capabilities). `CancellationStatus` is `tier, feeMinor, deadlineAt, lateFeeMinor` (cars). No ratings, reviews, counts, maps, photos of the counter or a "next tier" beyond `lateFeeMinor` exist in the contract, so none appear.

## Citation table

All references are iOS (Mobbin has no Android platform). "Flow" links open the whole journey; "screen" links open one frame.

| App | Platform | Flow / screen | Link | Observation | Decision for DJL |
|---|---|---|---|---|---|
| Airbnb | iOS | Flow: Booking a home (request to book summary) | [flow](https://mobbin.com/flows/5b91784c-84a8-41e5-9f29-138275095d5f) | One scrolling review page. A bordered summary card at the top holds the listing thumbnail, trip details with a Change pill, total with a Details pill and the free-cancellation line. Below it, one tappable row each for when you pay, payment method and profile. A floating pill scrolls to the final review. The card-details step opens as a sheet with Cancel and Done. | Adopt the single-page review with an identity card at the top that states what, when and how much in one block. Avoid the rating line in the card (no ratings in our contract) and the floating scroll pill (our Pay must sit with the total). |
| Airbnb | iOS | Flow: Booking a stay (pending outcome) | [flow](https://mobbin.com/flows/d871944b-0d2f-4c69-a4cb-1302e47d0163) | Price details, due-now split and pay-with options; cancellation policy and a dated note that the booking is not confirmed yet above the legal text and the primary action. After submit, a full-screen pending page with the booking card carrying a pending tag and a single acknowledgement button. | Adopt the pending outcome as a calm status page that keeps the booked card in view. Avoid a dismiss-only button for DJL pending: our pending state must offer "Retry same purchase". |
| Airbnb | iOS | Screen: payment method updated in checkout | [screen](https://mobbin.com/screens/0068a3ef-3af5-4e16-8676-e5eb3617d059) | Payment method chosen inline as radio rows inside the checkout card, confirmed with a small transient toast; total and price breakdown stay below. | Adopt inline radio rows for a short list of methods. Avoid the toast: a selection that changes what Pay does is visible on the row itself. |
| Expedia | iOS | Flow: Book a hotel (processing) | [flow](https://mobbin.com/flows/7d8fd010-ac36-4350-bdcb-b76312c30d59) | Secure checkout stacks hotel card, price details, traveler form and a mandatory insurance yes/no; after Complete booking a blank page with a spinner asks the traveler not to refresh or go back. | Adopt the honest "in progress" message. Avoid the blank takeover (the traveler loses what is being paid) and the upsell and praise banners. DJL keeps the checkout visible, read-only, with progress inside the Pay pill, and holds Back instead of asking the traveler not to use it. |
| Expedia | iOS | Flow: Booking a hotel / screen: confirmed | [flow](https://mobbin.com/flows/0604522d-ab56-4dcc-8900-80149c5320c3), [screen](https://mobbin.com/screens/ba0d13a0-3c1e-4893-b447-3ffa2e98810c) | Confirmation is a terminal page inside the checkout modal: a big confirmed headline, itinerary number and contact email as two rows, one primary action to view the trip, a close X instead of Back. | Adopt the terminal nature: checkout never reappears after a booking (matches decision 20). Avoid a separate confirmation page: DJL's receipt is the trip page itself, so it opens directly with the status as its headline. |
| Booking.com | iOS | Flow: Booking a property | [flow](https://mobbin.com/flows/4b416fa8-669a-410e-a2d5-f76b3e588874) | A sticky footer on every checkout step: a refund-terms line with a check, the total with a taxes-included note, and the step's action. Payment step asks when to pay, then shows card tiles; the confirmation page closes with Done. | Adopt the sticky pay dock: total plus the one-line cancellation state above the action, on every checkout state. Avoid the multi-step "Next step" wizard: DJL checkout has two optional fields, one choice and one consent, so one page is faster. |
| Booking.com | iOS | Flow: Booking a car (awaiting confirmation) | [flow](https://mobbin.com/flows/0b2907c9-62ea-4197-a296-79113439ae9f) | After paying, the confirmation page opens as "awaiting confirmation" with a two-step vertical progress: booking received (done) and supplier confirming (in progress, with a sentence on what happens if it takes too long). Car, times and pick-up place sit below. Cross-sell follows. | Adopt the two-step progress for DJL pending trips, driven only by contract fields (`paymentStatus`, `status`), with existing labels. Avoid the cross-sell and loyalty blocks. |
| Booking.com | iOS | Screen: your booking is confirmed | [screen](https://mobbin.com/screens/7e4cf245-d3db-442c-8b06-b38732818a96) | Status word above a big headline; a bordered block with confirmation number and PIN, each with a copy icon; a summary card with the dated free-cancellation line in the attraction's time zone. | Adopt: status as headline, reference in its own bordered block with tabular numerals, cancellation line with place label. Copy-to-clipboard is a proposal for the PM (new affordance, no new data). |
| Booking.com | iOS | Screen: inline field validation | [screen](https://mobbin.com/screens/43375562-8f74-4d40-8283-0041c755c727) | Label above each field; an empty required field gets a red border, a trailing alert icon and a short instruction under it; a valid field gets a check. Sticky total and action stay below the form. | Adopt label-above fields, red border and the instruction under the field, sticky dock under the form. Avoid the green valid checks (noise; mint is reserved for terms and status) and asterisks. |
| Booking.com | iOS | Screen: manage booking and cancellation policy | [screen](https://mobbin.com/screens/c9608368-ab2d-4e28-9821-5d9490bc6a3e) | Manage actions as two text rows with icons, then cancellation policy as a short dated sentence, then the price block. | Adopt the order on the receipt: what you can do, what cancelling costs now, then money. |
| Agoda | iOS | Flow: Book a flight | [flow](https://mobbin.com/flows/3a13650e-04d4-41ea-8ea7-d40b99465aea) | Passenger form with a saved-passenger prefill, a ticking urgency timer bar, a sticky price with struck-through original price and Continue; payment step with saved card, a box naming the email that will get the confirmation and a full-width Pay now. | Adopt the prefill control placed at the top of the traveler section. Avoid the countdown bar and urgency copy, struck-through prices (reads as a discount even when a price rose) and the add-on upsell step. |
| Agoda | iOS | Screen: booking detail, cancellation policy tab | [screen](https://mobbin.com/screens/f4d5f2c3-38fd-499f-8991-9dbda395390b) | Cancellation tiers as a vertical rule: the current free tier and its end time on a coloured rule with the local zone named, the next tier on a grey rule; payment information block underneath. | Adopt the "now" tier as a ruled block with the place-labelled deadline. Show a next tier only when the contract has it (car `lateFeeMinor`); never invent one for hotels and flights. |
| Agoda | iOS | Screen: booking confirmed (flight) | [screen](https://mobbin.com/screens/ccfd1301-878d-4659-af3b-994bedebba8a) | Status pill above the route, passenger count, booking id with a copy icon; flight card with times; manage and resend actions. | Adopt the status pill above the title. Avoid the mascot illustration. |
| Navan | iOS | Flow: Booking a hotel room | [flow](https://mobbin.com/flows/10026c27-a4f1-438b-812c-5ebe08b0e316) | Checkout as numbered sections that collapse to a check when done; the hotel cancellation policy drawn as a two-node timeline (fully refundable until a dated time, then partial or full charge); summary of charges with a "due now" line; confirmation as a card over the trip hero with view, share and add actions. | Adopt the tier timeline language for the cancellation block (one node for "now", a second only when known). Avoid numbered accordions: they hide our short form behind taps. |
| Turo | iOS | Flow: Book a car | [flow](https://mobbin.com/flows/407d1021-4615-4fb8-ace1-c6ec6c9b3648) | One checkout page: rate choice as radio cards, summary, when to pay, a payment method row with an Update pill, and an explicit checkbox agreeing to pay the total shown as the last item right above a sticky total + Continue. After booking, a booked page with next steps as a checklist and a close X. | Adopt the explicit consent checkbox as the last scroll item directly above the pay dock: the closest match to DJL's required consent. Avoid the next-steps checklist: DJL has no post-booking tasks in the contract. |
| Klook | iOS | Flow: Book a hotel | [flow](https://mobbin.com/flows/fe66fc74-62f6-415a-b9e5-bba2e0ba15d1) | Sticky bottom bar with total, a "price summary" disclosure and Pay now; guest info section with a "Select" prefill action in its header; a passive terms line above the pay bar. Scarcity banner on every step. | Adopt the prefill action in the section header ("Use saved details"). Avoid scarcity banners and the passive agreement line (DJL needs the explicit checkbox). |
| Klook | iOS | Screen: booking confirmed | [screen](https://mobbin.com/screens/a5e505b6-a5e7-40fb-bf6f-f74349bcfc33) | Order number with copy in the nav bar, the confirmed status in green, amount paid with payment details, action pills, then dated refund and change deadlines with the UTC offset. | Adopt confirmed status in the success colour (mint), paid amount right under it. Avoid UTC offsets (DJL rule: place label, never UTC). |
| Shopee | iOS | Flow: Book a hotel / screen: checkout timer | [flow](https://mobbin.com/flows/46f48f09-92b2-4259-9b39-a9d9a8c8feae), [screen](https://mobbin.com/screens/a39bcb4f-58e8-4a4f-8a1a-22db7f3d34e4) | A red full-width bar counting down the minutes to complete payment; total repeated in a sticky footer beside Pay Now. | Avoid ticking countdowns: they add urgency, move every second (checkout must not move on its own) and flood screen readers. DJL keeps the fixed expiry timestamp. |
| Trainline | iOS | Screen: payment, price locked until | [screen](https://mobbin.com/screens/d298edad-9a0e-4d99-9678-c887964f0acf) | A calm tinted info row inside the journey card: price and seats are held until a stated clock time today. No timer. | Adopt: the quote expiry as a quiet, tinted "held until" row attached to the total, using DJL's exact "Quote expires … (Toronto time)" text. |
| Trip.com | iOS | Screen: awaiting payment | [screen](https://mobbin.com/screens/84750f70-6110-4a28-b360-45fc750051c0) | Status headline on a colour band; a pay-before time to keep the price with a small countdown inside the pay button; total and change and cancellation policies below. | Adopt the idea of stating the hold time next to the total. Avoid the countdown inside the button. |
| Trip.com | iOS | Screen: hotel booking confirmed | [screen](https://mobbin.com/screens/5def65c6-c26b-4a3d-adee-083b6d448839) | the confirmed status as the page headline, then paid amount, then the free-cancellation deadline with a hotel-local-time label, then property and stay dates; sticky cancel and options buttons. | Adopt the order: status, paid amount, cancellation deadline with place label, trip facts. Avoid the sticky destructive button: DJL's "Review cancellation" stays in the cancellation block. |
| Tripadvisor | iOS | Screen: you're all set | [screen](https://mobbin.com/screens/b8fde94c-e6f3-4836-b357-0eaaf7608ba7) | A sheet over the hotel photo: small success check, short headline, confirmation number row, check-in and check-out side by side, address, one dark pill to the bookings list. | Adopt the restrained success moment (one small mark, no confetti) and check-in / check-out as a two-column pair. |
| Tripadvisor | iOS | Screen: booking details, payment | [screen](https://mobbin.com/screens/88420983-0382-4a23-84a3-ec47533e44f0) | Traveler, cancellation offer, payment details (total and masked card) and plain underlined action links at the end. | Adopt plain text actions for secondary receipt actions ("Booking help"). |
| Fly Delta | iOS | Flow: Booking a flight / screen: purchase confirmation | [flow](https://mobbin.com/flows/ded405c4-e4ef-41b6-9045-57c674d4ca12), [screen](https://mobbin.com/screens/3f257054-d77e-4381-b072-2f4bcf56561d) | Fare rules as plain links beside the total; Buy now; confirmation with confirmation and ticket numbers above a boarding-pass style flight strip, then the total breakdown. | Adopt the ticket-strip for the flight receipt facts. Avoid all-caps labels (DJL Sentence Case Rule). |
| Scoot | iOS | Flow: Adding passenger details | [flow](https://mobbin.com/flows/5c7aa321-7ea5-4802-84de-95dfd6e75dab) | Total pinned in a pill at the top of every passenger step; a review page with flights, fare lines and total amount before Next. | Adopt "total always visible". Avoid the uppercase headings and mascot. |
| Vrbo | iOS | Flow: Book a unit | [flow](https://mobbin.com/flows/d977b0d0-e507-4751-8385-12d0b3b8d274) | Price details with a tooltip for charges at the property; payment form; dated refundable line; a long legal paragraph right above Complete booking. | Adopt: amounts due at the property sit inside the price block with their own line (matches DJL "Pay at property"). Avoid long legal text above the action. |
| IHG Hotels & Rewards | iOS | Screen: review your reservation | [screen](https://mobbin.com/screens/c22fe527-84d9-4cb4-9f48-1e3f358f3355) | A short agreement line, then a full-width button whose label carries the exact total and currency. | Adopt the total inside the action label (DJL already says "Pay USD 486.00"). |
| Peerspace | iOS | Screen: booking update with new price | [screen](https://mobbin.com/screens/28471a72-c525-4aa1-ad10-766ecc730cd5) | Original price, new price and difference as three explicit rows above the new total and the amount already paid. | Adopt: a changed price is stated next to the total it changed, not in a banner far above. DJL keeps its sentence "New quote. The previous total was …" attached to the total row in the amber status style. |
| Viator | iOS | Screen: payment failed | [screen](https://mobbin.com/screens/17684d4a-0325-4e1b-b93d-d591346f82e9) | A red-ruled banner at the top of the payment step says payment failed and to try another method; the payment form stays in place underneath. | Adopt the decline message anchored to the payment group, with the group still on screen. |
| Fresha | iOS | Screen: card could not be processed | [screen](https://mobbin.com/screens/947d3974-4e93-4fb4-9b81-8f7affad0699) | A red toast-like banner under the status bar; the review page, payment row with Edit and a sticky total + Pay now remain. | Adopt "the page stays, only the message is new". Avoid a dismissible floating toast for a decline (it can be missed and is not a live region by itself). |
| Zomato | iOS | Screen: payment failed with refund note | [screen](https://mobbin.com/screens/2225c0f4-21e4-4ebb-a71f-1cf8aa070700) | A bottom sheet over the dimmed order: failed amount, a sentence about money possibly deducted and its refund, retry and "another method" buttons. | Adopt keeping the amount in the failure message. Avoid "try another payment method" for an uncertain outcome: in DJL that would mint a new purchase; only "Retry same purchase" is allowed. |
| MoonPay | iOS | Screen: order pending status | [screen](https://mobbin.com/screens/f5692db8-3524-4280-a7d7-cc85875837de) | Amount at the top, a status card with a three-step vertical timeline (pending, processing, updating) timestamped, and a line saying the screen can be closed. | Adopt a status card with a short vertical progress for pending trips on the receipt. Avoid "you can close this screen" during a DJL in-flight purchase (Back is held then). |
| Woolworths | iOS | Screen: processing your payment | [screen](https://mobbin.com/screens/8ae243ae-3923-48af-8d61-5c130a89a964) | A centred dialog with a spinner over the dimmed checkout; total and Place order still visible behind it. | Avoid the modal dialog; adopt the idea that the order stays visible behind the progress. |
| Klook | iOS | Screen: processing payment | [screen](https://mobbin.com/screens/dea3bd68-c872-41ca-a444-acd88252b431) | Grey full-screen wait with three dots and a request not to leave the page or quit. | Avoid. |
| Zocdoc | iOS | Screen: similar appointment already booked | [screen](https://mobbin.com/screens/3ae545ce-a65f-457d-b54d-a2fc387d9952) | A sheet that names the existing booking in a card and offers replace or continue anyway. | Adopt a dedicated, calm state for "this already has a booking". Avoid "continue anyway" (DJL never buys again from this page) and any card of the existing booking (the 409 response does not carry it). |
| Monzo | iOS | Screen: is this a duplicate payment? | [screen](https://mobbin.com/screens/1c92a28d-dd97-441d-8402-1d86460ed5a5) | Amount and earlier payment time named; Cancel is the primary, continue is secondary. | Adopt "the safe action is primary": "Check My Trips" is the Ink pill, "Back to results" secondary. |
| Trainline | iOS | Screen: something went wrong, retry | [screen](https://mobbin.com/screens/9ee5ddc8-c92d-4bd6-8db4-0d3e72f7c367) | A sheet with a plain-language apology and one Retry button; the ticket stays visible behind. | Adopt one retry action. Avoid the sheet: DJL's uncertain state is a page state that survives app restarts and appears in My Trips. |
| Taco Bell | iOS | Screen: payment method not added | [screen](https://mobbin.com/screens/b22de163-6e2e-4cfc-99eb-cc34c3c5021c) | A sheet says the method did not add and explicitly that no charge was made. | Adopt: say plainly what did and did not happen to money. DJL's existing copy does this for decline; no new claim is added for uncertain outcomes (the money state is unknown). |
| Glovo | iOS | Screen: select payment method sheet | [screen](https://mobbin.com/screens/3e19608e-a585-40b1-b6f2-cd9aefc811aa) | Bottom sheet, title, radio rows with brand marks, add-card rows. | Avoid a sheet for three synthetic outcomes; adopt the radio row anatomy inline. |
| Careem | iOS | Screen: select payment method with confirm | [screen](https://mobbin.com/screens/f641a718-b5dd-4f06-9621-0d21c1acce6b) | Radio rows grouped into wallet, cards and cash with a Confirm button in the sheet. | Avoid the extra Confirm step. |
| Turo / Fresha | iOS | Payment method row with Update or Edit | [Turo flow](https://mobbin.com/flows/407d1021-4615-4fb8-ace1-c6ec6c9b3648), [Fresha screen](https://mobbin.com/screens/947d3974-4e93-4fb4-9b81-8f7affad0699) | When a method is already chosen the checkout shows one compact row with a trailing Update or Edit pill. | Considered and rejected for DJL: with three synthetic outcomes and a decline that clears the choice, all three rows stay visible inline. |
| StubHub | iOS | Screen: minutes to complete purchase | [screen](https://mobbin.com/screens/55905fcb-688e-42b9-b0b7-d8a4c0830cf7) | A dialog announcing a 10-minute hold with a flip-clock countdown pinned above the page. | Avoid. |
| eBay | iOS | Screen: offer expires timestamp | [screen](https://mobbin.com/screens/a934505e-f64b-400d-9ab4-b59d1ecb5acb) | Expiry as a plain dated line with seconds and zone among the offer facts. | Adopt the plain dated line; DJL's format drops seconds and uses a place label. |
| GOAT | iOS | Screen: offer updated dialog | [screen](https://mobbin.com/screens/d357f8d2-9d80-46b4-9b9e-8e258228bdcf) | A blocking alert tells the user the offer amount and expiry changed. | Avoid modal alerts for price or expiry changes; state them inline next to the total. |
| Singapore Airlines | iOS | Screen: confirm email mismatch | [screen](https://mobbin.com/screens/434c99c4-edb3-4973-82d7-95716c5ced0b) | Red field fill and a sentence directly under the field. | Adopt the message under the field; DJL uses a red border with a soft ring rather than a filled field (DESIGN.md form validation). |
| Weverse | iOS | Screen: name must match passport helper | [screen](https://mobbin.com/screens/f27f5206-6a69-440a-8af1-2e5afeef6b7a) | Helper text under the name field states the document rule before any error. | Adopt: helper under the field ("As shown on the travel document", "As written on the driver's licence"), replaced by the error when there is one. |
| GetYourGuide | iOS | Screen: need to make a change | [screen](https://mobbin.com/screens/98dd47bd-f77d-41fd-850b-2ac2f0b5fc90) | Payment info card (price, paid date), then a card that states the dated free-cancellation rule above reschedule and cancel rows. | Adopt the money card followed by a cancellation card whose first line is what cancelling costs now. |
| Tock | iOS | Screen: reservation confirmed | [screen](https://mobbin.com/screens/30629f52-becc-4ead-9170-4d0fe7867819) | Confirmed headline with a small check and the confirmation code under it, a booking card, a modify pill, then the cancellation policy in a muted panel. | Adopt the code directly under the status headline. |
| World of Hyatt | iOS | Screen: hotel confirmation | [screen](https://mobbin.com/screens/da3decc9-dd5e-409d-8bec-e36ba950c17f) | A large property photo, address, check-in and check-out rows, an action row (map, call, add, share), billing summary. | Avoid the map and call actions: the contract has no coordinates or phone numbers. |

## Patterns across the references (and DJL's answer)

1. **One page, one dock.** The strongest booking checkouts (Airbnb, Turo, Booking.com, Klook) keep the total and the primary action in a sticky dock while the page scrolls. Wizards (Agoda, Navan, Viator) exist for long passenger forms; DJL's form is two optional fields, so it is one page.
2. **Identity card first.** The thing being bought sits in one card at the top with dates and cancellation state (Airbnb, Trip.com, Tripadvisor).
3. **Expiry as a fixed time, not a clock.** Calm products state the hold time (Trainline, eBay); aggressive ones tick (Shopee, Agoda, StubHub, Klook). DJL states the time.
4. **Price change beside the total.** Peerspace shows old and new together; banners and modals elsewhere (GOAT) interrupt.
5. **Failure keeps the context.** Good failures leave the page and the amount in place and put the message at the failing part (Viator, Fresha, Epidemic Sound); weak ones take over the screen (GoPay, Cash App, talabat).
6. **Processing keeps the context.** Takeovers (Expedia, Klook, UNIQLO, StubHub) hide what is being paid; DJL keeps the page read-only with progress inside the Pay pill.
7. **Pending as a progress story.** Booking.com cars and MoonPay show what is done and what is still happening as a short vertical timeline.
8. **Confirmation is terminal.** Expedia, Booking.com, Turo and Navan close the checkout instead of going back into it; DJL already replaces checkout with the receipt (decision 20).
9. **Status is the headline, the reference is the proof.** Booking.com, Trip.com, Tock and Agoda lead with the status and put the code right under it, often with copy.
10. **No pressure tactics in DJL.** Scarcity banners, praise banners ("good taste"), insurance and loyalty upsells and cross-sell appear in most travel references; none has a place in DJL (no data supplies them, and DESIGN.md bans invented claims).

## Per-screen decisions

Shared anatomy for every checkout state, top to bottom:

- **Navigation bar.** iOS: inline title "Checkout" with the system back chevron and edge swipe; Android: M3 small top app bar with Back arrow and predictive Back. No second H1 repeating the screen name.
- **Trip card.** The offer title (Geist 20 / 680, wraps), subtitle, and the kind's key facts as two-column pairs (check-in | check-out; depart | arrive; pick-up | drop-off), each value with its place label on its own line (label above value, never a right-aligned three-line wrap). Hotel photo only when the catalog supplies a permitted asset; otherwise no thumbnail and no placeholder icon tile. 20 pt radius card on paper, hairline, no shadow at rest.
- **Price block.** "Final total" as the largest number on the page (Geist 32 / 760, tabular, Ink); hotel pay-now / pay-at-property / stay total as three tabular lines inside the block; car deposit line plus its "not charged online" note. The "Quote expires …" row lives inside this block as a Muted, 14 pt radius "held until" row with a clock glyph. Concentric radii: 20 pt card, 12 pt inner rows at 8 pt inset.
- **Cancellation block.** One ruled "now" block: the tier line ("Free until …" or "USD 25.00 fee until …"), with a mint rule for free, amber for fee and late, neutral for none. The generic terms sentence sits under it only when decision 9 allows; never both the sentence and a restating row.
- **Traveler or lead driver section.** Section title at 17 / 650 (not a 32 pt heading), "Use saved details" as a text action in the section title row (Klook, Agoda). Labels above fields, 14 pt radius fields with Control Border, helper under the field, error replaces the helper.
- **Test payment section.** Group label "Mock payment method", three inline rows.
- **Consent row.** The last scroll item, full-width tappable (min 44 pt / 48 dp), 6 pt radius checkbox, exact sentence with the tabular total.
- **Pay dock.** Pinned to the bottom safe area: left, the total (tabular, 20 / 720) with the cancellation state in one short line under it; right or full width, the Ink pill "Pay USD 486.00". White surface, hairline top and a soft ink shadow (shadows over borders). When the keyboard is open or text scale exceeds about 1.5, the dock unpins and renders in document flow after the consent row (mobile.md: large-text checkout keeps document flow above the keyboard). Semantics order: consent before Pay.

### 1. Checkout, requesting the final quote

- References: Airbnb's summary card renders before the price details settle ([flow](https://mobbin.com/flows/5b91784c-84a8-41e5-9f29-138275095d5f)); Expedia's blank spinner page is the anti-pattern ([flow](https://mobbin.com/flows/7d8fd010-ac36-4350-bdcb-b76312c30d59)).
- Decision: render the trip card immediately from the offer; the price block shows a skeleton (two bars, no shimmer under reduced motion) with the existing semantics label "Requesting final quote". Dock shows the Pay pill disabled with no amount until the quote arrives. Never show the offer's total as if it were the quote.

### 2. Checkout, final price review (quoted)

- References: Booking.com sticky dock ([flow](https://mobbin.com/flows/4b416fa8-669a-410e-a2d5-f76b3e588874)), Airbnb identity card ([flow](https://mobbin.com/flows/5b91784c-84a8-41e5-9f29-138275095d5f)), Vrbo charges at the property ([flow](https://mobbin.com/flows/d977b0d0-e507-4751-8385-12d0b3b8d274)), IHG total in the action ([screen](https://mobbin.com/screens/c22fe527-84d9-4cb4-9f48-1e3f358f3355)).
- Decision: the shared anatomy above. The total in the price block and in the dock are the same quote value; when the quote changes they crossfade (150 ms), never roll through intermediate numbers. No base / tax breakdown: the quote has no breakdown, and the offer's `baseMinor` / `taxMinor` would be wrong after a reprice (see open issues).

### 3. Price changed

- References: Peerspace old / new beside the total ([screen](https://mobbin.com/screens/28471a72-c525-4aa1-ad10-766ecc730cd5)); GOAT's blocking dialog is the anti-pattern ([screen](https://mobbin.com/screens/d357f8d2-9d80-46b4-9b9e-8e258228bdcf)); Agoda's struck price reads as a discount ([flow](https://mobbin.com/flows/3a13650e-04d4-41ea-8ea7-d40b99465aea)).
- Decision: the repriced sentence "New quote. The previous total was USD …" sits directly under the total inside the price block on Warning Surface with an amber rule and an info glyph, announced politely. No strike-through. A server `PRICE_CHANGED` refusal clears the quote: the price block returns to its empty state with "The price changed. Review a fresh quote before you pay." and "Request fresh quote" takes the dock's place.

### 4. Quote expiry and expired quote

- References: Trainline "held until" row ([screen](https://mobbin.com/screens/d298edad-9a0e-4d99-9678-c887964f0acf)), eBay dated expiry ([screen](https://mobbin.com/screens/a934505e-f64b-400d-9ab4-b59d1ecb5acb)); Shopee, Agoda, StubHub and Klook countdowns are the anti-pattern ([Shopee](https://mobbin.com/screens/a39bcb4f-58e8-4a4f-8a1a-22db7f3d34e4), [StubHub](https://mobbin.com/screens/55905fcb-688e-42b9-b0b7-d8a4c0830cf7), [Klook](https://mobbin.com/screens/0d92fcbd-a06c-448e-b572-7fb7a3a54062)).
- Decision: "Quote expires Wed, Dec 9, 2026 · 08:59 (Toronto time)" as a static Muted row in the price block. No countdown, no colour change as it nears. At the watched instant the block swaps in place (no scroll, no movement): the total and Pay leave, the message "This offer expired. Request a fresh quote or choose another offer." takes focus as an alert, the ended tier renders in the cancellation block, and "Request fresh quote" is the dock action.

### 5. Traveler details and lead driver, inline validation

- References: Booking.com label-above and under-field errors ([screen](https://mobbin.com/screens/43375562-8f74-4d40-8283-0041c755c727)), Weverse helper rule ([screen](https://mobbin.com/screens/f27f5206-6a69-440a-8af1-2e5afeef6b7a)), Singapore Airlines message under field ([screen](https://mobbin.com/screens/434c99c4-edb3-4973-82d7-95716c5ced0b)), Klook / Agoda prefill in the section header ([Klook flow](https://mobbin.com/flows/fe66fc74-62f6-415a-b9e5-bba2e0ba15d1)), Turo driver step ([flow](https://mobbin.com/flows/407d1021-4615-4fb8-ace1-c6ec6c9b3648)).
- Decision: replace Material floating-label outlined fields with brand fields: 14 / 600 label above, 52 pt tall field, 14 pt radius, Control Border; focus 2 pt Ink ring; error = Error border + 4 pt soft Error ring + 14 / 560 message with an alert-circle glyph under the field, replacing the helper (exact FieldRules sentences). Message rises 4 pt in about 200 ms, exits in 120 ms, fades only under reduced motion. First invalid field takes focus. Cars: "Lead driver" title, "Lead driver name" required (no "(optional)"), 80-character limit. Keyboard: Next from name to email, Done on email; autofill hints kept.

### 6. Test payment choice and step-up

- References: Airbnb inline radio rows ([screen](https://mobbin.com/screens/0068a3ef-3af5-4e16-8676-e5eb3617d059)); sheets in Glovo and Careem are the heavier alternative ([Glovo](https://mobbin.com/screens/3e19608e-a585-40b1-b6f2-cd9aefc811aa), [Careem](https://mobbin.com/screens/f641a718-b5dd-4f06-9621-0d21c1acce6b)).
- Decision: an inline grouped list of three rows under "Mock payment method": iOS rows with a trailing Ink checkmark, Android rows with an M3 radio themed Ink; selected row on Muted. Each row min 44 pt / 48 dp. No card art, no brand marks (synthetic only). After a decline no row is selected (behaviour) and the group shows the decline message on top. Step-up: an info-tone note "Complete mock payment verification to continue." inside the group; the Pay pill label becomes "Complete test verification".

### 7. Terms acceptance

- References: Turo explicit checkbox above the sticky action ([flow](https://mobbin.com/flows/407d1021-4615-4fb8-ace1-c6ec6c9b3648)); passive legal lines in Klook, Vrbo, Airbnb are not enough for DJL.
- Decision: the consent row is the last item above the dock; the whole row toggles; the total inside the sentence is tabular and bold. Pay stays disabled until it is checked. No legal paragraph; the booking terms are the cancellation block above.

### 8. Pay and processing

- References: IHG total in the button ([screen](https://mobbin.com/screens/c22fe527-84d9-4cb4-9f48-1e3f358f3355)); takeovers in Expedia, Klook, StubHub, UNIQLO and dialogs in Woolworths and Lloyds are anti-patterns ([Expedia flow](https://mobbin.com/flows/7d8fd010-ac36-4350-bdcb-b76312c30d59), [Klook](https://mobbin.com/screens/dea3bd68-c872-41ca-a444-acd88252b431), [Woolworths](https://mobbin.com/screens/8ae243ae-3923-48af-8d61-5c130a89a964), [Lloyds](https://mobbin.com/screens/fcc662bf-e8ac-42be-b19c-ff6d2cc0fed3)).
- Decision: Pay press scales to 0.96 (static under reduced motion). In flight, the pill keeps its size, its label becomes "Checking payment" with a small inline progress mark before it, every input becomes read-only and dims to 60%, and Back is held (iOS edge swipe and Android predictive Back included). The page does not scroll or reflow. A polite live region carries "Checking payment". A one-line hint about keeping the screen open is a copy proposal for the PM, not part of this decision.

### 9. Pending confirmation and uncertain outcome (Retry same purchase)

- References: Booking.com car "awaiting confirmation" two-step progress ([flow](https://mobbin.com/flows/0b2907c9-62ea-4197-a296-79113439ae9f)), MoonPay status card ([screen](https://mobbin.com/screens/f5692db8-3524-4280-a7d7-cc85875837de)), Zomato amount kept in the failure ([screen](https://mobbin.com/screens/2225c0f4-21e4-4ebb-a71f-1cf8aa070700)), Trainline single Retry ([screen](https://mobbin.com/screens/9ee5ddc8-c92d-4bd6-8db4-0d3e72f7c367)).
- Decision: keep the trip card; replace the price block with one status card (amber rule): the headline is the exact sentence "Payment confirmation is pending. Retry to check the same purchase.", the reason (for example "Connection interrupted. Check your connection and try again.") as a secondary line inside the same card, and "Accepted online total USD 438.50" as a tabular row at the card's foot, so the traveler sees the exact amount that was sent. The dock holds only "Retry same purchase" ("Checking purchase" in flight) and the Retry-After countdown under it. No other payment option, no new Pay, no "try another method". Correcting a refused field: the card's secondary line is "Correct the traveler details, then retry the same purchase." and the two fields render under it with the values sent. The same card component is reused on the My Trips pending row.

### 10. Payment declined

- References: Viator banner at the payment step ([screen](https://mobbin.com/screens/17684d4a-0325-4e1b-b93d-d591346f82e9)), Fresha page kept ([screen](https://mobbin.com/screens/947d3974-4e93-4fb4-9b81-8f7affad0699)), Epidemic Sound message above the action ([screen](https://mobbin.com/screens/ee9d0f15-ea2d-492b-83e8-32704397ef91)); full-screen failures in GoPay, Cash App and talabat are anti-patterns ([GoPay](https://mobbin.com/screens/bfe3c74e-626b-45e9-809c-e67594c1a7d6), [Cash App](https://mobbin.com/screens/a8dd3bc5-6b42-48d0-8046-145abb45b193), [talabat](https://mobbin.com/screens/ce8b2238-1b89-4d12-9174-03d175a98b2c)).
- Decision: the page stays; the payment group scrolls into view and shows "The test payment was declined. Choose another test payment and try again." on Error Surface with an Error rule at its top; no row is selected and Pay is disabled until one is chosen. The VoiceOver announcement and Android live region stay. Name and email are cleared by existing behaviour, so their fields show empty without error styling.

### 11. Purchase conflict, terminal (QUOTE_USED, IDEMPOTENCY_CONFLICT)

- References: Zocdoc already-booked state ([screen](https://mobbin.com/screens/3ae545ce-a65f-457d-b54d-a2fc387d9952)), Monzo safe action as primary ([screen](https://mobbin.com/screens/1c92a28d-dd97-441d-8402-1d86460ed5a5)), Expedia terminal confirmation ([flow](https://mobbin.com/flows/0604522d-ab56-4dcc-8900-80149c5320c3)).
- Decision: trip card stays (so the traveler knows which offer); price, cancellation, form, payment and consent leave. One neutral status card with an info glyph carries the exact server sentence. The dock becomes two stacked full-width pills: Ink "Check My Trips", outline "Back to results". No "continue anyway", no retry, no card of the existing booking (not in the 409 body).

### 12. Offer unavailable, trip dates refused, and Retry-After

- References: talabat two clear exits ([screen](https://mobbin.com/screens/ce8b2238-1b89-4d12-9174-03d175a98b2c)), Trainline single retry ([screen](https://mobbin.com/screens/9ee5ddc8-c92d-4bd6-8db4-0d3e72f7c367)).
- Decision: same status-card pattern as 11 with the exact sentence and the kind's action ("Choose another room", "Back to flight search", "Back to car search") as the only dock action. Retry-After shows "Try again in N seconds." under the disabled action in a polite region labelled "Retry paused"; tabular digits so the line never jitters.

### 13. Session ended inside checkout

- References: none in Mobbin show a mid-checkout session end; Airbnb's verification interstitial ([flow](https://mobbin.com/flows/d871944b-0d2f-4c69-a4cb-1302e47d0163)) shows a gate inside the booking flow.
- Decision: keep the trip card; below it the sign-in card with "Your session ended. Sign in again." as its first line; everything entered for the ended account is cleared (behaviour). After sign-in the quote is requested again in place.

### 14. Receipt, booking confirmed

- References: Booking.com status and reference ([screen](https://mobbin.com/screens/7e4cf245-d3db-442c-8b06-b38732818a96)), Trip.com order ([screen](https://mobbin.com/screens/5def65c6-c26b-4a3d-adee-083b6d448839)), Tock code under status ([screen](https://mobbin.com/screens/30629f52-becc-4ead-9170-4d0fe7867819)), Tripadvisor restrained success mark ([screen](https://mobbin.com/screens/b8fde94c-e6f3-4836-b357-0eaaf7608ba7)), Fly Delta ticket strip ([screen](https://mobbin.com/screens/3f257054-d77e-4381-b072-2f4bcf56561d)), Klook confirmed in success colour ([screen](https://mobbin.com/screens/a5e505b6-a5e7-40fb-bf6f-f74349bcfc33)).
- Decision, DJL's signature move for this cluster: **the receipt is a ticket stub**, taken from DJL's own web fare ticket (half-circle notches and a dashed hairline, DESIGN.md Shapes). Upper stub: a mint status pill with a check glyph and the exact status label, the offer title as the page headline (Geist 28 / 760), the booking reference in its own row (tabular, slashed zero, +0.01em; masked in every screenshot), traveler or lead driver, and the kind's facts in two-column pairs. Perforation. Lower stub: money ("Accepted total" or the pay-now / pay-at-property / stay-total trio, "Payment", "Refunded", refund pending or settled as amber or mint pills) and the cancellation block ("Cancelling now" ruled block, late note, ended sentence). "Review cancellation" follows the stub as an outline pill; "Booking help" as a plain text disclosure at the end. Lemon is not used for status anymore. "Refresh status" stays a visible text action next to the status pill (44 pt target), and pull-to-refresh is added as the native gesture for the same action. Copy-to-clipboard on the reference is a PM proposal.
- Motion: when the receipt replaces checkout, the checkout trip card flies into the stub's upper half (Hero on iOS, container transform on Android, 300 ms, ease-out), and the status pill's check draws in once (200 ms). Reduced motion: a 150 ms crossfade, no flight, no draw. No confetti.

### 15. Receipt, pending, held, declined and needs-attention statuses

- References: Booking.com car awaiting confirmation ([flow](https://mobbin.com/flows/0b2907c9-62ea-4197-a296-79113439ae9f)), MoonPay timeline ([screen](https://mobbin.com/screens/f5692db8-3524-4280-a7d7-cc85875837de)), Airbnb pending page ([flow](https://mobbin.com/flows/d871944b-0d2f-4c69-a4cb-1302e47d0163)).
- Decision: same stub; the status pill is amber for pending, held and cancellation pending, rose-on-error for declined and needs attention. For pending trips, a two-row progress under the pill driven only by contract fields: payment (`paymentStatus` label, done when authorized or captured) and confirmation (the kind's pending label, in progress). Wording beyond the existing labels needs PM approval. The 4 s foreground refresh stays; each status change is announced politely and the progress row crossfades. Cancellation stays hidden until confirmed (behaviour).

### 16. Receipt, money and cancellation summary

- References: GetYourGuide money card then change card ([screen](https://mobbin.com/screens/98dd47bd-f77d-41fd-850b-2ac2f0b5fc90)), Agoda tier rule ([screen](https://mobbin.com/screens/f4d5f2c3-38fd-499f-8991-9dbda395390b)), Navan tier timeline ([flow](https://mobbin.com/flows/10026c27-a4f1-438b-812c-5ebe08b0e316)), Booking.com manage then policy then price ([screen](https://mobbin.com/screens/c9608368-ab2d-4e28-9821-5d9490bc6a3e)).
- Decision: money before cancellation in the lower stub; the "now" tier as a ruled block with its place-labelled deadline; for cars with `lateFeeMinor`, a second grey node for the late fee; for hotels and flights, no second node. The cancellation quote itself (fee, refund to original payment, quote expiry, Confirm / Keep booking) belongs to the trips and cancellation cluster and is out of scope here.

### 17. Returning from the receipt

- References: Expedia, Booking.com, Turo and Navan all end checkout with a close or Done instead of a way back into payment ([Expedia flow](https://mobbin.com/flows/0604522d-ab56-4dcc-8900-80149c5320c3), [Booking.com flow](https://mobbin.com/flows/4b416fa8-669a-410e-a2d5-f76b3e588874), [Turo flow](https://mobbin.com/flows/407d1021-4615-4fb8-ace1-c6ec6c9b3648), [Navan flow](https://mobbin.com/flows/10026c27-a4f1-438b-812c-5ebe08b0e316)).
- Decision: keep decision 20 exactly: the receipt replaces the checkout routes, Back (chevron, edge swipe, Android Back and predictive Back preview) lands on the offer details, a second Back on results. The predictive Back preview on Android must show the details page, never a checkout. No "Done" or close button that goes elsewhere. The offer details page shows no live checkout state after returning.

## Platform notes

- iOS: inline navigation titles on checkout and receipt (deep screens), system back chevron and edge swipe, 44 pt targets, Dynamic Type through the Geist type scale mapped to text styles, sheets only for the "Booking help" disclosure if it grows.
- Android: M3 small top app bar, predictive Back with `PopScope` holding it in flight, 48 dp targets and 8 dp gaps, Material radio and checkbox themed Ink, edge-to-edge with IME insets so the unpinned dock sits above the keyboard, no snackbars for decline, conflict or pending (they need persistent, actionable text).
- Both: Geist TTF converted from `packages/design-tokens/fonts/geist`, tabular figures (`FontFeature.tabularFigures()`) on every amount, time, count and reference, `ss01` and `cv11` as on web.

## Open issues

1. Mobbin MCP has no Android platform; no Android capture could be studied. Android decisions are translated from iOS references through Material 3 rules and must be checked on a running emulator by the build team.
2. A base / tax breakdown at checkout needs a quote-level breakdown in the contract. `Quote` has only `totalMinor`; the offer's `baseMinor` and `taxMinor` are stale after a reprice.
3. New copy needs PM approval before use: a "keep this screen open" hint while paying, the two-step pending progress labels on the receipt, and a "Copied" confirmation if reference copy-to-clipboard is accepted.
4. Moving the decline message from the top of the page into the payment group changes the position of an existing message (not its words); confirm with QA that focus and announcement tests target the message, not its index.
5. Replacing the dropdown with inline rows and the Material fields with brand fields will break widget tests that find controls by type; behaviour and semantics labels ("Mock payment method", field labels, `checkout-consent` key) should be kept so tests can be retargeted, not rewritten.
6. Decline clears name and email (existing behaviour). The redesign keeps it; whether that is intended is a PM question.
7. The hotel photo in the trip card depends on decision 16's packaged assets; flights and cars have no permitted media, so their cards are type-only.

## Searches run

1. search_flows (ios) "hotel booking checkout"
2. search_flows (ios) "booking a flight with passenger details and payment"
3. search_flows (ios) "car rental booking with driver details"
4. search_flows (ios) "Airbnb confirm and pay for a stay"
5. search_screens (ios, deep) "payment declined error during checkout"
6. search_screens (ios, deep) "travel booking confirmed screen with booking reference"
7. search_screens (ios, deep) "booking checkout with price changed alert"
8. search_screens (ios, deep) "processing payment loading screen after tapping pay"
9. search_screens (ios, deep) "traveler details form with inline validation error"
10. search_screens (ios, deep) "booking app payment method selection bottom sheet"
11. search_screens (ios, deep) "booking session expired alert asking to refresh price"
12. search_screens (ios, deep) "you already have a booking for this alert"
13. search_screens (ios, deep) "payment status unknown screen with check again button"
14. search_flows (ios) "Booking.com booking a stay"
15. search_screens (ios, deep) "trip booking details with payment summary and cancel booking"
16. search_sections "travel booking checkout order summary section" (marketing sections only; none cited)
