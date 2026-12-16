# Mobile traveler app design (apps/mobile)

Status: final design spec for the Flutter traveler app on iOS and Android, December 9, 2026. It replaces the earlier "shell, lagoon and sea-glass" spec, whose palette was retired with the web's move to "Lemon Light on Misty Water". This file owns the native layout, navigation, components, states and the Mobbin flows behind them. [DESIGN.md](../../DESIGN.md) owns the brand (colour, type, shape and the rules); its section "Native traveler app" records the native extensions this spec relies on. The surface brief is [.impeccable/surfaces/apps-mobile.md](../../.impeccable/surfaces/apps-mobile.md).

Completeness review (December 9, 2026): the spec was checked against every route in `lib/core/app_router.dart`, every page under `lib/features`, every state the 524 widget tests and the integration test exercise, the five research files, the contract (1.2.2) and the API's mock catalog, the renders, and the platform files (`Info.plist` allows landscape on iPhone and every orientation on iPad; `TARGETED_DEVICE_FAMILY = 1,2`). Gaps it found are fixed in place; the new sections are 3.5, 3.6, 4.9, 6.16, 7.1 to 7.4, 9.1 and 13, and section 11 now matches the work packages. Anything that needs a product call is in section 10.

Research inputs: [r1 auth, account and states](mobile-research/r1-auth-account-states.md), [r2 Explore and hotels](mobile-research/r2-explore-hotels.md), [r3 flights and cars](mobile-research/r3-flights-cars.md), [r4 checkout and receipt](mobile-research/r4-checkout-receipt.md), [r5 trips and cancellation](mobile-research/r5-trips-cancel.md).

Reference comps (Flutter goldens, real widgets, synthetic data, Geist loaded): `/private/tmp/claude-501/s/648594251733/scratchpad/mobile-redesign/final/renders/`. The widget code behind them is in the same scratch tree under `repo/apps/mobile/lib/ledger/` and `repo/apps/mobile/test/goldens/`. They are review material for the build team, not shipping assets.

Mobbin references are iOS only (Mobbin has no Android catalogue). Android decisions apply Material 3 to the same flows. References inform flows and interaction patterns only; every DJL layout, line of copy and image is our own. Images from Mobbin are never copied into the repository.

## 1. Decision

Three directions were judged on the rendered comps and their documents. Scores are 1 to 10.

| Criterion | d1 Ticket and Ledger | d2 Editorial Atlas | d3 Native Precision |
|---|---|---|---|
| (a) Fidelity to DESIGN.md | 9 | 7 | 9 |
| (b) Follows proven Mobbin flows for every journey | 9 | 8 | 9 |
| (c) Operate clarity: scan, price and terms, recovery | 9 | 7 | 8 |
| (d) Distinctive, not stock Material or generated | 8 | 7 | 9 |
| (e) Native feel on iOS and Android | 8 | 8 | 8 |
| (f) Accessibility | 9 | 7 | 8 |
| (g) Feasible in Flutter without breaking contracts and tests | 8 | 6 | 7 |
| **Total (of 70)** | **60** | **50** | **58** |

**Winner: d1 Ticket and Ledger.** It is the only direction that rendered its claims at 150% text, it keeps every price, deadline and status in the same place on every card, and its three marks (the seam, the route line, the double rule over a binding total) are DJL's own and built from standard controls.

Why the others did not win:
- d2 put the fee tier ("USD 25.00 fee until …") in mint on results and checkout, against the web's tone (fee and late are amber), turned a fee tier into a "Refundable" pill, put two Lemon discs on one My Trips screen, and moved flight and car search into one unified sheet that breaks the r3 flows and most search tests. Its Explore plate reads as a hotel-chain home.
- d3 had the strongest single idea (an Ink ticket stub that carries the money and the next action) but its cross-route Hero "tear" fights the receipt's route replacement (decision 20), its haptics need a platform channel, and it shipped no large-text renders.

**Grafted into the final design:**
1. **The price stub** (d3): one Ink ticket stub floating above the home indicator on detail and checkout, with the ticket's notched perforation and the Lemon primary on Ink (DESIGN.md's Black Action Rule). Tapping its facts opens a price details sheet. The cross-route Hero and the tear were dropped; the stub is rebuilt per route and only its label crossfades.
2. **The misty cove on Explore** (d3): the web home's licensed hero photograph under a white veil, with the search ticket overlapping its lower edge, as the web search card does. "Lemon Light on Misty Water" finally reaches the phone.
3. **Per-row native pickers** (d3) instead of one stacked Where/When/Who sheet: each ticket cell opens its own sheet sized to its content, so the ticket stays the form and the current airport and counter pickers keep their routes.
4. **The Lemon dot beside the next unanswered ticket label** (d3, after the web search card's dot; on a phone it is a 9 pt dot with a 16% Ink ring beside the label so it never covers a glyph, PM decision 73).
5. **Destination photographs** (d2) for the places board, from the web's licensed set, with a typographic fallback.
6. **The results title** ("Stays in Toronto") from the web and d2, set above the chips so it never moves them.
7. **Web copy instead of new copy** wherever the web already says it: the hero line, "Coast to coast, and beyond", "Stays worth the trip", "Price details", the offline line for the board.
8. **Tier tones as on the web**: free mint, fee, late and ended amber, none neutral (d3's decision, checked against `apps/web/src/features/products/offer-cancellation.tsx`).
9. **Platform chrome** (d3, confirmed by the judge's Mobbin search): iOS 26 glass circles for back and refresh, the floating tab capsule, the Material back arrow and left-aligned titles on Android.

The judge's own Mobbin searches (two, iOS, both returned results): "travel booking app home with search card overlapping a hero photo" and "travel app home with a floating tab bar". Results used: [Klook transport home, search card over the photo](https://mobbin.com/screens/b30b7310-1c88-4dce-9d06-4f62b97d4e20), [Trainline floating tab bar](https://mobbin.com/screens/f9f7f929-f55c-46fd-acde-61ecc96bd5f7), [Qantas floating tab bar](https://mobbin.com/screens/7458a991-9b05-4fa5-83ba-af989307ec43), [American Airlines floating tab bar over the next trip](https://mobbin.com/screens/8c235e1a-f757-49a2-a732-a3f2750c1fff), [Booking.com search card under the vertical switch](https://mobbin.com/screens/fbbc0b89-c2c0-418a-9333-38e71d8131aa).

## 2. North star

**Ticket and Ledger, carried by one Ink stub.** Every transactional object in DJL is a printed travel document the traveler can trust. The search is a ticket being filled in, a result is a fare stub, a quote is a held ticket, a receipt is the issued ticket, and My Trips is the ledger that keeps them. White documents rest on a warm grey desk (DESIGN.md Muted) with ink-tinted shadows instead of outlines. Geist numerals are set large and tabular behind a small currency code. The money and the next action travel in one Ink stub from the offer to the payment.

It refuses the stock Material form app the current build is (outlined floating-label fields, pill tabs stacked over a results list, a default navigation bar with a lemon blob, right-aligned key and value tables) and it refuses ticket costume (barcodes, fake QR codes, perforations everywhere, ruled paper). The notch appears once: on the price stub, where it means "this is your ticket".

Four recurring marks:
- **The seam**: a hairline that splits a document into its face (what you get) and its stub (the money).
- **The route line**: a dashed Control Border rule between two anchors with the span on a capsule (nights, duration, days).
- **The double rule**: two Ink hairlines over every binding total.
- **The price stub**: the Ink ticket stub with a notched perforation and the Lemon action.

Mode: Operate for search, results, detail, checkout, trips and account; Explore leans Persuade (the cove, the display line, the boards); Help is Read.

## 3. Information architecture and navigation

### 3.1 Sections

Three bottom sections, never actions: **Explore**, **My Trips**, **Account**. The labels never change between signed in and signed out.

| | iOS | Android |
|---|---|---|
| Bar | One floating translucent capsule (iOS 26 shape), centred and only as wide as its three labelled tabs need: each tab is the widest label at the selected weight plus 20 pt either side, so the tabs are equal and the capsule keeps its width as the selection moves. At least 62 pt tall with a 5 pt inset, at most 420 pt wide and never closer than 22 pt to the sides (the tab padding gives way first; a label never truncates). 90% white with an 18 blur and the Float shadow; opaque Paper with a Control Border ring under Increase Contrast. Its gap above the screen foot is the home-indicator inset less 10, kept between 10 and 40. Content scrolls under it with a scroll-edge fade into the page ground. Kept at the bottom on iPad. | Phones (under 600 dp): the same floating capsule (PM decision 138). Over the gesture handle (bottom inset 32 dp or less) it rests on the inset's top edge, at least 10 dp from the foot; over the 3-button or 2-button bar it sits 10 dp above that bar. The shell's first frame on Android is laid out at zero width before the window is reported; the tab width is clamped at zero so the capsule takes its real size and gap when the window arrives. From 600 dp: the navigation rail (88 dp, Paper, a hairline toward the content, labels always shown). |
| Selection | One Lemon pill slides behind the current section (220 ms; at once under reduced motion); glyph stroke 2.1, label 700. | Same in the capsule; the rail uses its Lemon indicator. |
| Glyphs (Hugeicons stroke-rounded) | Explore `Search01`, My Trips `Luggage01`, Account `User` | Same |
| Fallback | Before iOS 26: the full-width translucent bar (frost, a hairline above, at least 56 pt over the home indicator) with a Lemon capsule behind the selected item. | |

The tab bar shows on the three roots and on results; it hides from detail onward (detail, checkout, receipt, trip receipt and every sheet).

- **Android refresh and actions** live in the top app bar as 48 dp `IconButton`s (My Trips "Refresh trips"); the glass circle is iOS only. The renders draw the iOS circle on Android My Trips; the build follows this line.
- **Text size**: tab labels scale with the system up to 1.5x on both platforms (the capsule, the classic bar and the rail); the capsule grows to fit, up to 420 pt and the side gutters, and a label never truncates. Labels are 11.5 / 560 and 700 on iOS, 12 / 560 and 700 on Android. Glyphs stay 24 pt. Each tab is announced as "Explore, tab, 1 of 3", with its selected state.
- **"Local demo"** (development builds only, `showEnvironmentBadge`): one quiet capsule (Desk, Secondary text, caption size) at the end of the Explore brand row, plus a "Local demo" row in Account's About group. Release builds show neither. Only one of the two is ever on stage, so `find.text('Local demo')` keeps finding one widget.

### 3.2 Stacks and routes

| Stack | Screens |
|---|---|
| Explore | Explore → results (push) → offer detail (push) → checkout (push) → receipt, which replaces the checkout routes. Back from the receipt lands on detail, a second Back on results (decision 20). Back from results returns to Explore with the ticket unchanged. |
| My Trips | My Trips → trip receipt (push) → cancellation quote (sheet). Returning reloads the list once. |
| Account | Account → saved traveler details (push) → editor (sheet); Account → Travel support (push, only if the PM approves 6.14's Help row); About rows. |
| Anywhere | Sign in / create account (sheet over the current page, never a gate). |
| Explore boards | A place row opens hotel results for that city with the board's own sample dates and guests, and the hotel ticket shows them; a stay tile opens that offer's detail; a fare opens flight results for that route and date; a counter fills the Cars ticket's pick-up. Back always returns to Explore. |
| Any route | An unknown path, or a path whose arguments do not match it, opens the Unavailable page (6.16). |

New routes added to `AppRoute` (paths reserved for deep links): `HotelResultsRoute` `/hotels/results`, `FlightResultsRoute` `/flights/results`, `CarResultsRoute` `/cars/results`, and `SavedDetailsRoute` `/account/details` (saved traveler details become a pushed page). `TravelSupportRoute` `/support` is added only with the PM's approval of Travel support. Existing routes keep their paths: `/offer`, `/checkout`, `/trips/receipt`, `/sign-in`, `/flights/airports`, `/cars/counters`. `onUnknownRoute` and the path-and-argument check are unchanged.

Every "go back and choose again" action returns to the nearest results route, or to the root when the offer was opened from elsewhere (a board, a deep link): "Back to results" in the checkout terminal state, and the kind's `chooseAnotherLabel` ("Choose another room", "Back to flight search", "Back to car search"), which today calls `popToHome`. "Back to flight search" after "This return flight is unavailable. Choose a different return date or fare." lands on the Flights ticket with the selected dates kept (as tested today). "Check My Trips" pops to the root and selects My Trips; with no home shell registered (a screen shown alone) it only returns to the root, as today.

Focus on navigation: a push moves accessibility focus to the new screen's title (its landmark, 3.5); a sheet moves it to the sheet's title; closing a sheet returns it to the control that opened it; a new search moves it to the results title (today "a plain search still moves focus off the form"); a filter re-search never moves it (decision 46).

Platform behaviour: iOS uses `CupertinoPageRoute` (edge swipe always live), Android uses the predictive Back page transition. Both are held only while a purchase or cancellation confirm is in flight (decision 20). Sheets: iOS sheets with grabber and detents; Android modal bottom sheets with a drag handle, and full-screen dialogs for search lists.

### 3.3 Where search lives

Search lives on Explore as the **search form**, which is the page (Explore C, PM decision 138): no card and no raised shadow. The selected vertical's landmark ("Find a stay", "Find a flight", "Rent a car") sits on the cove's foot; under it a text tab row, **Hotels · Flights · Cars** (`VerticalTabs`): no glyphs, the selected tab in Ink at 700 over a 3 pt Ink underline, the others in Secondary at 600, a hairline under the row. Under the tabs, the form: full-width label-over-value rows on the 20 pt gutter split by hairline seams, then the party (or driver age) row, then one full-width 52 pt Ink search button. Each vertical keeps its own search state, and the form's rows change per vertical. Each row opens its own native picker, sized to its content:

| Cell | iOS | Android |
|---|---|---|
| Destination, airport, counter | Large-detent sheet, grabber, Cancel, keyboard up | Full-screen search dialog with Close and predictive Back |
| Dates (hotels, flights); dates and times (cars) | Large-detent sheet | Modal bottom sheet expanded to full height |
| Guests; passengers and cabin; driver age | Medium detent (driver age: small) | Modal bottom sheet with drag handle |

"Search hotels" (or flights, cars) pushes results. The results header's **search stub** capsule presents the same form as a large task sheet over the results, prefilled, with its landmark at the form's head, so editing a search never resets it.

### 3.4 Modality rules

- Sheets: self-contained pickers, price details, the cancellation quote (a protected money decision bound to one quote), sign in and re-authentication.
- Native confirmations: iOS action sheet, Android Material dialog, for Sign out and Remove saved details only.
- Everything else is inline. No modal errors, no toasts for errors or money outcomes. Transient success only: an Ink capsule toast (iOS) or snackbar (Android) above the tab bar for 4 s.

### 3.5 Screen landmarks (kept for screen readers and tests)

Every screen keeps the title string it has today, as exactly one `Text` that is also the route's semantic name (`Semantics(header: true, namesRoute: true)`). Screen-reader users navigate by these headings, and about 70 test lines use them to know which screen is showing (about 35 of those name a title the renders dropped). A design that drops one breaks both.

| Screen | Landmark (exact) | Where it shows in the redesign |
|---|---|---|
| Hotels form on Explore | "Find a stay" | On Explore: on the cove's foot above the vertical tabs (section 19 / 700, Ink), a header that also names the route. In the search sheet over results: the first line of the form. |
| Flights form | "Find a flight" | Same places; on Explore a header (only the hotel landmark names the route there) |
| Cars form | "Rent a car" | Same places; on Explore a header |
| Offer detail | The kind's `detailsTitle`: "Hotel details", "Fare details", "Rental details"; "Trip details" for a kind this build cannot show | The navigation title. iOS: the inline title fades in over a Paper bar once the photo has scrolled away. It always exists in the tree, and it is the route name read first. Android: the collapsed top app bar title. |
| Checkout | "Checkout" | Inline title (rendered) |
| Receipt and trip receipt | "Trip receipt" | Inline title (rendered) |
| My Trips, Account | "My Trips", "Account" | Large titles. Both words are also tab labels, as they are today, so tests keep telling them apart by scoping to the tab bar or to the page. |
| Sign-in sheet | "Sign in" / "Create your account" | Sheet title, by mode |
| Saved traveler details | "Saved traveler details" | Pushed page title |
| Cancellation quote sheet | "Cancellation quote" | Sheet title |
| Airport picker | "Departure airport" / "Arrival airport" (today's `title` argument; 6.8's "Where from?" / "Where to?" is new copy and waits for approval) | Sheet or dialog title |
| Counter picker | "Pick-up location" / "Drop-off location" | Sheet or dialog title |
| Unavailable page | "Unavailable" | Navigation title (6.16) |

Ticket cells keep today's spoken wording as their semantics label: "<label> · <value>", for example "Pick-up · YYZ, Toronto Pearson Airport", "Check-in · Fri, Jan 8, 2027", "Guests · 1 guest". The finder contract's `cell()` helper matches it. Flight leg labels on fare detail keep "Outbound · YYZ to BZE" and "Return · BZE to YYZ".

### 3.6 Orientation, tablets and large screens

The iOS target allows landscape on iPhone and every orientation on iPad (`Info.plist`, `TARGETED_DEVICE_FAMILY = 1,2`). Android does not lock orientation. So these layouts are required, not optional.

| Width (pt or dp) | Navigation | Content | Sheets and pickers |
|---|---|---|---|
| Under 600 (every phone in portrait; iPad Slide Over) | As 3.1 | One column, 20 pt gutters | As 3.3 |
| Phone landscape (height under 480) | The floating capsule at most 420 wide, centred, on iOS and on Android below 600 dp; the Android rail at 600 dp and wider | One column at most 560 pt, centred, with horizontal safe areas (notch side). The cove keeps only the veil band behind the brand row and the display line (no 128 pt photo band). The price stub is at most 560 pt wide and **unpins into the page** whenever the viewport is shorter than 480 pt, because a floating 76 pt stub would cover a fifth of the screen. | iOS sheets open at full height; Android bottom sheets fill the height |
| 600 to 839 (iPad portrait, Android tablets, unfolded foldables) | iOS: capsule at the bottom, centred, at most 420 pt. Android: navigation rail with the Lemon indicator. | Content column at most 640, centred on the page ground. Documents, the search ticket and trip stubs keep their phone proportions. | iOS form sheets 540 pt wide; Android bottom sheets at most 640 dp wide, centred; full-screen pickers become 560 dp dialogs |
| 840 and wider (iPad landscape, large tablets) | As above; the rail stays on Android. | Not built: results and offer detail stay one column at most 640, centred (the two-pane detail is a recorded V12 follow-up, PM decisions 132 (29) and 137 (4)). Checkout, receipt, My Trips and Account stay one column at most 720. | As above |

Hardware keyboards (iPad, Chromebook, Android tablets): focus traversal follows the reading order in 7.1; Return in a ticket field submits the search, as `onSubmitted` does today; Escape closes a sheet with the same meaning as swipe-down. Split View and Stage Manager resizes reflow through the same breakpoints without losing state.

## 4. Tokens for mobile

All values map to DESIGN.md names. Where DESIGN.md has no native value, the native addition is listed in DESIGN.md's "Native traveler app" section. Dart: `lib/ui/tokens.dart` (generated colours come from `packages/design-tokens` into `travel_palette.g.dart`; the additions below must be added there).

### 4.1 Colour roles

| Native role | DESIGN.md token | Value | Job |
|---|---|---|---|
| ink | `ink` | #0E0E10 | Text, Ink pills, the price stub, focus |
| inkHover / pressed | `ink-hover` | #2B2B30 | Pressed Ink pill |
| paper | `paper` / `surface` | #FFFFFF | Explore, detail, documents, cards, sheets |
| desk | `muted` | #F4F4F2 | Ground of results, checkout, receipts, My Trips, Account; trays; route panels |
| stub (native) | (new) | #F7F7F5 | Money stubs and stamp rows inside white documents |
| hairline | `hairline` | #E8E8E5 | Dividers, seams |
| control | `control-border` | #8B8D94 | Field strokes, route dashes, timeline dots at rest |
| secondary | `secondary-text` | #5C5E66 | Meta, captions, inactive labels |
| lemon / onLemon | `lemon` / `on-lemon` | #F3EF6B / #0E0E10 | Selected or next only |
| success / successSurface | same | #0B7347 / #E5F4EC | Free tier, confirmed, issued, paid, refund settled |
| warning / warningSurface | same | #8A5800 / #FFF2D6 | Fee, late and ended tiers, pending, due at property, next-day, offline |
| error / errorSurface / errorBorder | same | #D42620 / #FEF3F2 / #F4A19B | Field errors, failed regions, declined, needs attention |
| onInk / onInkQuiet / onInkRule (native) | (new) | #FFFFFF / 74% white / 22% white | Text and perforation on the price stub and the refund tracker |
| inkRaised (native) | (new) | #2C2C31 | A disabled Lemon action on Ink |

Peach and rose (DESIGN.md badge pairs) are not used on mobile: there are no ratings and no "Nonrefundable" badge in the mobile copy.

Measured contrast: Ink on Paper 19.3:1, Ink on Lemon 16.0:1, Secondary on Paper / Desk / stub 6.5 / 5.9 / 6.0:1, Success on its surface 5.2:1, Warning on its surface 5.4:1 (on Paper 6.0:1), Error on its surface 5.4:1, 74% white on Ink 10.6:1, Ink on 78% frosted white over the cove photograph at least 12:1, Control Border on Paper 3.3:1 (non-text). Lemon is never text.

### 4.2 Type

Geist is the only face: `assets/fonts/Geist-Latin.ttf` and `Geist-LatinExt.ttf`, converted from `packages/design-tokens/fonts/geist/*.woff2` with `fonttools ttLib.woff2 decompress` (OFL, `docs/design/licenses/geist-OFL.txt`), family `Geist` with `GeistExt` as `fontFamilyFallback`. Both are variable (wght 100 to 900). Flutter does not drive the axis from `FontWeight`, so every style sets `fontVariations: [FontVariation('wght', w)]` and the nearest `FontWeight`. The latin subset carries `tnum` but not `ss01`, `cv11` or `zero`, so body text cannot use the web's alternates and booking references use tabular figures with +0.02em tracking; adding the full Geist file would restore them.

Sizes are points on iOS and sp on Android and scale with Dynamic Type or the font size setting (`MediaQuery.textScalerOf`). Every price, time, date, count and reference is tabular.

**Bold Text** (iOS Bold Text, Android 12+ font weight adjustment, `MediaQuery.boldTextOf`): because every style pins `wght` through `fontVariations`, Flutter's own bold-text substitution has no effect on Geist. The type helper in `lib/ui/type.dart` must read the setting and add 150 to each `wght` (capped at 900), with the matching `FontWeight`. A golden at Bold Text is part of F1's acceptance.

**Glyph coverage**: names in the catalog ("Hôtel Rive Gauche", "Montréal-Trudeau Airport", "Québec City") need latin-ext and fall back to `GeistExt`; a character outside both subsets falls back to the platform face, never to a tofu box. F1 adds a golden with those names.

| Role | Size / weight / leading / tracking | DESIGN.md ancestor | Use |
|---|---|---|---|
| display | 44 / 800 / 0.98 / -0.04em | hero | "Explore Canada" only |
| largeTitle | 34 / 780 / 1.04 / -0.035em | display | Tab roots: My Trips, Account (collapses to inline on scroll; Android large top app bar) |
| boardTitle | 26 / 790 / 1.08 / -0.035em | display | Explore boards |
| title1 | 28 to 31 / 760 to 790 / 1.06 / -0.03em | headline | Results title, detail and receipt names |
| title2 | 22 to 23 / 720 to 760 / -0.025em | title | Sheet titles, quote title |
| cardTitle | 21 / 730 / 1.12 / -0.025em | title-sm | Result cards, place rows |
| section | 19 / 700 / 1.2 / -0.015em | title-sm | Task sections, always smaller than the money they introduce |
| headline | 17 / 650 / 1.3 | search-label | iOS nav titles, row titles (Android top app bar title 20 / 640) |
| body | 16 / 400 to 430 / 1.45 | body | Leads, terms |
| callout | 15 / 450 to 560 / 1.4 | body | Ledger rows, timeline text |
| label | 14 / 600 / 1.35 | label | Field labels, chips |
| caption | 13 / 450 / 1.35, Secondary | caption | Meta, helpers |
| ticketLabel | 12.5 / 600, Secondary | label | Labels above ticket values |
| tab | 11 to 12 / 560, selected 700 | | Tab bars (11 pt floor) |
| figXL | 38 to 44 / 800 / -0.035em, tnum | price | Checkout final total |
| figL | 30 / 770 / -0.03em, tnum | price | Times on dated routes, detail and receipt totals |
| figM | 21 to 26 / 740 to 770, tnum | price | Card totals, the stub amount |
| figS | 17 / 680 to 720, tnum | price | Board prices, trip stub totals |
| code | 40 / 760 / -0.04em, tnum (24 on trip stubs) | | Airport and counter codes |
| currency | 13 / 650 / +0.02em, Secondary, tnum | | "USD" before every figure (74% white on Ink) |

Sentence case everywhere. No kickers, no eyebrows, no uppercase labels, no second face, no monospace.

### 4.3 Spacing

4 pt rhythm: 4, 8, 12, 16, 20, 24, 32, 44. Page gutter 20 pt (iOS) and 20 dp (Android, inside Material's 16 dp minimum). Documents sit at 16 so their shadow ring aligns with text at 20. More space above a section title (32 to 44) than below it (8 to 12). Targets: at least 44 x 44 pt on iOS and 48 x 48 dp on Android, with 8 dp between adjacent targets; visible chips are 40 pt inside a 44 pt target.

### 4.4 Radii (concentric: inner = outer minus inset)

| Token | Value | Pairs with |
|---|---|---|
| check | 6 | Checkboxes |
| row | 12 | Rows inside a 20 group at an 8 inset |
| control | 14 | Fields, notices, stamp rows, tier blocks |
| inner | 20 | Photos and stubs inside a 28 document at 8; inset groups |
| card | 24 | Trip stubs, route panels |
| document | 28 | Result cards, quote and receipt documents, sheets' large text stub |
| ticket | 32 | The search ticket (holds a 24 stub at 8); sheet top corners |
| priceStub | 38 | The price stub: a 76 pt capsule holding a 52 pt pill (radius 26) at a 12 inset |
| pill | 999 | Every button, chip, tab, status pill, disc |

### 4.5 Elevation (shadows over borders, ink-tinted, always offset and blurred)

| Name | Layers | DESIGN.md ancestor | Where |
|---|---|---|---|
| ring | 1 px spread at 6 to 12% | Soft (first layer) | Chips at rest, outline pills |
| rest | ring 5% + 0/1/2 at 4% + 0/10/24/-14 at 10% | Soft | Documents, result cards, trip stubs |
| raised | ring 5% + 0/1/2 at 5% + 0/22/44/-20 at 20% | Raised | The search ticket only (Raised Means Actionable) |
| float | ring 6% + 0/12/32/-10 at 16% | Frosted float | Tab capsule, glass circles, the price stub |
| scroll-edge fade | a gradient from the page ground at 0% to 94% under floating chrome | | Behind the tab capsule and the price stub |

Photos carry a 1 px inset outline in pure black at 8% (DESIGN.md). Input fields keep a real Control Border stroke (accessibility); dividers stay hairlines.

### 4.6 Motion

One curve for state changes, `Cubic(.16, 1, .3, 1)` (the web's state curve); exits `Cubic(.4, 0, 1, 1)`. Implicit, interruptible animations only (`AnimatedScale`, `AnimatedPositioned`, `AnimatedOpacity`); no keyframes on interactive state. `MediaQuery.disableAnimations` is honoured everywhere.

| Moment | Spec | Reduced motion |
|---|---|---|
| Press | Scale 0.96 (0.98 on whole cards), 160 ms | Static |
| Vertical switch, tab capsule, chips | Lemon pill slides 220 ms; chip check scales 0.25 to 1 with opacity | Instant |
| First load of results and trips | Rise 8 pt and fade, 320 ms, 50 ms stagger, at most 6 items, first load only | Fade, no stagger |
| Filter re-search | List dims to 60%, 2 pt Ink progress line in the reserved slot, nothing moves vertically; settles with a 150 ms crossfade | No crossfade |
| Route line | Draws from the left once, 600 ms, on the first-search skeleton, and once more on each real card at its first paint (decision 133 (4)) | Already drawn |
| Result card to detail | Shared photo (iOS Hero, Android container transform), 300 ms | 150 ms crossfade |
| Price stub label (Review final quote → Pay → Checking payment → Retry same purchase) | Text crossfade 150 ms; the pill keeps its width | Instant |
| Status pill change on the receipt | Crossfade 200 ms; the confirmed check draws once in 200 ms | Crossfade, no draw |
| Refund step fill | 240 ms, only when the state changes during the session | Instant |
| Field error | Message rises 4 pt in 200 ms, leaves in 120 ms | Instant, no fade (PM decision 68) |
| Exits | 140 ms, 8 pt drift | Fade |
| Sheets, pushes, predictive Back | Platform defaults | Platform reduced transitions |

Amounts never roll or count; a changed total crossfades. There is no load choreography, no parallax on task screens, no confetti and no countdown ticker. The cove does not move.

### 4.7 Haptics

Selection click: vertical switch, chips, tab change, choice rows, steppers, calendar day taps. Light impact: opening the price details sheet, pull-to-refresh trigger. Success: booking confirmed, cancellation confirmed. Warning: payment declined, quote expired in place. Flutter's `HapticFeedback` lacks notification types; success and warning fall back to `mediumImpact` and `heavyImpact` unless the PM approves a 20-line platform channel. A haptic never replaces a visible or announced change.

### 4.8 Icons and imagery

- Hugeicons stroke-rounded only, through `TravelIcons` (`lib/core/travel_icons.dart`); stroke 1.6 at rest, 2.1 selected. No icon tiles on content; the only discs are route caps, the Lemon "next" disc and status glyphs.
- Explore hero: the web's licensed cove (`apps/web/public/images/home/hero-cove.webp`, credited in `docs/design/licenses/photo-credits.md`), packaged at 2400 px wide. Places board thumbnails: the web's licensed destination set (`images/destinations/*-160.webp`, Unsplash, credited there). Stays: `details.photoPath`. A missing photo is a Desk panel labelled "Property photo unavailable". No photograph is ever faked or stood in for another place.
- Catalog extras render only when the details carry them: the hotel category pill only for a `details.category` that has a label in the web's list (`apps/web/src/lib/categories.ts`: Beachfront, Lakefront, Mountain, Ski, Waterfront, City, Historic), mirrored in one Dart map; amenity capsules from `details.amenities`, with a glyph only for amenities in a fixed map (Wi-Fi, Air conditioning, Pool) and text alone for any other; check-in and check-out times only when `localCheckInTime` / `localCheckOutTime` are present (otherwise the dates alone, as today). `details.rating` is sent by the mock API and never renders.

### 4.9 Contrast, transparency and appearance settings

| Setting | Behaviour |
|---|---|
| Increase Contrast (iOS, `MediaQuery.highContrastOf`) | Hairlines and seams step up to Control Border; Secondary text steps up to Ink; frosted surfaces (tab capsule, glass circles, the vertical switch over the cove) become opaque Paper with a 1 px Control Border; the cove veil is solid Paper behind the text block; chips at rest and status pills gain a 1 px border in their text colour; the updating list dims to 80% instead of 60%. |
| Reduce Transparency (iOS) | Flutter does not expose it, so every frosted fill is at least 90% opaque and reads without its blur (the vertical switch over the cove moves from 78% to 90%). |
| Bold Text | 4.2 |
| Dark appearance | Not designed this release. The app stays in its light theme when the system is dark (there is no `darkTheme`, as today); nothing is half-dark. Status bar icons follow the surface under them: dark on Paper and Desk, light over the detail photo and the Ink splash. |
| On/Off switch labels (iOS) | The cars "Return to a different location" switch is the platform switch, so it shows the system's on/off glyphs when that setting is on. |
| Reduce Motion / Remove animations | 4.6 |

The 60% dim of the updating list lowers the amber tier line below 4.5:1 for the length of the re-search. That is accepted because the list is temporarily inactive and the polite "Updating results" says so; the line is back to full contrast as soon as the results settle.

## 5. Component inventory

Built in `lib/ui/` (foundation). Every component documents its semantics. Reference implementations: scratch `lib/ledger/*.dart`.

| Component | States | Notes |
|---|---|---|
| `Pressable` | rest, pressed (0.96), disabled | Semantics button with label; reduced-motion aware |
| `DjlPill` (ink, outline, lemon, quiet) | rest, pressed, busy (progress inside, width kept), disabled | Built on `FilledButton` / `OutlinedButton` / `TextButton` so existing finders keep working; 48 to 52 pt; icon side 2 pt tighter |
| `TextAction` | rest, pressed, disabled | 600 weight, hairline underline, 44 pt target |
| `FrostedCircle` | rest, pressed | iOS 26 glass circle, 44 pt; back, refresh |
| `Amount` | | Currency code + figure; one semantics label with the exact "USD 486.00" string. It is built as **one** `Text.rich` whose plain text is exactly "USD 486.00" (code span, a normal space, figure span), never as a `Row` of two `Text` widgets. About 30 test assertions find amounts with `find.text('USD …')`, and a split amount would stop matching all of them. |
| `StatusPill` (success, warning, error, neutral, ink) | | Word plus dot or glyph; wraps at large text |
| `TierLine`, `TierBlock` | free, fee, late, ended, none | Exact server sentence; glyphs check (free), coins (fee, late, ended), cancel circle (none); tones per section 4.1; no side bars |
| `Hairline`, `DoubleRule`, `LedgerRow`, `LedgerTotal` | | Only amounts sit right-aligned against their label, as a ledger. A text value ("Sample Traveler", "Paid", a time and place) sits under its label, left-aligned, so no screen becomes the right-aligned key and value table that DESIGN.md refuses. A long amount drops under its label. |
| `RouteLine`, `RouteTag`, `PlaneDisc`, `DatedRoute` | | Dashes drop under 110 pt; anchors stack at 130% text |
| `PhotoFrame` | loaded, missing | 1 px black 8% outline; labelled placeholder |
| `DjlDocument`, `DjlStub`, `StampRow` | | Face, seam, stub; "Quote expires", "Updated" stamps |
| `TicketBorder`, `Perforation` | | Notched shape; used by the price stub only |
| `BrandField` | rest, focused (Ink 1.5 + 4 pt ring), error (Error stroke + ring, message replaces helper), read-only (60%) | Label above, 52 pt, 14 radius, autofill hints; built on `TextField` |
| `ConsentRow` | unchecked, checked, disabled | Whole row toggles; amount bold and tabular |
| `ChoiceGroup` (payment, cabin, driver age, sort) | selected, unselected, disabled | iOS trailing Ink check, Android Ink radio; selected row on stub tone |
| `Stepper` (built as `DjlStepper`) | at min, at max, in between | Round 44 pt minus/plus, tabular count |
| `RangeCalendar` | start, in range (Lemon band), end, today, disabled (struck) | 44 pt days with full-date labels |
| `SlotRail` | selected (Lemon), outside hours (struck) | 30-minute 24-hour pills, scrolls the selection into view |
| `VerticalSwitch` | three selections; frosted over photos | Sliding Lemon pill; announced as selected tabs |
| `SearchTicket`, `TicketCell`, `NextDot` | filled, empty (Lemon dot on the next empty label), invalid (Error label and ring), locked (search running) | Face + stub with the Ink action. The face opens with the ticket's landmark ("Find a stay", 3.5). Each cell is one button whose semantics label is "<label> · <value>". |
| `SearchStub` | | Results header capsule; opens the ticket sheet prefilled. Its trailing glyph is an edit glyph (Hugeicons `PencilEdit02`), not the sliders glyph the renders draw: the capsule edits the search, and a filter glyph would promise a filter sheet that hotels and flights do not have. Semantics: "Edit search: Toronto, Fri, Jan 8 to Sun, Jan 10, 1 guest". |
| `DjlChip` | off, on (Lemon + check), focused, held (search running) | Built on `FilterChip`; never moves (decision 46) |
| `InlineNotice` (error, warning, neutral) | with Retry, with Retry-After countdown ("Retry paused"), without Retry (4xx) | Retry inside the notice. While Retry-After runs, Retry is visibly disabled (40% opacity, no ring, not a lighter grey that still reads as live) and exposes the disabled state; the countdown is one node with a fixed label and a ticking value, announced once (as `RetryWait` does today). Only regions whose content changes are live regions; quiet copy never is. |
| `Skeleton` | sweeping, static (reduced motion) | Shaped like the final card or row |
| `StayStubCard`, `FareStubCard`, `CarStubCard` (the car card is built as `CarResult` in the cars feature) | rest, pressed, ended tier, missing photo | Whole card one button with a full accessible name |
| `CancellationTimeline` | free, fee, late, ended, none | Lemon current dot with Ink ring; one polite live region |
| `PriceStub` | amount lead / title lead; enabled, busy, disabled; stacked (when the amount and action do not fit, or at 130% text); in flow (150% text, the keyboard open, or a viewport shorter than 480 pt) | The signature; see 6.7. The two half-circle notches sit at both ends of the perforation in either layout (vertical when side by side, horizontal when stacked); the detail renders lose them when stacked, which is a render defect. The facts' chevron points up while the sheet is closed and down while it is open. The page gets bottom padding equal to the stub's height plus 16 pt plus the bottom inset, so the last row and any focused field can scroll above it, and `ensureVisible` accounts for it. On Android the stub sits above the gesture inset (`viewPadding.bottom`), never over the handle. On detail the stub repeats the total that the page's Price details already shows, so a test that counts a total once on a detail page has to scope its finder to the page body (key `page-body`, helper `inPage()`). This is the one deliberate assertion change the stub causes; it falls to the flow package that owns the test (mostly `cars/car_booking_test.dart`). |
| `PriceDetailsSheet` | | Ledger + double rule + tier block; the stub is its foot |
| `QuoteDocument` | requesting (skeleton total), quoted, repriced, expired, pending, conflict, unavailable | The face always stays |
| `ReceiptDocument` (composed in the receipt page from `DjlDocument`, `StatusPill` and the status cards), `RefundTracker` | confirmed, pending, held, declined, needs attention, cancelled; refund pending / settled | Ink tracker is the receipt's only Ink surface |
| `DateGutter`, `TripStubCard` | next (Lemon disc), upcoming, past, cancelled (struck anchors) | |
| `DjlTabBar`, `DjlNavBar`, `BrandRow` | per platform | Shell components (foundation) |
| `InsetGroup`, `InvitationBlock`, `IdentityRow` | | Account |
| `Toast` (iOS) / `SnackBar` (Android) | | Transient success only |
| `UnsupportedKindNotice` | | Neutral notice with the exact `unsupportedKindMessage` ("Details for this trip type are not available in this version of the app. Update the app to see them."); used on detail, checkout and the receipt for a kind this build cannot show and for malformed car details (fail closed) |
| `UnavailableState` | | The Unavailable page body (6.16) |

## 6. Screens and states

Every screen lists layout, content order, focus order, live announcements, states and the Mobbin flows it follows. "Exact" means the existing parity-tested string is kept word for word. **New copy** marks lines that need PM approval (collected in section 10).

### 6.1 Launch

- Layout: native splash on plain Ink with no mark (PM decision 67; the brand row is the first drawn frame), held only while `TravelerSession.restore()` reads secure storage, then straight to Explore. No carousel, account gate or permission pre-prompt.
- Focus and live: the hidden "Restoring session" status is kept; `ConfigurationErrorApp` keeps its live region.
- States: configuration or secure-storage error as a centred 520 pt card on the Desk with a 48 pt Error Surface disc and the exact sentences ("Secure account storage is unavailable.", "Sign in to restore your account.", "Secure storage is unavailable. Close the app and try again."); no Retry where none exists.
- Follows: [Agoda onboarding](https://mobbin.com/flows/bd6cf0f5-bf57-40d4-9c52-9cd1ef01c837), [Expedia onboarding](https://mobbin.com/flows/2bbfa0a8-b0bb-41c4-bde2-57fa2882e15e), [American Airlines gate as the anti-pattern](https://mobbin.com/flows/6b528238-ded4-48b2-8b45-8ea9d71db138).

### 6.2 Sign in and create account (sheet)

- Layout (Sign in B, "join below", PM decision 138): iOS large-detent sheet (at most 560 pt wide) with grabber and the 44 pt glass Close; Android full-screen dialog with the 48 dp Close at the start and predictive Back. One scrolling column with nothing pinned: the title ("Sign in" / "Create your account", title2, capped at 150%), the lead in Secondary, `BrandField`s with autofill hints (Email; Password with its visibility button and, in create mode, the helper as its hint and then the 15-segment hairline meter, visual only, excluded from semantics, static under reduced motion), the form error as an Error notice, then the full-width 52 pt Ink primary right under the fields, with progress inside and the Retry-After countdown under it. Below a hairline, a full-width outline pill switches to the other form: "Create account" in sign-in mode, "Sign in" in create mode. There is no Sign in / Create account toggle. With the keyboard up the column scrolls to the primary. Dev test travelers come last in a dashed slot (development builds only, sign-in mode only). No passkey slot is built.
- Focus order: Close, title, lead, email, password (then its visibility button), form error, primary, the countdown when a wait runs, the other-mode pill, test travelers. The first invalid field takes focus. Switching the mode moves no focus: a keyboard focus stays on the outline pill, which then names the other mode.
- Live: the form error and "Try again in N seconds." (polite, "Retry paused").
- States: idle; field errors (Error ring and icon, message replaces the helper); form error; busy; Retry-After (disabled primary, countdown under it, a quiet 6% Ink drain inside the primary that steps once a second without easing under reduced motion). Every string, autofill hint and password-clearing rule is kept.
- Exact strings that stay (from `sign_in_page.dart`): titles "Sign in" / "Create your account"; leads "Sign in to book, see your trips and manage cancellations." / "Keep your bookings, receipts and cancellations together."; the other-mode pill "Create account" / "Sign in"; field labels "Email" and "Password"; the create-mode helper "At least 15 characters. A short phrase of unrelated words works well."; the password visibility button ("Show password" / "Hide password", a 44 pt trailing icon button inside the field); the primary "Sign in with email" / "Create account", busy "Signing in" / "Creating account"; "Restoring session". The test travelers keep today's wording ("or use a test traveler", "Sign in as Traveler A", "Test profiles with sample trips. No password needed.") and appear in sign-in mode only and only when `showDemoProfiles` is true; the "Test travelers" disclosure label proposed earlier is dropped as unnecessary new copy.
- The invitation block on My Trips, Account and checkout uses an Ink "Sign in" pill (key `sign-in-open`) and a "Create account" text action that open the sheet in that mode. The sheet's primary keeps "Sign in with email", so the two never share a label on one screen.
- No "Forgot password?" link: the API has no password reset. Section 10 asks the PM.
- Follows: [Viator creating an account](https://mobbin.com/flows/e4ac156f-7fd7-4969-867a-69a2a3d4420d), [Trainline sign-in sheet](https://mobbin.com/screens/12fbc08f-261a-4c06-86fa-b6ab762b9ae5), [Trip.com pinned primary](https://mobbin.com/flows/cbc2d4e8-2cb8-4a31-9b8d-4b8ef5012f0b), [Navan login error](https://mobbin.com/screens/0b571c79-3fc0-41e6-9b53-da29ea30a452), [Kraken form error above action](https://mobbin.com/screens/298c6c1f-d996-45ad-9ee2-59ec7d26d9d8), [Vipps wait under the control](https://mobbin.com/screens/893a9846-5bae-4cc0-bc2c-76a9fff210f1). [Trainline onboarding with account creation](https://mobbin.com/flows/218110f0-9d63-43c5-b088-7e385eb658ea).

### 6.3 Session ended

- Outside checkout: pop to root and raise the sign-in sheet with a neutral notice card "Your session ended. Sign in again." as a polite live region with focus. Closing it leaves the traveler signed out on Explore.
- Inside checkout: the quote document stays, everything entered for the ended account is cleared, and the same sign-in sheet rises over it: large detent on iOS with the quote visible beneath, the full-screen dialog on Android (PM decision 90). The price stub shows no Pay while signed out; after sign-in the quote is requested again in place (decision 15).
- Follows: [Messenger re-enter password sheet (structure)](https://mobbin.com/screens/d66f1f53-df0d-4dde-ade6-0f855b484881), [Starling re-entry inside payment review (structure)](https://mobbin.com/screens/b7861998-28ff-4fa2-a5bb-9082296e5c57), [Chipotle signed out (structure)](https://mobbin.com/screens/8fc394b3-979d-4be0-9bf1-386ccda529ec).

### 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`)

- Layout, top to bottom (Explore C, "the form is the page", PM decision 138): the misty cove runs behind the status bar under a Paper veil laid out with the text block (94% to 90% behind the text, ending where the text ends, then thinning to nothing over the first half of the photo gap; solid under Increase Contrast) and dissolves into Paper over the last 18% of its height. On it: the brand row (horizon mark + "**DJL** Travel"), the display line "Explore Canada" (44 / 800), the web's line "Stays, flights and rental cars from Toronto to Tokyo, with the final price and cancellation terms shown before you pay." (body 16 / 400, Ink at 80%), then 128 pt of photograph (44 once the text factor reaches 1.3), then the selected vertical's landmark ("Find a stay", 19 / 700) on the photo's fading foot. Under the photo, on Paper: the Hotels · Flights · Cars text tabs (Ink 700 with a 3 pt Ink underline for the selected one, Secondary 600 for the others, a hairline under the row), then the selected vertical's form with no card: full-width label-over-value rows on the gutter split by hairline seams, the party row, and one full-width Ink search button. The landmark and the form crossfade in 150 ms when the vertical changes.
- The form per vertical (rows top to bottom; the "Anchors" column is still drawn side by side on one row with the span capsule between, and stacks from 130%):

| Vertical | Face | Anchors on the route line | Stub | Action |
|---|---|---|---|---|
| Hotels | Destination ("Toronto", 24 / 760) | Check-in · "2 nights" · Check-out (years under) | Guests ("1 guest") | Ink "Search hotels" |
| Flights | Trip type segmented control (One way / Round trip, selected Lemon) | From code (40 / 760) · Lemon plane disc with a 44 pt swap button on the seam · To code, airport names under; then Depart · Return (or "Add return") | "1 passenger · Any cabin" | Ink "Search flights" |
| Cars | Pick-up counter code (22 / 700) and name; "Return to a different location" native switch inserts Drop-off | "Fri, Jan 8 · 10:00" · "3 days" · "Mon, Jan 11 · 10:00"; the counter-hours sentence once under them | "Driver age · 25–69" | Ink "Search cars" |

- Below the ticket, built only from live data (the Live Numbers Rule); a section with no data does not render:
  - "Continue your search": on-device recent searches as Desk rows that restore the whole search (place, dates, guests), each removable. Approved by PM decision 61 (this device only, at most five, cleared on sign-out). It lists only the selected vertical's searches and hides when that vertical has none; a search is written after the results route has finished pushing; recents are excluded from Android backup and cleared on the first run after an install (PM decision 102).
  - Hotels: "Stays worth the trip" (web title) first, as on the web (PM decision 83): a rail of 232 pt stay tiles with the stay total ('USD 486.00 total, taxes included', web parity, PM decision 129). Then "Coast to coast, and beyond" (web title): a departures-board index of places (56 pt destination photo, city 21 / 740, region, right column "From" / `USD 213.50` / "a night · 2 stays").
  - Flights: "Fly from Canada" (web title) with fare stubs, the lowest bookable fare per route. Cars: "Pick up a car where you land" (web title) with the counter list.
- **Where board numbers come from, and the dates they must show.** DESIGN.md's Live Numbers Rule says the home's numbers come "for one fixed sample search", and a price means nothing without its dates. The renders show "From USD 213.50 a night" and "USD 243.00 a night" with no dates, which breaks that rule and must be fixed. The boards use the web's own sample searches in `apps/web/src/features/home/home-data.ts`: hotels for Feb 6 to Feb 8, 2027 and two guests; flights one way, economy, one traveler on Feb 6, 2027 for the six web routes (YYZ–YVR, YYZ–LHR, YUL–CDG, YVR–HND, YYZ–JFK, YVR–YYC). Both clients then show the same numbers. "From" and "a night" are computed as the web computes them (the lowest stay total for the sample dates divided by the sample nights), so the two clients never disagree. Each board shows its basis under its title, reusing the web's lines word for word: "Totals for Feb 6, 2027 to Feb 8, 2027, two guests, taxes included." (stays; the web formats both dates as "Feb 6, 2027"), "N cities in M countries. Prices are per night for the same sample dates." (places) and "One-way economy fares on Feb 6, 2027 for one traveler, taxes included." (flights). Every count in those lines is computed from the loaded data, never typed in. The cars board lists counters from the domain list (`rental_counters.dart`) with the web's intro, and its count comes from that list. Once the sample dates are in the past, or a sample search fails, that board hides. PM decision 61 chose the web's sample searches; DESIGN.md's native line is corrected to match.
- Focus order: brand (with "Local demo" in development builds), display line, lead, the landmark, the vertical tabs, form rows in entry order, Search, boards (each title, its basis line, then its rows). The cove photograph is decorative and excluded.
- Live: the board's loading status ("Loading places", **new copy**) once; failures announce politely.
- States: filled ticket (no Lemon dot); empty ticket (the Lemon dot sits behind the first empty label and moves as rows fill); invalid on Search (the invalid cells' labels and rings turn Error, one Error Surface line under the ticket names what is missing with the exact sentences, for example "Enter a destination.", focus moves to the first invalid cell; Search is never disabled); search running (ticket locked, the action shows progress); Retry-After (the action disabled with "Try again in N seconds." under it). Board loading: row-shaped skeletons; board failure or offline: one Warning-tone notice under the ticket with the web's line "Live prices are unavailable right now. Search still works once the service is back." and the board hidden; empty catalog: board hidden.
- Large text: anchors stack, and the photo gap closes so text never sits on the bare photograph. The vertical tabs sit 28 pt apart, then 16, then 8 when that does not fit; past that the three tabs share the row evenly and every label drops to one smaller size so the widest fits whole: the row never scrolls, splits a word or truncates, and each tab stays at least 44 pt (48 dp) wide (R13.1). The Search action is always at full width under the party row. At 100% on the reference phones every vertical's Search action rests above the floating tab capsule on the first screen: the photo gap shrinks for the taller Flights and Cars forms, and on an iPhone choosing Flights or Cars also scrolls the page, instantly under reduced motion; choosing Hotels scrolls back (R13.1, F-R13-01).
- Landmarks: on Explore the landmark sits on the cove's foot above the tabs and the form shows none of its own (`TicketLandmarkAbove`); in the search sheet over results the form opens with it (3.5).
- Validation kept as tested: a dates error marks both date cells and each of them reads the message; a check-in or departure that became past overnight is refused inline when Search is tapped ("today" is read at check time); the error message under the ticket uses the exact `FieldRules` sentences ("Choose a check-in date from today onward.", "Choose a checkout date after check-in.", "Choose a departure date from today onward.", "Choose a return date after departure.", "Choose a return date within 365 days of departure.", "Choose dates within the next 18 months.", "Choose a different arrival airport.", "Choose a pick-up time in the future.", "Choose a drop-off after pick-up.", "Choose a rental of 1 to 30 days.", "This local time does not exist because of a clock change. Choose another time." and the rest). Party and cabin controls lock while a search runs.
- Follows: [Booking.com stays (switch above one search card, then live rails)](https://mobbin.com/flows/3b0d9a5a-648d-4b9b-8270-da55e4cc37aa), [Expedia vertical tabs above form](https://mobbin.com/screens/cb562cb0-9354-4a93-9b73-fd849d69d9c2), [Navan "Where to?" one display line and one search object](https://mobbin.com/screens/59c884b0-608d-48ce-8418-2d6ea25385a0), [Agoda destination with area counts](https://mobbin.com/screens/4950ecf4-6cc8-4556-8e0e-1b7cc664e3d9), [Airbnb home rails](https://mobbin.com/screens/a2b6fd8b-c770-4bf0-b40c-64e075d6c9df), [GetYourGuide editorial list sections (structure)](https://mobbin.com/screens/8c683be5-cf1f-4efc-a94f-6c38ca885903), [Mindtrip photo rails](https://mobbin.com/screens/81aeca17-1270-4f96-9737-1286923daf91); rejected: [Singapore Airlines promo carousel](https://mobbin.com/screens/344c0e6f-027a-420e-8fb4-daa066d6b454), [Marriott offer tiles](https://mobbin.com/screens/5140363e-6f79-4b7a-9668-ee6c8f050536). Grafted: [Klook transport home, search card over the photo](https://mobbin.com/screens/b30b7310-1c88-4dce-9d06-4f62b97d4e20), [Booking.com search card under the vertical switch](https://mobbin.com/screens/fbbc0b89-c2c0-418a-9333-38e71d8131aa), [Booking.com continue your search](https://mobbin.com/screens/08152060-564d-4535-8875-87614226a55c), [Marriott Bonvoy home with the search riding the hero](https://mobbin.com/flows/c8b29475-c884-4f30-9e9f-895042f11ffe).

### 6.5 Hotel search pickers

- **Destination** (large sheet / full-screen dialog): an autofocused clearable field, helper "City, area or property name", on-device recent searches (x to remove), "Places we cover" rows (city, region · N stays) from the browse search; typing filters locally; free text allowed. Over 100 characters shows "Enter a destination of up to 100 characters." in place. Follows: [Booking.com selecting a destination](https://mobbin.com/flows/f59f9d64-cb46-43d2-901b-9cdefc048475), [Marriott recent searches](https://mobbin.com/screens/fc237510-401d-4364-bd12-b719dac6f1b6).
- **Dates** (large sheet): Check-in and Check-out header fields (the end being set is Ink-underlined); vertically scrolling months; 44 pt day cells labelled with the full date and role; Ink start and end discs, a Lemon range band, today ringed, days before today and beyond 550 struck; the pinned summary "Fri, Jan 8 – Sun, Jan 10 · 2 nights" and an Ink "Done · 2 nights". Over 30 nights keeps the selection and shows "Choose a stay of 1 to 30 nights." above Done. No prices in cells. Follows: [Booking.com select dates sheet](https://mobbin.com/screens/42dd45a2-1924-4e6e-b0ac-36c76bca8721), [Airbnb dates in sheet](https://mobbin.com/screens/23a742f2-3a7f-4a72-81de-a7b1db81e339), [Agoda "OK (3 nights)"](https://mobbin.com/screens/92ae6687-d3b8-4a34-9adc-5eadd722539c).
- **Guests** (medium sheet): one stepper, bounds 1 and 9 disable the buttons, the title tracks "1 guest" / "N guests". No rooms or children (not in the contract). Follows: [Skyscanner searching for a hotel](https://mobbin.com/flows/2601bc84-5a79-4ff9-95bd-47e6b075fa0f).
- The overall hotel search flow: [Airbnb Where/When/Who sheet](https://mobbin.com/flows/23fbdb7f-bac4-484e-92ae-0267491d21cd), [Navan book a trip](https://mobbin.com/flows/7d0c7129-8dcd-43eb-9de1-c7ab264e24a2), [Expedia searching for a stay](https://mobbin.com/flows/c7b670a9-be5d-4972-9dc0-dc7d6583b67c).

### 6.6 Hotel results (renders `hotel_results_ios.png`, `hotel_results_android.png`, `hotel_results_updating_ios.png`, `hotel_results_failure_ios.png`)

- Layout: Desk ground. Nav: the back control (iOS glass circle, Android arrow) and the search stub capsule ("Toronto" over "Fri, Jan 8 – Sun, Jan 10 · 1 guest", the edit glyph described under `SearchStub`, PM decision 129). The title "Stays in Toronto" (title1, web wording; it never changes with state). Then the chip row "Refundable only" (Lemon with a check when on) and "Lowest total" (client sort). Then a reserved 3 pt progress slot, the reserved notice slot, the count line "2 stays" with the caption "Totals for 2 nights, taxes included" (**new copy**), and the cards.
- **Stay stub card**: a 28 document at an 8 inset; photo 20 radius at 2:1; face: name 21 / 730, place, "Lake View King · Fri, Jan 8 – Sun, Jan 10", the exact server tier line with its glyph and tone; stub (20 radius, stub tone): "Stay total · 2 nights", "USD 243.00 a night", an amber "USD 15.00 due at property" when present, and the total at 26 / 770 on the right. The whole card is one button named "View room: <name>, <place>, <room>, <dates>, <tier line>, stay total USD 486.00".
- Focus order: back, search stub, title, chips, notice (when present), count, cards, end of list. A new search lands focus on the title.
- Live: the count line is the polite live region ("Updating results" while re-searching); the notice is polite; iOS announcements through `SemanticsService` (decision 46). Count wording stays exact: "1 stay" / "N stays", "1 fare" / "N fares", "1 car" / "N cars", the counts of the loaded results.
- "Lowest total" stays a client sort of the loaded results by stay total (`stayTotalMinor`, or total plus property fee), as today. The tier line on hotel cards is new on mobile: the API sends it and cars already show theirs, but it needs the web's result-terms wording and a parity test, so it waits for PM approval (section 10). Flight cards carry no tier line (decision 26).
- States: first search: the real header and chips over three card-shaped skeletons that fade in after 300 ms, "Searching hotels". **Updating** (filter re-search, decisions 21, 25, 30): the chip is selected at once and keeps focus, the list dims to 60%, the 2 pt Ink line runs in the reserved slot, toggles are ignored until settled, nothing moves. **Failure**: an Error Surface notice in the reserved slot under the chips with the exact "This action could not be completed. Try again." and an outline Retry inside; the chip reverts and focus returns to it; the chip never moves (decision 46). **Retry-After**: "Try again in 12 seconds." in the same notice, Retry disabled until it ends, chips and Search held (decision 47). **4xx**: reverts with no Retry. **Offline**: a Warning notice "Connection interrupted. Check your connection and try again." with Retry, results kept. **Empty**: the exact "No stays match. Change the destination or remove the filter." with an outline "Change search" and, when the filter is on, "Show all stays" (**new copy**). End of list: a hairline and "Change search". Back from detail restores scroll position and focus on the opened card.
- Follows: [Booking.com searching for a property](https://mobbin.com/flows/8d8eb994-cbbb-423d-a4c3-ec42098c9678), [Expedia totals and refundable line](https://mobbin.com/screens/3d8826e5-8178-4998-8407-7fad9018bf8e), [Navan rate results with small count](https://mobbin.com/screens/faa620db-eba4-4715-aa9a-2f0484d9b317), [World of Hyatt filtering results](https://mobbin.com/flows/37a82881-0886-4764-8476-40724af6881c), [Vrbo skeleton](https://mobbin.com/screens/2052b6f4-d359-43b4-8f6d-0ea13b613ec0), [Qantas content kept offline](https://mobbin.com/screens/18f77caf-19d5-4199-98b4-a36f34096d23), [Airbnb no results with filters](https://mobbin.com/screens/6ce3bee2-db16-4065-8e66-ac1c8c331136); rejected: [IHG blocking spinner](https://mobbin.com/screens/5fac521f-e313-452a-b580-7edf1be7a889), [Singapore Airlines error modal](https://mobbin.com/screens/a9b20e78-a6da-4134-b2f2-2905ed65cbbc).

### 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`)

- Layout: a full-bleed photo (372 pt, top scrim for the status bar) with one glass back circle; a white sheet with 28 top corners slides 28 pt over it: a category pill (Desk, building glyph), the name (31 / 790), the place. The **stay route panel** (Desk, 24 radius): the room with the bed glyph and "1 guest"; Check-in 15:00 / Fri, Jan 8 · "2 nights" · Check-out 11:00 / Sun, Jan 10 on the route line; a hairline; "Times shown in Toronto time". "Your room": amenity capsules from the catalog. "Cancellation": the server terms sentence, then the timeline in one polite live region with only the steps the offer carries: "When you book" (the online amount), "Cancelling now" (the tier in force on the Lemon dot with an Ink ring, its exact line in the tier tone), "Check-in" (date, time, place). "Price details" (web heading): Per night, Base price, Taxes, the amber due-at-property line, then the double rule and "Stay total" at 30 / 770 with "2 nights · 1 guest".
- **The price stub**: Ink, 76 pt, 10 pt from the sides, floating above the home indicator over a scroll-edge fade. Left of the notched perforation: `USD 486.00` (21 / 760, the currency code in 74% white) with an up-chevron, over "2 nights · Jan 8 – 10". Right: the Lemon "Review final quote". Tapping the facts (or the custom semantics action "Show price details") opens the **price details sheet** (white, 32 top corners, grabber, medium detent): "Price details", the ledger, the double rule, "Stay total", the tier block; the stub is its foot. When the amount and the action do not both fit, the stub stacks: facts above a horizontal perforation with its two notches, the action full width. On detail that is the usual case on a phone ("Review final quote" plus the amount need about 361 pt and the capsule offers 358), so the detail stub is about 146 pt tall, and the page's bottom padding follows its real height. An amount is never truncated. At 150% text the stub unpins into the end of the page.
- Focus order: back, photo (labelled), category, name, place, route panel (read as one sentence: "Check-in Fri, Jan 8 15:00, Check-out Sun, Jan 10 11:00, 2 nights"), Your room, Cancellation, Price details, then the stub (facts, then the action).
- Landmark: the navigation title "Hotel details" (3.5). Catalog extras follow 4.8: the category pill, amenity glyphs and check-in and check-out times render only when the details carry them; `rating` never renders.
- A kind this build cannot show: the title "Trip details", the `UnsupportedKindNotice`, no price stub and no "Review final quote" (fail closed, as tested today).
- States: tier none: "No refund after booking." in a neutral block with the cancel glyph and no deadline step; late: the fee line plus "Free cancellation has ended."; a deadline passing while the page is open swaps to the exact ended sentence ("Free cancellation ended at … Get a fresh quote to see the current terms.") in the same live element, with no movement (decisions 8 to 10). Unavailable: the exact "This offer is unavailable. Go back to choose another." replaces the stub action with "Choose another room". Reduced motion: crossfade instead of the shared photo.
- Follows: [IHG full-bleed hero detail](https://mobbin.com/screens/71ae6abb-524e-46b9-af1a-63dceeabed6f), [Vrbo selecting a unit](https://mobbin.com/flows/f1c8177d-e76e-47ad-b414-bfee39470354), [Booking.com check-in/out facts](https://mobbin.com/screens/1a472580-fa63-4577-801b-671f9366cf02), [Vrbo cancellation policies](https://mobbin.com/flows/b44f3218-ce6b-44ed-8df0-223e6e84485f), [Agoda cancellation policy](https://mobbin.com/flows/e57df257-b1b8-4aba-9bb6-672bb88e52b4), [Airbnb sticky footer](https://mobbin.com/screens/526d1013-39fb-4ab4-816c-eb248b33fddd), [Trip.com hotel details](https://mobbin.com/flows/c0520c64-fc7d-45ad-9c22-c0306ea377fd), [IHG amount due at property](https://mobbin.com/flows/3a76df01-cf30-41e3-8225-afdd1fd56cd8). Price details sheet structure: [Careem summary sheet](https://mobbin.com/screens/749054a9-b32a-4475-b298-ab31eecb8743), [Airbnb price breakdown sheet](https://mobbin.com/screens/ef0e240d-a5d2-465c-bf1c-c34833b1a0c8), [Turo price details](https://mobbin.com/screens/fb3fd391-6b17-4c95-a810-a1ef06b9c0b1), [Fly Delta dock that opens a sheet](https://mobbin.com/flows/4894ce61-e650-4247-af04-40c39a40704b).

### 6.8 Flights

- **Flight search** (the Flights ticket on Explore): trip type segmented control; From and To codes at 40 / 760 with airport names, joined by the route line with the Lemon plane disc; a 44 pt round swap button on the seam (rotates 180 degrees in 200 ms, static under reduced motion); Depart and Return anchors, or "Add return" for one way, which switches to Round trip; the stub "1 passenger · Any cabin" and the Ink "Search flights"; Retry-After under the action. Exact validation under the failing cell, focus moved there; locked while a search runs. Follows: [American Airlines searching a flight](https://mobbin.com/flows/c3e5d399-71f0-40d6-8c47-a891f9f9e8c3), [Agoda searching flights](https://mobbin.com/flows/e46417f7-0fe0-49e8-9e5b-830834ee3904), [Navan searching flights](https://mobbin.com/flows/3481bbb3-76d6-4536-a310-9151e3eb69cf).
- **Airport picker** (existing `/flights/airports` route, restyled): titled "Departure airport" / "Arrival airport" as today ("Where from?" / "Where to?" is **new copy**, pending approval), an autofocused clearable "Search city or airport code", all airports listed before typing as code-first rows (code 20 / 740, airport and zone place under), the other end shown disabled ("Your departure" / "Your arrival"), matched text bold, the exact no-match sentence in the first row slot; choosing From opens To when To is empty; Cancel or Back leaves the value unchanged. Follows: [Skyscanner "Where from?"](https://mobbin.com/screens/e72e45bb-edd7-4ca3-a152-02c9e5c869e9), [Agoda "Flying from"](https://mobbin.com/screens/9701e1eb-1fb9-45b9-b7f7-de55517424b7), [Trip.com search airports](https://mobbin.com/screens/f7464a40-b948-4b1b-aedb-ffe6d88d6278).
- **Dates**: the shared calendar with Depart and Return header fields; 550-day horizon, return within 365 days. Follows: [Skyscanner dates](https://mobbin.com/screens/2c10a6c0-1e46-42c6-ba49-9ab8ed55de70).
- **Passengers and cabin** (medium sheet): Passengers stepper 1 to 9, a single-choice cabin list (Any cabin, Economy, Economy Light, Premium Economy, Business), the title tracks the choice, the stepper bounds disable its buttons, Ink "Done"; locked while a search runs. Follows: [Agoda passengers and cabin](https://mobbin.com/screens/01e71834-816b-486a-93eb-fdb673c72beb), [Singapore Airlines cabin and passengers](https://mobbin.com/screens/6a96e764-48fa-4ed0-a814-94ad7795ab0a).
- **Flight results**: search stub "YYZ → BZE · Sat, Jan 9 · 1 passenger", title "Flights from YYZ to BZE" (web pattern), chips "Refundable only" (server re-search, free or fee, same keep / revert / Retry rules), "Nonstop", "Lowest total"; the count "7 fares". **Fare stub card**: times at 24 / 700 tabular with codes and dates under them; the route line with the duration above and "Nonstop" or "1 stop · MIA" below (the stop is a dot on the line); an amber "Next day" chip by a next-day arrival; a return leg stacks under a hairline; stub: carrier · fare name and baggage on the left, the trip total at 20 / 720 with "trip total" on the right. First search: card skeletons, the header route line draws once. States as hotel results. Follows: [Booking.com flight results](https://mobbin.com/screens/7c5ed1ec-c33a-4fe3-b73a-62bba6cc2414), [Skyscanner flight results](https://mobbin.com/screens/592257d1-e720-4af2-a7fc-33a8c3322123), [Trip.com flight results](https://mobbin.com/screens/2912fe1e-1379-4f94-a989-735b52866b18), [Skyscanner results loading](https://mobbin.com/screens/823e5f0f-da55-460a-ab3d-1f710f35c59d).
- **Fare detail**: carrier and fare name, the route head read-only; a vertical stop timeline per leg (time 24 / 700, code and airport, the zone as a place, the layover callout "Layover in MIA · 1 h 35 min" on the Desk tone, the amber next-day marker); "Your fare" rows (Cabin, Baggage, Passengers); "Cancellation" timeline in its live region (every kind's heading reads "Cancellation", PM decision 95); "Price details" (base, tax, double rule, trip total); the price stub `USD 438.50` / "Round trip · 1 passenger" with "Review final quote". Unavailable: the exact sentence and "Back to flight search". Large text stacks the timeline labels. Follows: [Trip.com flight itinerary](https://mobbin.com/screens/3b492ed5-b5fa-45f0-a2ed-ad445147d581), [Agoda flight details sheet](https://mobbin.com/screens/323effd0-9127-4d76-9497-c843d6c006b8), [American Airlines flight details](https://mobbin.com/flows/a827b07c-804e-46c5-8c42-72c87337b665), [Klook ticket with time · duration · time](https://mobbin.com/screens/9ad73ef5-699b-443f-b4e4-da7126803d7e).
- **Kept from today (completeness review)**: the cabin list is exactly `Any cabin, Economy, Economy Light, Premium Economy, Business`, chosen on the device over the listed fares as today; its control keeps the label "Cabin / fare" and the passengers control "Passengers", inside the sheet. "Nonstop" and "Lowest total" stay client-side over the listed fares. "Refundable only" is the server re-search and, as today, a fare whose tier has ended on the device clock since the search is not kept. The landmark is "Fare details"; legs keep "Outbound · YYZ to BZE" / "Return · BZE to YYZ". Product truth: carrier, fare name (`cabin`), `baggage`, segments with `layover` and `layoverMinutes`, `dayOffset` and `durationMinutes` are in the details; flight numbers, aircraft, terminals and seat maps are not, and none is drawn. Empty results keep "No flights match. Remove a filter or choose different dates and airports."; the airport picker keeps "No matching airports. Try a city or airport code."; the counter picker keeps "No matching rental counters. Try a city or airport code."; car results keep "No cars match. Remove a filter or change the pick-up details.". Unavailable states keep their exact sentences: "This offer is unavailable. Go back to choose another." and "This return flight is unavailable. Choose a different return date or fare.", each with "Back to flight search", which returns to the Flights ticket with the selected dates (3.2).
- **Reading order**: flights ticket: landmark, trip type (selected state), From cell, Swap ("Swap departure and arrival airports", **new copy**), To cell, Depart, Return or "Add return", Passengers and cabin, Search flights, Retry-After. Results: back, search stub, title, chips, notice, count, cards. Each fare card is one button whose label carries every visible field in reading order (times, airports, stops, duration, fare, baggage, trip total). Fare detail: back, "Fare details", route head, each leg's stops in time order (time, airport, zone as a place), layover, Your fare, Cancellation, Price details, stub.

### 6.9 Cars

- **Car search** (the Cars ticket): Pick-up code at 22 / 700 with the counter name; "Return to a different location" (iOS Switch / M3 Switch with its existing subtitle) slides in Drop-off (200 ms, crossfade under reduced motion); date-and-time anchors with the started-24-hour day count from `RentalRequest.rentalDays`; the counter-hours sentence once; the stub "Driver age · 25–69" and the Ink "Search cars". Errors inline with the exact sentences, focus moved there. Follows: [Booking.com booking a car](https://mobbin.com/flows/0b2907c9-62ea-4197-a296-79113439ae9f), [Trip.com searching a car rental](https://mobbin.com/flows/35cb1f80-58bc-43c2-8a86-3226476aa774), [Booking.com car search age row](https://mobbin.com/screens/38333752-d639-4e38-844e-dcd546297e7c).
- **Counter picker** (existing `/cars/counters` route, restyled): "Pick-up location" / "Drop-off location", "Search city, airport or code", all counters before typing under sentence-case country headers (no flags), code first; drop-off lists only the pick-up's country; the exact no-match sentence. Follows: [CLEAR locations list (structure)](https://mobbin.com/screens/a200f1c2-fc39-460c-8b6b-2c0c3dc6d481), [Trip.com search airports](https://mobbin.com/screens/f7464a40-b948-4b1b-aedb-ffe6d88d6278).
- **Dates and times** (large sheet): header fields "Pick-up Fri, Jan 8 · 10:00" / "Drop-off Mon, Jan 11 · 10:00"; two slot rails "Pick-up time" and "Drop-off time" (30-minute, 24-hour, 44 pt pills from 07:00 to 23:00, selected Lemon, scrolled into view); the exact "Local time at … Counters open 07:00–23:00." sentence; then the range calendar, all in one scroll (decision 114); a pinned "3 days" and Ink "Done", pinned at every text size (decision 113); rule errors (order, length, clock change, horizon) inline above Done with the exact sentences. **Driver age** (small sheet): three choice rows 21–24, 25–69, 70+ with the exact explanation and "Done"; no wheel. Follows: [Turo trip dates](https://mobbin.com/screens/5290d23c-b924-4173-b863-0c009560b837), [Uber rental times](https://mobbin.com/screens/8f631f2a-1c92-4673-9298-8a9543bbe177).
- **Car results**: search stub "YYZ · Fri, Jan 8, 10:00 → Mon, Jan 11, 10:00", title "Rental cars at Toronto Pearson Airport" (**new copy**), count "13 cars", a class rail (client side), chips "Free cancellation only" (server re-search with `refundable=true`, decision 45), "Automatic", "Manual", "Sort" (choice sheet), "Filters" (sheet with "Show N cars" over loaded pages). **Car stub card**: class label, vehicle name with "or similar" lighter, the class illustration on a 20 radius Desk panel (or the labelled placeholder), a spec glyph row (seats, bags, doors, transmission, A/C), supplier · counter, the exact tier line; stub: the rental total with "3 days · USD 39.00 a day". "Show more cars" outline pill at the end. Follows: [Klook car results](https://mobbin.com/screens/84f3b138-5278-403e-920e-03caf5d02f9d), [Booking.com car results](https://mobbin.com/screens/0086805e-2955-4fa7-92f3-f469b13f5f59).
- **Vehicle detail**: class, name, illustration panel, supplier and counter; specs; a two-stop pick-up and drop-off timeline with "3 days" on the rail and "What to bring" (pick-up instructions); the web's checklist headings "What's included" and "Not included" (PM decision 84); the deposit as its own stamp row "Deposit held at the counter · CAD 200.00" with the exact hold sentence, never added to the total; the car tier timeline (free, late, ended, none); one "Price details" ledger ending in the double rule and "Rental total" with the caption "3 days" (no second "Paid online" ledger; PM decisions 98 and 108); the price stub `USD 132.21` / "Rental total · 3 days" with "Review final quote". Follows: [Klook car rental detail](https://mobbin.com/flows/2b1037f7-3ea1-4c9b-a0e6-b5ab7aecc2ac), [Turo included in the price](https://mobbin.com/screens/04a0a563-ec52-4b83-81a0-e080bb8817ba), [Booking.com car detail](https://mobbin.com/screens/a9bc7b70-344d-485c-8e5f-d33aa27d2972), [Booking.com price breakdown](https://mobbin.com/screens/27dd627b-d3ec-4719-bda6-2a927ffe6961).
- **Kept from today (completeness review)**. The car results controls exist today, and the redesign rehouses them without dropping any:
  - **Filters sheet** (on the "Filters" chip): Vehicle class ("Any class" plus the classes in the loaded results), Rental company ("Any company" plus the suppliers), Seats ("Any seats", "N or more"), as single-choice lists. "Show N cars" counts the loaded pages. As today, filters apply to every loaded page and to pages loaded later, and a filter kept across a new search that lacks its value behaves as it does now.
  - **Sort sheet**: "Sort by" with "Recommended" (the server's order), "Lowest price" and "Highest price".
  - **Transmission**: "Automatic" and "Manual" are one single-choice pair of chips; deselecting both means "Any transmission".
  - **"Free cancellation only"**: the server re-search (decision 45), the same chip identity and focus as today.
  - **Paging**: "Show more cars" follows `nextCursor`; while a page loads, a progress line labelled "Loading more cars" replaces it; a single page shows no control; a failed page keeps the list and shows its notice with Retry and the Retry-After wait; a new search drops a late page of the previous one.
- **Car search**: the switch keeps its subtitles "Same country only. A one-way fee applies." / "One-way rentals are not offered from this location.", and is disabled in the second case. A pick-up that becomes the drop-off resets one-way, as today. Driver age rows keep their spoken descriptions ("Driver aged 21 to 24", "Driver aged 25 to 69", "Driver aged 70 or older") and the exact rule sentences. Cells read "Pick-up · YYZ, Toronto Pearson Airport" (3.5).
- **Car card**: the mileage line (`CarLabels.mileage`) stays on the card beside the spec glyph row.
- **Vehicle detail headings**: the landmark stays "Rental details". The price section's heading becomes the web's "Price details", but its rows keep today's labels word for word ("Price before tax (rental and fees)", "Young driver fee", "One-way fee", "Sales tax on the online price", "Daily rate", "Rental total"). So do the counter rows ("Deposit held at the counter", "Each extra kilometre, paid at the counter", "Kilometres beyond the allowance", "Refuelling if the car is not returned full", "Additional drivers and child seats", "Protection products. Ask the rental company at the counter.") and the tier rows ("Prepaid rate", "Nonrefundable once booked.", "Free cancellation until 24 hours before pick-up", "Late cancellation, within 24 hours of pick-up", "Cancelling now, until pick-up at …", "From then until pick-up at …", "After the pick-up time", "No refund if cancelled now"). The test named "Price and terms labels …" asserts the row label, not the heading. Malformed car details fail closed with the `UnsupportedKindNotice` and no deposit row, as tested today. "This vehicle class is no longer available." keeps "Back to car search".
- **Reading order**: cars ticket: landmark, Pick-up, the one-way switch with its subtitle, Drop-off (when on), pick-up date and time, drop-off date and time, day count, counter-hours sentence, Driver age, Search cars. Results: back, search stub, title, class rail, chips, Sort, Filters, notice, count, cards, Show more cars. Detail: back, "Rental details", vehicle, specs, pick-up and drop-off timeline, What to bring, What's included, Not included, deposit, cancellation, Price details, stub.

### 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`)

- Layout: Desk ground; the inline title "Checkout" (iOS centred with a glass back circle; Android small top app bar, title left). The **quote document** (28): title 23 / 760 with "room · 1 guest" and a 56 pt photo; the dated route (times at 30 / 770, full dates under); "Times shown in Toronto time"; the double rule; **Final total** with `USD 486.00` at 38 / 800 baseline-aligned (the largest number on the page); the stamp "Quote expires" / "Wed, Dec 9, 2026 · 08:59 (Toronto time)" (static, no countdown, no colour change); the tier block with the quote's tier line. Hotels with a property fee add the pay-now / pay-at-property / stay-total rows above the double rule; cars add the deposit stamp. Then "Traveler details" (19 / 700) with "Use saved details"; `BrandField`s "Traveler name (optional)" (helper "As shown on the travel document") and "Contact email (optional)"; cars: "Lead driver" with "Lead driver name" (helper "As written on the driver's licence"). "Test payment" with the caption "Mock payment method" and the choice group ("Approved test payment", "Declined test payment", "Test payment with verification"; iOS trailing check, Android radio). The consent row: "I accept the total of **USD 486.00** and the booking terms."
- **The price stub**: left, the offer title over "Jan 8 – 10 · 2 nights"; right, the Lemon "Pay USD 486.00". Disabled (raised Ink, quiet text) until a payment and consent are chosen. At 150% text or with the keyboard open it unpins into the page after the consent row; its semantics always sort after consent.
- Focus order: back, quote document (title, route, final total, quote expiry, tier), traveler fields, payment group, consent, stub facts, Pay.
- Live: "Requesting final quote", "Checking payment", the repriced line, the expired alert, the declined sentence (iOS announcement kept), the pending status, the conflict status, "Retry paused".

| State | Treatment (exact copy kept) |
|---|---|
| Requesting final quote | The document renders from the offer; the total is a two-bar skeleton labelled "Requesting final quote"; the stub's Pay is disabled with no amount. The offer total is never shown as the quote. |
| Quoted | As rendered. |
| Repriced | "New quote. The previous total was USD 486.00." directly under the total on Warning Surface with an info glyph, polite; no strike-through; totals crossfade 150 ms. |
| Price changed (server `PRICE_CHANGED`) | The total clears to "The price changed. Review a fresh quote before you pay."; the stub action is "Request fresh quote". |
| Quote expired (watched instant) | In place, no movement: the total leaves, "This offer expired. Request a fresh quote or choose another offer." takes focus as an alert, the ended tier shows, the stub action is "Request fresh quote" (decisions 8 to 10, 13, 22). |
| Field errors | The exact FieldRules sentences under each field, Error ring and glyph; the first invalid field takes focus. |
| Processing | The pill keeps its width with progress and "Checking payment"; inputs read-only at 60%; Back held (edge swipe and predictive Back); nothing reflows. |
| Step-up | "Complete mock payment verification to continue." in the payment group; the stub action "Complete test verification". |
| Declined | The payment group scrolls into view with "The test payment was declined. Choose another test payment and try again." on Error Surface at its top; no row selected; name and email cleared; the warning haptic. |
| Pending / uncertain | The document keeps its face; its money area becomes a Warning status card: "Payment confirmation is pending. Retry to check the same purchase.", the reason line, and "Accepted online total" as a tabular row. The stub action is only "Retry same purchase" ("Checking purchase" in flight) with the Retry-After line under it. The purchase key is kept; no other payment is offered (decisions 23, 24). "Correct the traveler details, then retry the same purchase." when a field was refused. |
| Conflict, terminal (`QUOTE_USED`, `IDEMPOTENCY_CONFLICT`) | The face stays; price, terms, form, payment and consent leave; a neutral status card with the exact server sentence (decision 59: "This quote already belongs to a booking. Check My Trips." / "This purchase key already belongs to a different request."); the stub retires and two stacked pills follow: Ink "Check My Trips", outline "Back to results". The key is released (decision 29). |
| Unavailable / dates refused | The same status-card pattern with the kind's action ("Choose another room", "Back to flight search", "Back to car search"). |
| Retry-After | "Try again in N seconds." under the disabled action, "Retry paused", tabular. |
| Session ended | The sign-in sheet at medium detent over the page (6.3). |
| Signed out on arrival | The quote document renders from the offer with no total, the invitation block takes the traveler-details slot, and no quote is requested until sign-in. After sign-in the quote is requested in place, unless a pending purchase exists (then the recovery state), as today. |
| `QUOTE_EXPIRED` answering a same-key retry | The key is released and the page returns to "Request fresh quote" with the expired sentence, as tested today. |
| A deadline that passes while a payment is in flight | Nothing changes until the payment answers; only the server expires a sent purchase. A definitive refusal after the deadline then shows the expired state, and a confirmation sent before the deadline is left to the server (decision 22 tests). |
| A kind this build cannot show | The `UnsupportedKindNotice` and nothing to pay; no quote is requested (fail closed, as tested today). |

- **Price details on checkout**: the sheet opened from the stub's facts shows what the quote binds: "Final total" from the quote and, for hotels with a property fee, the pay-now / pay-at-property / stay-total rows. It never shows the offer's base and tax rows, because `Quote` has only `totalMinor` and the offer's breakdown is stale after a reprice (r4 open issue 2). The detail page's sheet keeps the offer's breakdown.
- **Kept strings**: "Traveler details" / "Lead driver" headings; "Use saved details" (shown only when saved details exist); "Traveler name (optional)", "Contact email (optional)", "Lead driver name" with an 80-character limit; "Test payment" and the group label "Mock payment method"; the three payment labels; the consent sentence; "Pay USD …", "Checking payment", "Complete test verification", "Request fresh quote", "Retry same purchase", "Checking purchase", "Accepted online total"; the consent row keeps key `checkout-consent`. Pay stays enabled when a payment and consent are chosen and validates the optional fields on tap, as today; `checkout_ios_full.png` shows this, with the email error and Pay enabled.

- Follows: [Booking.com sticky dock flow](https://mobbin.com/flows/4b416fa8-669a-410e-a2d5-f76b3e588874), [Airbnb identity card first](https://mobbin.com/flows/5b91784c-84a8-41e5-9f29-138275095d5f), [Trainline "held until" row](https://mobbin.com/screens/d298edad-9a0e-4d99-9678-c887964f0acf), [Peerspace old and new total](https://mobbin.com/screens/28471a72-c525-4aa1-ad10-766ecc730cd5), [Booking.com labels above, errors under](https://mobbin.com/screens/43375562-8f74-4d40-8283-0041c755c727), [Airbnb inline payment rows](https://mobbin.com/screens/0068a3ef-3af5-4e16-8676-e5eb3617d059), [Turo explicit consent before the action](https://mobbin.com/flows/407d1021-4615-4fb8-ace1-c6ec6c9b3648), [IHG total inside the button](https://mobbin.com/screens/c22fe527-84d9-4cb4-9f48-1e3f358f3355), [Booking.com car awaiting confirmation](https://mobbin.com/flows/0b2907c9-62ea-4197-a296-79113439ae9f), [Viator decline at the payment step](https://mobbin.com/screens/17684d4a-0325-4e1b-b93d-d591346f82e9), [Zocdoc already booked](https://mobbin.com/screens/3ae545ce-a65f-457d-b54d-a2fc387d9952), [CRED pay dock (structure; its countdown and struck price rejected)](https://mobbin.com/screens/c64dd8d1-e7be-4c92-9e1f-f18e08ede656); rejected takeovers: [Expedia blank processing](https://mobbin.com/flows/7d8fd010-ac36-4350-bdcb-b76312c30d59), [Shopee countdown](https://mobbin.com/screens/a39bcb4f-58e8-4a4f-8a1a-22db7f3d34e4). Grafted: [Swiggy pay dock](https://mobbin.com/screens/04972635-b301-49c0-b49c-d1e86dcf1743), [MoonPay status card](https://mobbin.com/screens/f5692db8-3524-4280-a7d7-cc85875837de).

### 6.11 Receipt and trip receipt (renders `receipt_ios.png`, `receipt_android.png`, `receipt_ios_full.png`)

- Layout: Desk ground; inline title "Trip receipt". One document split by the seam. Face: the status pill in words (mint with a check for "Booking confirmed" / "Ticket issued"; amber for every pending label; Error tone for "Booking declined" and "Booking needs attention"; neutral for cancelled) beside "Refresh status" (a 44 pt text action; pull to refresh does the same); "Updated 09:41" from the last successful read (**new copy**); the title 28 / 780; "room · place"; the booking reference block ("Booking reference", 21 / 740 tabular, +0.02em, a copy button "Copy booking reference", **new action**); the dated route; "Times shown in Toronto time · 1 guest"; "Traveler" or "Lead driver". Seam. Stub: "Payment" with its exact label (Paid in Success), "Refunded" when above zero, the double rule and "Accepted total" (30 / 770) or the hotel pay-now / pay-at-property / stay-total trio. A second document "Cancellation": "Cancelling now", the tier block, the generic terms once (hidden for late and none), an outline "Review cancellation" (hidden for tier none and while pending or held). A "Booking help" disclosure closes the page.
- Focus order: back, status (live), refresh, title, reference, route, traveler, payment, total, cancellation, help.
- Live: the status row is one persistent polite region; every change is announced and crossfaded.
- **Every status and its tone** (the words are `tripStatus()`'s, exact): "Booking confirmed", "Ticket issued": Success with a check. "Booking confirmation pending", "Ticket issuance pending", "Rental confirmation pending" (by kind), "Booking under review" (held), "Cancellation pending": Warning. "Booking declined", "Booking needs attention": Error. "Booking cancelled", "Booking status unavailable" (any status this build does not know): neutral.
- **Every payment label and its tone** (`_paymentLabel`, exact): "Paid": Success. "Authorized", "Pending", "Awaiting update": neutral. "Refunded", "Authorization released", "No payment collected": neutral. "Declined": Error. Labels sit under "Payment", left-aligned (4 / `LedgerRow`).
- **Cancellation rows kept**: "Cancelling now" with "Free until …", "USD 25.00 fee until …", "USD 40.00 late fee until …" or "Not available online" (tier none); "The free cancellation window has ended." under a late tier. When the trip carries no tier but a booked deadline that is still ahead, the row "Cancel before" with "<time> (<place>)" (`formatLocalTime` with the zone as a place); that row goes once the deadline passes, the trip is cancelled, or the booking is pending or held, all as tested today. "Fee tier" in the cancellation quote for cars.
- **Errors**: a failed refresh or cancellation request shows the mapped sentence in an Error notice under the status row, with the receipt kept. "Booking reference" shows `Trip.id`. A kind this build cannot show keeps the status, reference and money and shows the `UnsupportedKindNotice` instead of the trip sections, with no "Review cancellation".
- States: pending, held: an amber pill and a two-row progress (payment from `paymentStatus`, confirmation from the kind's pending label), a 4 s foreground refresh, no tier line until confirmed. Declined, needs attention: Error-tone pill. Cancelled: neutral pill, the stub muted, the dates struck, the refund tracker above the Cancellation document. Ended deadline: the exact ended sentence with "Refresh status to see the current terms.". After purchase the receipt replaces checkout: Back lands on detail, never on checkout; the Android predictive Back preview shows detail. Lemon never marks a status.
- Follows: [Qantas trip detail with booking reference and status](https://mobbin.com/flows/7fa216c4-1a6c-4f8b-a16c-90e6fe7f127e), [Navan receipt ledger](https://mobbin.com/screens/060a2e38-2a45-44c3-acc5-003dc32dddf0), [Turo receipt ledger](https://mobbin.com/screens/f20f38f0-cd9a-446a-affb-fa6be3199be8), [Booking.com status and reference](https://mobbin.com/screens/7e4cf245-d3db-442c-8b06-b38732818a96), [Tock code under status](https://mobbin.com/screens/30629f52-becc-4ead-9170-4d0fe7867819), [Klook confirmed in success colour](https://mobbin.com/screens/a5e505b6-a5e7-40fb-bf6f-f74349bcfc33), [Fly Delta trip card](https://mobbin.com/screens/864e798d-fa6b-4ea6-aa36-27b5a17fbebd).

### 6.12 My Trips (renders `my_trips_ios.png`, `my_trips_android.png`, `my_trips_ios_full.png`, `my_trips_ios_text150.png`)

- Layout: Desk ground; the large title "My Trips" (collapses to inline; Android large top app bar) with a 44 pt glass refresh circle labelled "Refresh trips" and pull to refresh; "Updated 09:41" (**new copy**). Groups in one scroll: "Upcoming", "Past", "Cancelled and declined" (**new label**), "Other bookings" for trips without dates; headers 17 / 680, no counts. Each entry: a **date gutter** (month, day 25 / 780 tabular, weekday; the next trip's day sits on the screen's one Lemon disc, which grows with text size) beside a **trip stub card** (24 radius, 8 inset): kind glyph and title; a route row with big anchors (hotels "Jan 8 —2 nights— Jan 10" at 21 / 760; flights and cars as codes at 24 / 760); a meta line for flights and cars; status pills in words plus "Refund pending" (amber) or "Refund settled" (mint); the stub with meta and the amount at 17 / 720. Cancelled entries use secondary ink with struck anchors. Each trip is listed once. The whole card is one button named "View trip: <title>, <status>, <from> to <to>".
- A pending purchase panel above the groups: Warning tone, "Payment confirmation is pending. Retry to check the same purchase." and an Ink "Retry same purchase" (single flight disables every other action). A retry that books opens that trip's receipt. A retry answered `QUOTE_USED` or `IDEMPOTENCY_CONFLICT` releases the key: the panel leaves, the list reloads, and the server sentence stays in an Error notice under the title (decision 29, as tested today). "Load more trips" outline pill at the end.
- Product truth for the stubs: the hotel stub reads `details.destination` and `details.room`, flights read segment codes, `durationMinutes`, stops and `cabin`, cars read the counter codes and `rentalDays`. A trip of a kind this build cannot show is listed once, with the receipt glyph, its title, its status words and its total, and no route row. The "Loading trips" progress label is kept.
- Grouping and paging interact: trips arrive newest-booked first, so an upcoming trip booked long ago can arrive on page two and join "Upcoming" only after "Load more trips". Section 10 asks the PM to choose between keeping the button and loading every page, as the web account page does.
- Focus order: title, refresh, pending panel, groups in order, Load more.
- Live: refresh progress and results are polite; focus stays on the refresh control.
- States: first load: three skeleton stubs with gutters; refresh with a list: a 2 pt progress line under the title, list and focus kept; **empty**: a dashed Control Border outline in the shape of a stub with the exact "No bookings yet. Search Hotels, Flights or Cars to plan a trip." and one Ink pill to Explore (**new action**); signed out (My Trips B, PM decision 138): the invitation block (lead line, Ink "Sign in", "Create account" text action), then, 44 pt below it, Explore's "Coast to coast, and beyond" exactly as Explore sets it (title, basis line, place rows) from the same sample search: row skeletons ("Loading places") while it loads, nothing when it failed, found no places or its dates have passed. A place row shows Explore, back on its first screen, and opens that city's hotel results as Explore's own row does; error: an inline notice under the title with Retry inside, the last list kept, Retry-After respected; session ended: the sign-in sheet, no stale trips. At 130% text and above the anchors stack.
- Follows: [Air NZ trips with a date column (structure)](https://mobbin.com/screens/21121a37-d59a-4aae-bb7e-c4281204852a), [Qantas trips grouped by date](https://mobbin.com/screens/8f6f9d0f-d3fb-448f-837b-4ff90ad8ef82), [Qantas upcoming flow](https://mobbin.com/flows/15868133-041a-45e3-9c61-d211fb6309c8), [Fly Delta My Trips with last-updated line](https://mobbin.com/flows/67c6592c-3e21-4692-9f20-da1017f9a54f), [Booking.com bookings](https://mobbin.com/flows/8910aa8e-ce5c-4b8d-be13-a4baca62520e), [Marriott trips empty](https://mobbin.com/screens/cf4b3cf1-5e65-46d4-873c-a15a43267996), [GetYourGuide past and canceled](https://mobbin.com/flows/2362b3a3-f573-4553-9625-e13fcfe19f9f); rejected: [Agoda cross-sell inside trips](https://mobbin.com/screens/dcf4feee-9ea1-4c59-b25c-a18b020cbc08), [Fly Delta countdown photo card](https://mobbin.com/screens/26a84e12-d018-47ec-b1bf-49dd6e184009).

### 6.13 Cancellation, cancelled, refunds

- **Entry**: "Review cancellation" sits under the "Cancelling now" line, so the cost is read before the tap; tapping requests a quote (single flight, progress inside the pill); failures stay on the receipt under the button.
- **Cancellation quote sheet**: iOS sheet with grabber at content height; Android modal bottom sheet with predictive Back. Title "Cancellation quote"; a small stub naming the trip (glyph, title, dates); "Fee tier" (cars); "Fee" and "Refund to original payment" with the refund at figL under the double rule; one tier sentence; the stamp "Quote expires Wed, Dec 9, 2026 · 08:47 (Toronto time)" (no countdown). Pinned stacked actions: Ink "Confirm cancellation", outline "Keep booking". "Keep booking", swipe down, scrim tap and Back all mean keep, the quote is cleared and focus returns to "Review cancellation". While confirming: not dismissible, both actions disabled, progress inside Confirm. Expired while open: the actions are replaced in place by "This cancellation quote expired. Review cancellation again to see the current fee." and "Review cancellation". An uncertain error keeps the quote and allows the same confirm; `CANCELLATION_DEADLINE` shows the server message and refreshes the receipt to tier none; Retry-After under the actions. No reason survey and no Yes/No alert.
- **Refusals kept word for word**: "Cancellation is no longer available.", "This trip cannot be cancelled online. Check the booking terms." and any other mapped sentence show on the receipt under "Review cancellation", and the quote is cleared unless the failure is uncertain. A prepaid rental, tier none, or a trip without the `cancel` capability shows no "Review cancellation".
- **Confirmed**: the sheet closes; the receipt updates in place: the status crossfades to "Booking cancelled" or "Cancellation pending", focus moves to it, a polite announcement and the success haptic; the route mutes with struck dates; "Review cancellation" leaves. No success page.
- **Refund pending and settled**: an Ink panel, the receipt's only Ink surface, above the Cancellation document: three steps from server state only, "Booking cancelled", "Refund pending", "Refund settled"; the current dot Lemon, later dots hollow at 30% white; text white and 74% white; "Refunded" with its amount only when `refundedMinor` is above zero; no dates or estimates. Settled fills every step with a Lemon check on the last and a mint "Refund settled" pill; the fill runs once (240 ms) on a change during the session, never on first render. 4 s foreground refresh while pending.
- Follows: [Airbnb cancelling a reservation](https://mobbin.com/flows/1fc3307f-6975-43c7-a067-5b35865f3dbd), [Trainline refund overview](https://mobbin.com/screens/1650f9a6-33ae-482f-8f8e-378c7dea3ac8), [Navan confirm cancellation sheet](https://mobbin.com/screens/41f3c954-558c-43b0-b0a8-9a1270720887), [Agoda cancel booking sheet](https://mobbin.com/screens/ccdf194b-a86e-450c-af05-7bbd2805d658), [Rivian safe action as a full button](https://mobbin.com/flows/d40e081f-2e21-45d9-ade8-f552aab3a392), [Trip.com cancellation status](https://mobbin.com/screens/8e72b294-a62b-46ff-b4b7-f4613f4260ab), [Too Good To Go cancellation status](https://mobbin.com/screens/acfd8d83-7da5-4fee-97ba-93f70147bde6), [Booking.com cancelled booking detail](https://mobbin.com/flows/b35f7c47-3441-47db-89e4-6ab3848c489d); rejected: [Marriott "Are you sure" alert](https://mobbin.com/screens/fde741df-34f5-48a1-a44d-4b5e857cbf36), [Viator reason survey](https://mobbin.com/flows/fe3e0b1c-994d-4f62-9422-cce26f76d112).

### 6.14 Account, saved details, help

- **Account, signed in**: Desk ground, the large title "Account", an identity row (Ink disc with the user glyph, "Signed in with email"), inset grouped lists (20 radius white groups, 12 radius rows at an 8 inset, indented hairlines, chevrons): Traveler details (value "Saved" / "Not saved"), Help with a booking, Security (Email and password; Passkeys reserved and hidden), About (Terms, Privacy, version, "Local demo" in dev builds only). Sign out last in its own group in Error text with a native confirmation and a busy state; the tab then flips in place to signed out with focus on its title. Follows: [Booking.com logging out](https://mobbin.com/flows/df284bbf-47da-4804-a40f-4d35bb7131a4), [Agoda logging out](https://mobbin.com/flows/e811dc9e-44ae-45ef-9f68-754f3c5d097d), [Navan logging out](https://mobbin.com/flows/a5d597ea-89d6-4c38-8e90-d65d339e1826), [Marriott Bonvoy logging out](https://mobbin.com/flows/5daef9c1-04ac-4c0f-ad11-b82695820287).
- **Rows with nothing behind them do not ship** (completeness review). "Security (Email and password)" has no screen or endpoint (there is no password change or reset in the API), so it is removed, and Passkeys stays hidden. "Terms" and "Privacy" exist only as web pages (`apps/web/src/app/terms`, `privacy`), so opening them needs an in-app browser and a new dependency; they stay hidden until the PM decides. "Help with a booking" depends on Travel support (below). The version row reads a build constant passed with `--dart-define` (no new package); without it, the row is hidden. With all of those still open, the signed-in Account has the identity row, "Traveler details", About with the version and, in development builds only, "Local demo", and Sign out.
- The identity row shows `session.accountLabel` exactly ("Signed in with email", or the test traveler's name in development builds). Sign out shows its busy state while `session.changing`. Signing out returns home with no sign-in sheet (as tested), and the Account tab flips in place.
- **Account, signed out**: the same title; the invitation block (the existing lead line, Ink "Sign in", "Create account" text action) raising the sheet; Help and About still work.
- **Saved details strings kept**: the consent row "Save these details for future checkouts", "Save traveler details" (busy "Saving"), "Remove saved details", "Retry loading details", "Loading account", "Traveler details saved.", "Saved traveler details cleared.", and every `FieldMessages.saved*` sentence. Masking the saved name and email with a reveal toggle is a privacy change that r1 asks the PM to confirm. Until then the saved document shows them in full, as today.
- **Saved traveler details**: skeleton while loading ("Loading account"); inline error with "Retry loading details" and the wait; not saved: the consent sentence as purpose and a dashed "Add traveler details" slot; saved: a small document with name and email masked and a reveal toggle; Edit opens an editor sheet (`BrandField`s, helper "As shown on the travel document", a full-row consent checkbox, a pinned Ink "Save traveler details" enabled only with consent); "Remove saved details" with a destructive confirmation. Success as a toast or snackbar ("Traveler details saved.", "Saved traveler details cleared."), polite. Every `FieldMessages.saved*` string and the `error.field` mapping are kept. Follows: [Skyscanner adding a traveler](https://mobbin.com/flows/ff49d725-d350-4484-8c3e-e1411ffd5456), [Navan personal info](https://mobbin.com/flows/fc52b7b3-f29d-485f-8487-f9a4c8a0075e), [Klook saved details masked](https://mobbin.com/flows/be7b7e8b-c864-4cbe-b89a-9906ecdfba68), [Instacart saved toast (structure)](https://mobbin.com/screens/bc478762-103f-4e2c-ab1a-b8d2e60ec3a7).
- **Travel support** (Read mode, **needs PM approval**: it is a new screen, and the receipt's "Booking help" already covers the one support text the app has today): reuses the web /support lead and three topics (Find a receipt, Cancel a booking, Check a pending status), each opening My Trips. The receipt's "Booking help" disclosure expands in place to the exact paragraph ("Hide booking help") with the reference. No chat, phone, email, search or response times. Follows: [Urban Company help from a booking (structure)](https://mobbin.com/flows/a4d9b68e-8488-4a92-be56-b27e2e88e09f), [Trip.com customer support](https://mobbin.com/flows/b0e60342-a837-4b4a-819b-7d2ee8eee9f3), [Viator help center](https://mobbin.com/flows/06824ed7-2641-4bdc-b93e-83432f1cf15d).

### 6.15 Cross-cutting states

| State | Rule |
|---|---|
| Loading | Skeletons shaped like the final card or row (Desk blocks, the same radii, one 1.2 s sweep, static under reduced motion), one polite status per region with the existing labels ("Searching hotels", "Requesting final quote", "Loading account"). Re-fetches keep content and use the updating treatment. Never a centred spinner over content. |
| Offline | Per request, in the failing region: a Warning-tone notice with the wifi-off glyph, "Connection interrupted. Check your connection and try again." and Retry inside; previous content kept; an uncertain purchase keeps its key. |
| Server error | An Error Surface notice in the failing region with the mapped `messageForCode` sentence and Retry inside; money and order identity never blank. |
| Empty | Region-only: a dashed outline or a 48 pt Desk disc, the existing sentence, one named action. No mascots. |
| Toasts | Transient success only; never an error or a money outcome; never Lemon for status. |
| Live status | A status pill in words, a short step list for pending money flows (API states only), and "Refresh status" in one persistent polite live region; the "Updated HH:MM" stamp sits outside it so a pending booking's 4 s refresh never announces a new time (PM decision 78). |
| Retry-After | Every request that answers with Retry-After holds its own action with "Try again in N seconds." and the fixed label "Retry paused" (`RetryGate`). A 429 without Retry-After offers Retry at once. The wall clock ends a wait that ticks missed while suspended. |

Error sentences kept word for word from `travel_failure.dart`, among them "Connection interrupted. Check your connection and try again.", "This action could not be completed. Try again.", "The service is busy. Wait a moment, then try again.", "Too many attempts. Wait a few minutes, then try again." and "Too many attempts. Wait 15 minutes, then try again." (sign-in), "This item is unavailable. Refresh or go back to choose another." (404), "This item is not available to your account." (403), and "Check your previous purchase before starting a new one.".

Follows: [Fresha no internet in results (structure)](https://mobbin.com/screens/b6f7d349-7d9f-466f-87ce-a2ed5c95b585), [Qantas trips offline](https://mobbin.com/screens/18f77caf-19d5-4199-98b4-a36f34096d23). [Whering error in place (structure)](https://mobbin.com/screens/a51e3129-3023-4ec3-92ee-0e7643a7bd08). [Agoda no results](https://mobbin.com/screens/92c8ae6d-a108-44a7-b5e2-bb6abf59e677), [Vrbo end of results](https://mobbin.com/screens/e81c55eb-fd17-4a4c-9541-c649f264fcfd). [Singapore Airlines flight status freshness](https://mobbin.com/flows/14ad4343-2f8b-4aa7-ad3e-d260a7171369).

### 6.16 System pages (added by the completeness review)

- **Unavailable page** (`UnavailablePage`, from `onUnknownRoute` and from a route whose path does not match its arguments): Desk ground, the platform navigation bar with Back and the title "Unavailable", one neutral `InlineNotice` with the exact "This screen is unavailable. Go back and try again." and no other action. Back is the only way out, which is why there is no second button. No illustration, no error code. Focus lands on the title; the sentence follows.
- **A kind this build cannot show** (an `OfferKind` added on the server before the app knows it): detail shows "Trip details" and the `UnsupportedKindNotice` with no stub; checkout shows the notice and requests no quote; the receipt keeps status, reference and money and replaces the trip sections with the notice; My Trips lists the trip once with the receipt glyph. "This trip type is not available in this version of the app." remains the mapped server error.
- **Configuration and secure storage errors**: 6.1.
- Follows: [Air NZ error with one way out](https://mobbin.com/screens/2eafb709-1cb8-4354-8cc1-0b7f7d000e8f), [Subway unable to load product, with Go back (structure)](https://mobbin.com/screens/b8bbfbfb-5299-41c5-a7c5-4874daafc3ad); rejected: [Singapore Airlines error modal](https://mobbin.com/screens/a9b20e78-a6da-4134-b2f2-2905ed65cbbc) (a modal for a page-level state). Both found by the completeness review's Mobbin search (iOS, "travel app page unavailable error with a button to go back").

## 7. Accessibility

- **Targets**: 44 pt iOS, 48 dp Android, 8 dp apart; `Pressable` enforces the minimum.
- **Contrast**: section 4.1. Status is always a word, with a glyph for tiers. Lemon is never text.
- **Semantics**: `Amount` exposes the exact formatted string; each card is one button with a full sentence label; the tab bar, vertical switch, chips and choice rows expose selected state; route rows read as one sentence because the span capsule can drop at large sizes; glyphs are excluded; the price stub reads facts then action and sorts after the page (consent before Pay) and exposes "Show price details" as a custom action.
- **Live regions**: one persistent polite region per status area; focus stays on the control that started a change (chip, refresh, Review cancellation); the first invalid field takes focus; iOS announcements through `SemanticsService` where tests require them (decision 46).
- **Text scaling**: verified in the comps at 130% and 150%; required to 200%: anchors and dated routes stack, the ticket stub and the price stub stack, the price stub unpins at 150% on detail and checkout, the date-gutter disc and rails grow, status pills and tier lines wrap, labels move above values. An amount is never clipped or ellipsized.
- **Reduced motion**: every moment in 4.6 has its fallback; the cove never moves.
- **Dark appearance**: out of scope for this release (DESIGN.md is light-only); token roles are named so a dark scheme can be mapped later, with the Ink stub's dark counterpart a raised Ink step and the photo outline switching to white at 8%. Behaviour with the system in dark mode, Increase Contrast and Bold Text: 4.9 and 4.2.
- **Orientation and large screens**: 3.6.

### 7.1 Reading order (VoiceOver and TalkBack)

Each screen's semantics order follows its visual order, with three exceptions that hold everywhere: floating chrome is read after the page (the tab bar last on roots; the price stub after the page, with consent before Pay); decorative imagery (the cove, card photos that the card label already describes, route dashes, glyphs) is excluded; and each card or row is one node with one full label. On Android this is enforced with `Semantics(sortKey: OrdinalSortKey(...))`. On iOS, traversal follows the same keys.

| Screen | Order |
|---|---|
| Explore | 6.4; then the boards' titles, leads and rows |
| Destination picker | Cancel or Close, title, search field, recent rows (each "Toronto, recent search" with a separate "Remove Toronto from recent searches"), "Places we cover" rows |
| Dates sheet | Cancel, title, Check-in and Check-out fields (the one being set marked selected), each month's heading, days ("Friday, January 8, 2027, check-in"; "in your stay"; "today"; "unavailable" for struck days), summary, rule error, Done |
| Guests, passengers | One adjustable node ("Guests, 1 guest", increase and decrease actions); the visible minus and plus buttons are excluded from semantics so nothing is read twice; then Done |
| Airport and counter pickers | 6.8 and 6.9; the other end's row reads "Your departure, unavailable" |
| Results, detail (each vertical) | 6.6, 6.7, 6.8, 6.9 |
| Price details sheet | Title, ledger rows, total, tier block, then the stub's action; closing returns focus to the stub's facts |
| Checkout | 6.10 |
| Receipt | 6.11 |
| Cancellation quote sheet | Title, trip stub, fee tier (cars), fee, refund, tier sentence, expiry stamp, Confirm cancellation, Keep booking |
| My Trips | 6.12 |
| Account | Title, identity row, each group's rows top to bottom, Sign out |
| Saved traveler details | Title, state line, document fields, Edit, Remove saved details |
| Sign-in sheet | 6.2 |
| Unavailable page | 6.16 |

### 7.2 Text at 200%

Each screen was specified at 100%, rendered at 130% and 150%, and must hold at 200% (`TextScaler.linear(2)`) with no overflow, no clipped amount and no truncated label. The existing tests already lay out the cars form, results and details at 200%.

| Element | At 200% |
|---|---|
| Tab bar | Labels at the 1.5x cap, bar taller (3.1) |
| Vertical switch | The flight trip-type switch: glyphs dropped from 175%; scrolls sideways at 200% (6.4). Explore's vertical tabs never scroll (6.4) |
| Search ticket | Anchors stacked, the span capsule between them; the stub stacks Guests above a full-width action |
| Chip rows | One sideways-scrolling row at a fixed height (decision 108); the chip under the finger never moves during a re-search (decision 46), as tested at 2.6x and 3.1x |
| Result cards | Photo kept at 2:1, text wraps, stub stacks the total under its labels, left-aligned |
| Route panels, dated routes, flight legs | Anchors stack; the route line becomes a short vertical rule between them |
| Price stub | Unpinned into the page (from 150%), stacked |
| Ledger rows | Labels above values; amounts never ellipsized |
| My Trips | From 175% the date gutter becomes a dated line above each stub ("Fri, Jan 8", with the Lemon disc for the next trip), so the stub keeps the full width |
| Sheets | Open at the large detent from 150%. Picker sheets scroll as one and keep Done pinned at every size (decisions 109, 113); sheets with money actions unpin their actions into the end of the scroll from 150% (decision 100) |
| Calendar | Day cells grow to a seventh of the width (at least 44 pt) and the numerals scale with them |

### 7.3 Focus and scroll under floating chrome

A focused field or control is never hidden under the tab capsule, the price stub or the keyboard. Pages carry bottom padding for the floating chrome, `Scrollable.ensureVisible` and the text field `scrollPadding` include it, and the price stub unpins when the keyboard opens (6.10).

### 7.4 Status announcements kept

Every existing progress and status label stays: "Restoring session", "Loading account", "Loading trips", "Searching hotels", "Searching flights", "Searching cars", "Updating results", "Loading more cars", "Requesting final quote", "Checking payment", "Checking purchase", "Saving", "Signing in", "Creating account", "Retry paused", and the field-error prefix "Error: " that `FieldError` gives its message.

## 8. Behaviour contracts (presentation changes; these do not)

From `docs/qa/testing-strategy.md` decisions 1 to 51 as they touch mobile, and the r4 and r5 research tables:

1. **Exact copy, parity-tested with web and the API** (decisions 19, 26, 40, 48, 50): every `FieldRules` / `FieldMessages` sentence ("Enter at least 2 characters for the traveler name.", "Use 90 characters or fewer.", "Remove line breaks and hidden characters from the name.", "Enter a contact email like name@example.com, or leave it blank.", "Enter the lead driver's name as it appears on their licence." and its 80-character variant, "Enter a destination.", "Enter a destination of up to 100 characters.", "Choose a stay of 1 to 30 nights.", the date and rental rule sentences, "Use at least 15 characters: N more to go."); every cancellation, checkout, receipt and trips string in r4 and r5 section 7, word for word; `tripStatus()` and payment labels.
2. **Formats**: amounts as "USD 486.00"; expiry and deadlines as "Wed, Dec 9, 2026 · 08:59 (Toronto time)"; 24-hour times; zones as places; never ISO, IANA ids, "UTC" or 12-hour (decisions 11, 13).
3. **Tiers** (decisions 8, 9, 18, 19, 26): ended counts as late; late and none never show a free promise and hide the generic terms; tier none hides the cancel action; result cards say "Free cancellation has ended." / "The cancellation deadline has passed." with no date; the summary follows the quote, not the offer read when the page opened; a watched instant swaps in place without movement; sleep and resume re-check on resume, no timers run while asleep (decision 10).
4. **Refundable filters** (decisions 21, 25, 30, 45, 46, 47): hotels and flights (free or fee) and cars (free, `refundable=true`) are server re-searches that keep results, the chip row and focus; the chip stays enabled and focused, toggles are ignored while searching, the count is polite; on failure the chip reverts and Retry sits in the notice after the filter row; the chip's global rect never changes; Retry-After holds chips and Search with a countdown; iOS announcements via `SemanticsService`.
5. **Checkout** (decisions 20, 22, 23, 24, 29, 44): single flight; checkout opens at most once per offer; Back held while a purchase is in flight; an already-expired quote is left to the server; the purchase key is kept while the outcome is uncertain (lost connection, 5xx, 401, 403) and released on `IDEMPOTENCY_CONFLICT` and `QUOTE_USED` with its Keychain / Keystore entry, ending in the terminal state with "Check My Trips" and "Back to results" and no further purchase call; decline clears the payment choice, name and email; step-up swaps the Pay label.
6. **Navigation**: the receipt replaces every checkout route and Back lands on detail, a second Back on results (decision 20); "Check My Trips" pops to root and selects My Trips; results and the search ticket keep their state across Back. "Back to results" in the terminal checkout state keeps its label and now returns to the pushed results route, the new home of what today is Explore with results under the form.
7. **Trips and receipts**: My Trips lists each trip once and reloads once after returning; the receipt refreshes every 4 s while pending in the foreground; single flight on refresh, quote, confirm and purchase retry; an uncertain cancel keeps its quote.
8. **Session** (decision 15): "Your session ended. Sign in again."; outside checkout the app pops to root and raises sign-in; inside checkout the page stays, entered data for the ended account is cleared, and no Pay shows while signed out.
9. **Accessibility mechanics**: polite live regions, focus retention, 44 pt / 48 dp targets, AA contrast, text scaling to 200%, reduced motion.
10. **Test hooks**: every existing `ValueKey`, semantics label ("Refresh trips", "Searching hotels", "Updating results", "Retry paused", "Requesting final quote", "Restoring session", "Loading account", and the rest of 7.4) and the widget types tests find by (`FilledButton`, `OutlinedButton`, `TextButton`, `FilterChip`, `TextField`, `Switch`, `NavigationBar` on Android) survive, or are replaced through the finder contract in `test/support/finders.dart` before any screen changes (see the work plan).
11. **Product truth**: only contract fields render (`Offer`, `Quote`, `Trip`, `CancellationStatus`, `CancellationQuote`, `CarDetails`, contract 1.2.2). No ratings (the mock catalog's `rating` key is not in the contract), reviews, maps, pins, counts across unloaded pages, refund dates or estimates. Prices, quotes, terms and refunds come only from the server; the client formats them with the existing presenters (`travel_format.dart`, `cancellation.dart`, `field_rules.dart`, `retry_gate.dart`, `deadline_watch.dart`) and computes no rules.
12. **Screen landmarks** (3.5): each screen's existing title string stays as exactly one `Text`, which is also the route name; ticket cells read "<label> · <value>"; amounts are one `Text.rich` with the exact "USD 486.00" plain text (5, `Amount`).
13. **Fail closed** (6.16): an unknown route or a path whose arguments do not match it opens the Unavailable page; a kind this build cannot show, or malformed car details, shows the unsupported sentence and offers nothing to pay or cancel.
14. **Retry-After everywhere** (6.15): search, filter re-search, quote, purchase retry, trips, receipt refresh, cancellation, sign-in and saved details each hold their own action with the countdown.

## 9. Renders

All at device resolution in `/private/tmp/claude-501/s/648594251733/scratchpad/mobile-redesign/final/renders/` (iPhone 17 Pro 1206 x 2622 at 3x, 402 x 874 pt; Android 1080 x 2400 at 2.625), rendered by `test/goldens/final_comps_test.dart` with Geist loaded through `FontLoader`, real blurred shadows and a drawn status bar.

| Screen | iOS | Android | States and checks |
|---|---|---|---|
| Explore | `explore_ios.png` | `explore_android.png` | `explore_ios_full.png`, `explore_ios_text150.png` |
| Hotel results | `hotel_results_ios.png` | `hotel_results_android.png` | `hotel_results_updating_ios.png`, `hotel_results_failure_ios.png` (Retry-After) |
| Hotel detail | `hotel_detail_ios.png` | `hotel_detail_android.png` | `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png` (stacked stub), `price_details_sheet_ios.png` |
| Checkout | `checkout_ios.png` | `checkout_android.png` | `checkout_ios_full.png` (email error), `checkout_ios_text150.png` (stub in flow) |
| Receipt | `receipt_ios.png` | `receipt_android.png` | `receipt_ios_full.png` |
| My Trips | `my_trips_ios.png` | `my_trips_android.png` | `my_trips_ios_full.png`, `my_trips_ios_text150.png` |

Not rendered in this round (specified above; the build adds goldens for them with the same harness): flight and car tickets, pickers, results and detail; sign-in; account; saved details; the cancellation sheet; the refund tracker; skeletons, empty and offline states; the Unavailable page and the unsupported-kind states; every screen at 200% text and with Bold Text; Increase Contrast; iPhone landscape; iPad and Android tablet widths (600 and 840); dark appearance (system dark with the light app).

### 9.1 Render review (completeness review, all 24 PNGs read)

The renders hold the brand: Geist throughout, Ink actions on white, Lemon only on selection, next and the stub action, tier tones as on the web, no ratings, no maps, no invented counts, real shadows instead of outlines. The redesign does not read as stock Material. These defects must be fixed in the build (and in the goldens when they are next produced):

| Render | Defect | Fix (where specified) |
|---|---|---|
| `explore_ios.png`, `explore_ios_full.png`, `explore_android.png` | Board prices ("From USD 213.50 a night · 2 stays", "USD 243.00 a night") with no dates or party, against the Live Numbers Rule; the ticket has no "Find a stay" landmark | 6.4 board basis lines; 3.5 |
| `hotel_results_*.png` | The search stub's trailing sliders glyph promises filters that hotels do not have | 5 `SearchStub`: edit glyph |
| `hotel_results_failure_ios.png` | During the 12-second Retry-After wait, "Retry" reads as enabled (grey text on white) | 5 `InlineNotice`: visibly disabled |
| `hotel_detail_ios.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png` | The stacked perforation has no notches, and the facts' chevron still points up while the sheet is open. The stacking itself is right: on a 402 pt phone, "Review final quote" (about 205 pt with padding) and the amount with its line (about 140 pt) do not fit in the 358 pt inside the capsule, so the detail stub stacks even at 100% and is about 146 pt tall. Only checkout's "Pay USD 486.00" beside the title fits the 76 pt capsule. 6.7 is corrected to say so. | 5 `PriceStub`; 6.7 |
| `checkout_android.png` | The stub's lower edge sits over the gesture handle | 5 `PriceStub`: above `viewPadding.bottom` |
| `receipt_*.png` | "Traveler · Sample Traveler" and "Payment · Paid" are right-aligned text values, which is the key and value table DESIGN.md refuses | 5 `LedgerRow`: text values under their label |
| `my_trips_android.png` | The iOS glass refresh circle on Android | 3.1: a top app bar `IconButton` |
| `hotel_results_updating_ios.png` | The dimmed amber tier line falls below 4.5:1 while updating | Accepted, temporary (4.9) |

Nothing reads as generic in a way that needs a direction change. The weakest screen is hotel results, where the photo card with a price block sits closest to category convention. Its stub layout and the tier line keep it DJL's.

## 10. Open questions for the PM

**Settled by PM decision 61 (2026-12-09), recorded in PRD.json `v11_decisions`.** Every item below is answered there; build packages follow the decision, not the question. In short: all new copy approved ("Copied" announced after copying a reference); boards use the web's sample searches; recent searches approved (device only, at most five, place, dates and party, secure storage, past entries drop, cleared on sign-out); photos ship, vehicles use a labelled hugeicons class placeholder; the hotel card reuses the detail's tier sentence; My Trips groups with the web's rule and keeps Load more; tier tones as the web; no password reset, no Security, Terms and Privacy hidden, Travel support from existing help copy only, saved details masked with Show, sign-out confirmed; decline still clears name and email; one card per fare; iPad keeps the bottom capsule, two-pane detail from 840; inPage() scoping approved with the P7 check; impact haptic fallbacks; Geist subsets; light only; Back to results and Choose another return to the pushed results route; label parity unchanged.

1. **New copy** awaiting approval: "Continue your search", "Loading places", "Totals for 2 nights, taxes included", "Change search", "Show all stays", "Rental cars at Toronto Pearson Airport" (car results title), "Your departure" / "Your arrival", "Where from?" / "Where to?", "What to bring", "At the counter, not included", "Up to 9 passengers.", "Updated HH:MM", "Cancelled and declined", "Other bookings", the empty My Trips pill to Explore, "Copy booking reference" (and whether a "Copied" confirmation follows), "Add traveler details", and the semantics-only labels "Show price details", "Edit search: …", "Swap departure and arrival airports", "Remove … from recent searches". Lines reused from the web or from today's app are not new copy.
2. **Explore board source**: the web's fixed sample searches (recommended: the same numbers as the web, the dates named in the web's own lines) or the API's undated browse default (one night from today plus 35 days, decision 4). Either way each board names its dates and party (6.4). DESIGN.md's native line "Explore boards come from live dateless browse searches" needs the matching correction; this step does not own DESIGN.md.
3. **Recent searches** ("Continue your search" and the destination picker's history): new data stored on the device (place, dates, guests). Needs a storage, retention and clearing rule (for example, kept on this device only, at most five, cleared on sign-out). Hidden until decided.
4. **Assets**: packaging the web's cove and destination photographs in the app (credits already in `docs/design/licenses/photo-credits.md`); the seven vehicle-class line illustrations (new artwork with recorded rights) or a labelled placeholder (r3).
5. **Hotel card tier line**: new on mobile; it needs the web's result-terms wording and a parity test. Flight cards keep no tier line (decision 26).
6. **Grouping basis for My Trips** (r5): end date against the device's local date, or the web's UTC start-date rule; and paging: keep "Load more trips", or load every page so grouping is complete (an old booking for an upcoming trip can arrive on page two).
7. **Tier tone** confirmation: free mint, fee / late / ended amber, none neutral on both clients (the web already does this).
8. **Account rows**: no password reset exists, so there is no "Forgot password?" (r1); "Security" is removed because nothing stands behind it; "Terms" and "Privacy" need an in-app browser (a new dependency) or stay hidden; Travel support is a new screen; masking saved details behind a reveal toggle (r1) needs confirmation; the sign-out confirmation is a new step.
9. **Decline clears name and email** (today's behaviour, kept): confirm it is intended (r4).
10. **Fare families** (r3): one card per offer until a rule says when two offers are the same flight.
11. **Large screens** (3.6): the iPad tab placement (bottom capsule, as specified, or the iPadOS top tab bar) and the two-pane detail from 840.
12. **Price stub test scoping**: the stub repeats the detail total, so a few detail-page assertions must scope to the page body (`inPage()`). That is a deliberate assertion change, outside F2's "no assertion changed" rule, and needs QA's sign-off.
13. **Haptics** platform channel for success and warning notifications (otherwise impact fallbacks). A native change also runs `dart tool/verify_release_config.dart` (decision 41).
14. **Full Geist** (with `ss01`, `cv11`, `zero`) instead of the latin subsets.
15. **Dark appearance**: not designed in this release; the app stays light under system dark (4.9).
16. **"Back to results" and "Choose another …" destination**: confirm both return to the pushed results route (today they pop to Explore, where results sit under the form).
17. **Label parity**, unchanged by this redesign: the web says "Refunded" and "Confirmed" where mobile says "Refund settled" and "Booking confirmed" (r5).

## 11. Build plan (summary)

The work packages, their acceptance criteria and the tests each migrates are recorded with the PM's plan for this release. This table matches them and closes the ownership gaps the completeness review found: every file that changes has exactly one owner at a time, and files that must not change are listed as frozen.

| Key | Package | Owns | Depends on |
|---|---|---|---|
| F1 | Design system | `pubspec.yaml`; `assets/fonts/**`; `assets/images/{home,destinations}/**`; `lib/ui/**` except `lib/ui/shell/**` (tokens, type with the Bold Text rule, primitives, documents, `Amount`, the price stub, `UnsupportedKindNotice`, `UnavailableState`); `lib/shared/**` (restyled, behaviour unchanged); `lib/core/travel_theme.dart`; `lib/core/travel_icons.dart`; `lib/core/travel_palette.g.dart` and its token source and generator in `packages/design-tokens`; **`lib/core/travel_format.dart`, additions only** (date ranges such as "Fri, Jan 8 – Sun, Jan 10" and "Jan 8 – 10", "Updated HH:MM", "4 h 55 min"; existing functions and their output unchanged); `test/support/icons.dart`; `test/goldens/harness.dart`; `test/goldens/components_goldens_test.dart` | none |
| F2 | Shell, navigation and test contract | `lib/app/travel_app.dart`; `lib/core/app_router.dart` (results routes, `SavedDetailsRoute`, `TravelSupportRoute` only if approved, the "Choose another …" destination); **`lib/core/app_services.dart`** (new services only as optional constructor arguments with defaults, so every test's `AppServices(...)` still compiles: `homeBrowse` defaulting to null, which hides the boards, and `recentSearches` if approved); `lib/ui/shell/**`; the structural results split in the three search pages (ownership then passes to P1 to P3); `test/support/finders.dart`; `test/support/drivers/**` (search drivers per vertical plus **`sign_in_driver.dart`**, which opens the sheet from the invitation block; each passes to its package); `test/support/fakes.dart`; `test/support/fixtures.dart`; the one mechanical finder pass; and **two test-file splits**, moving tests with no assertion changed: the flight cases of `test/features/search_pages_test.dart` into `test/features/flights/flight_search_test.dart` (then P2's), and the saved-details cases of `test/features/account_trips_test.dart` into `test/features/account/saved_details_test.dart` (then P6's) | none (runs beside F1) |
| P1 | Explore and hotels | `lib/features/home/**`: the boards, with their own data source in `lib/features/home/data/` (a `HomeBrowse` that calls `TravelApi` with the sample queries; `HotelSearch` requires a destination and `hotels_repository.dart` stays frozen), and recent searches if approved; `lib/features/hotels/**` (presentation); the hotel driver; the hotel tests and goldens listed with the plan. Tests use a `FakeHomeBrowse` in P1's own support file, because `fakes.dart` is frozen after F2. | F1, F2 |
| P2 | Flights | `lib/features/flights/**` (presentation; the repository frozen), the flight driver, `flights_refundable_test.dart`, `flight_recovery_test.dart`, `flights/flight_search_test.dart`, goldens | F1, F2 |
| P3 | Cars | `lib/features/cars/presentation/**` (`domain/**` frozen), the car driver, `cars/cars_page_test.dart`, `cars/car_booking_test.dart` (it also exercises P4's checkout and P5's receipt for cars, so it reruns after each of their merges and P3 fixes it), goldens | F1, F2 |
| P4 | Checkout | `lib/features/checkout/**` (presentation), its tests and goldens | F1, F2 |
| P5 | Trips, receipt, cancellation | `lib/features/trips/**` (presentation), `account_trips_test.dart` (trip groups), `receipt_payment_status_test.dart`, goldens | F1, F2 |
| P6 | Account, auth and system states | `lib/features/account/**`, `lib/main.dart`, the native splash resources only, `sign_in_driver.dart` after F2, `auth_flow_test.dart`, `session_expiry_test.dart`, `traveler_session_test.dart`, `account/saved_details_test.dart`, goldens. `lib/core/traveler_session.dart` is **not** P6's: it is frozen (its `endedMessage` and `accountLabel` are used as they are). | F1, F2 |
| P7 | Cross-flow regression and native evidence | the cross-flow test files, `test/support/booking_journey.dart`, `integration_test/**`, `docs/qa` evidence; removes the old-widget branches from `finders.dart` at the end | P1 to P6 |

**Frozen** (no package edits these; a needed change goes back to the PM): `lib/core/{app_config,cancellation,clock,deadline_watch,offer_kind,retry_gate,travel_api,travel_diagnostics,travel_failure,traveler_session}.dart`, `lib/core/validation/**`, every `lib/features/*/data/**`, `lib/features/cars/domain/**`, `lib/shared/offer_kinds/offer_kind_view.dart`'s registry and strings (F1 restyles only), and the non-UI tests `test/core/{app_config,travel_api,travel_failure}_test.dart`, `test/features/repositories_test.dart`, `test/features/cars/rental_rules_test.dart`, `test/validation/field_rules_test.dart`, `test/travel_diagnostics_test.dart`, `test/support/fake_transport.dart`.

**The finder contract.** Before any screen changes, F2 adds `test/support/finders.dart` with helpers that match both the current widgets and the new ones: `action(label)`, `chip(label)`, `field(label)`, `vertical(label)`, `tab(label)`, `resultCard(title)`, `landmark(text)` (3.5), `cell(text)` (a ticket cell's "<label> · <value>" semantics, replacing `find.textContaining('Pick-up · YYZ')`) and `inPage(finder)` (scoped to the `page-body` key). It rewrites every test's type-bound finders to use them in one mechanical pass with no assertion changed, and adds the search and sign-in drivers so tests stop typing into search fields or the inline sign-in form directly. About 16 tests tap "Sign in with email" and 12 tap "Sign in as Traveler …" on a tab today, and they reach the sheet through the driver. New components keep the widget types tests already find (`FilledButton`, `OutlinedButton`, `TextButton`, `FilterChip`, `TextField`, `Switch`, the Android `NavigationBar`), every `ValueKey`, every semantics label (7.4), every landmark (3.5) and the one-`Text.rich` amount. The suite stays green at every merge; the count of tests and the 96% line coverage never drop.

## 12. Mobbin citation table

147 references, each listed once by first use. All iOS. Citations marked "structure" come from outside travel and are used for structure only; "rejected" ones are anti-patterns the design avoids.

| # | First used in | Reference (what was taken) | mobbin_url |
|---|---|---|---|
| 1 | 1. Decision | Klook transport home, search card over the photo | https://mobbin.com/screens/b30b7310-1c88-4dce-9d06-4f62b97d4e20 |
| 2 | 1. Decision | Trainline floating tab bar | https://mobbin.com/screens/f9f7f929-f55c-46fd-acde-61ecc96bd5f7 |
| 3 | 1. Decision | Qantas floating tab bar | https://mobbin.com/screens/7458a991-9b05-4fa5-83ba-af989307ec43 |
| 4 | 1. Decision | American Airlines floating tab bar over the next trip | https://mobbin.com/screens/8c235e1a-f757-49a2-a732-a3f2750c1fff |
| 5 | 1. Decision | Booking.com search card under the vertical switch | https://mobbin.com/screens/fbbc0b89-c2c0-418a-9333-38e71d8131aa |
| 6 | 6.1 Launch | Agoda onboarding | https://mobbin.com/flows/bd6cf0f5-bf57-40d4-9c52-9cd1ef01c837 |
| 7 | 6.1 Launch | Expedia onboarding | https://mobbin.com/flows/2bbfa0a8-b0bb-41c4-bde2-57fa2882e15e |
| 8 | 6.1 Launch | American Airlines gate as the anti-pattern | https://mobbin.com/flows/6b528238-ded4-48b2-8b45-8ea9d71db138 |
| 9 | 6.2 Sign in and create account (sheet) | Viator creating an account | https://mobbin.com/flows/e4ac156f-7fd7-4969-867a-69a2a3d4420d |
| 10 | 6.2 Sign in and create account (sheet) | Trainline sign-in sheet | https://mobbin.com/screens/12fbc08f-261a-4c06-86fa-b6ab762b9ae5 |
| 11 | 6.2 Sign in and create account (sheet) | Trip.com pinned primary | https://mobbin.com/flows/cbc2d4e8-2cb8-4a31-9b8d-4b8ef5012f0b |
| 12 | 6.2 Sign in and create account (sheet) | Navan login error | https://mobbin.com/screens/0b571c79-3fc0-41e6-9b53-da29ea30a452 |
| 13 | 6.2 Sign in and create account (sheet) | Kraken form error above action | https://mobbin.com/screens/298c6c1f-d996-45ad-9ee2-59ec7d26d9d8 |
| 14 | 6.2 Sign in and create account (sheet) | Vipps wait under the control | https://mobbin.com/screens/893a9846-5bae-4cc0-bc2c-76a9fff210f1 |
| 15 | 6.2 Sign in and create account (sheet) | Trainline onboarding with account creation | https://mobbin.com/flows/218110f0-9d63-43c5-b088-7e385eb658ea |
| 16 | 6.3 Session ended | Messenger re-enter password sheet (structure) | https://mobbin.com/screens/d66f1f53-df0d-4dde-ade6-0f855b484881 |
| 17 | 6.3 Session ended | Starling re-entry inside payment review (structure) | https://mobbin.com/screens/b7861998-28ff-4fa2-a5bb-9082296e5c57 |
| 18 | 6.3 Session ended | Chipotle signed out (structure) | https://mobbin.com/screens/8fc394b3-979d-4be0-9bf1-386ccda529ec |
| 19 | 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`) | Booking.com stays (switch above one search card, then live rails) | https://mobbin.com/flows/3b0d9a5a-648d-4b9b-8270-da55e4cc37aa |
| 20 | 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`) | Expedia vertical tabs above form | https://mobbin.com/screens/cb562cb0-9354-4a93-9b73-fd849d69d9c2 |
| 21 | 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`) | Navan "Where to?" one display line and one search object | https://mobbin.com/screens/59c884b0-608d-48ce-8418-2d6ea25385a0 |
| 22 | 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`) | Agoda destination with area counts | https://mobbin.com/screens/4950ecf4-6cc8-4556-8e0e-1b7cc664e3d9 |
| 23 | 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`) | Airbnb home rails | https://mobbin.com/screens/a2b6fd8b-c770-4bf0-b40c-64e075d6c9df |
| 24 | 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`) | GetYourGuide editorial list sections (structure) | https://mobbin.com/screens/8c683be5-cf1f-4efc-a94f-6c38ca885903 |
| 25 | 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`) | Mindtrip photo rails | https://mobbin.com/screens/81aeca17-1270-4f96-9737-1286923daf91 |
| 26 | 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`) | Singapore Airlines promo carousel | https://mobbin.com/screens/344c0e6f-027a-420e-8fb4-daa066d6b454 |
| 27 | 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`) | Marriott offer tiles | https://mobbin.com/screens/5140363e-6f79-4b7a-9668-ee6c8f050536 |
| 28 | 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`) | Booking.com continue your search | https://mobbin.com/screens/08152060-564d-4535-8875-87614226a55c |
| 29 | 6.4 Explore (renders `explore_ios.png`, `explore_android.png`, `explore_ios_full.png`, `explore_ios_text150.png`) | Marriott Bonvoy home with the search riding the hero | https://mobbin.com/flows/c8b29475-c884-4f30-9e9f-895042f11ffe |
| 30 | 6.5 Hotel search pickers | Booking.com selecting a destination | https://mobbin.com/flows/f59f9d64-cb46-43d2-901b-9cdefc048475 |
| 31 | 6.5 Hotel search pickers | Marriott recent searches | https://mobbin.com/screens/fc237510-401d-4364-bd12-b719dac6f1b6 |
| 32 | 6.5 Hotel search pickers | Booking.com select dates sheet | https://mobbin.com/screens/42dd45a2-1924-4e6e-b0ac-36c76bca8721 |
| 33 | 6.5 Hotel search pickers | Airbnb dates in sheet | https://mobbin.com/screens/23a742f2-3a7f-4a72-81de-a7b1db81e339 |
| 34 | 6.5 Hotel search pickers | Agoda "OK (3 nights)" | https://mobbin.com/screens/92ae6687-d3b8-4a34-9adc-5eadd722539c |
| 35 | 6.5 Hotel search pickers | Skyscanner searching for a hotel | https://mobbin.com/flows/2601bc84-5a79-4ff9-95bd-47e6b075fa0f |
| 36 | 6.5 Hotel search pickers | Airbnb Where/When/Who sheet | https://mobbin.com/flows/23fbdb7f-bac4-484e-92ae-0267491d21cd |
| 37 | 6.5 Hotel search pickers | Navan book a trip | https://mobbin.com/flows/7d0c7129-8dcd-43eb-9de1-c7ab264e24a2 |
| 38 | 6.5 Hotel search pickers | Expedia searching for a stay | https://mobbin.com/flows/c7b670a9-be5d-4972-9dc0-dc7d6583b67c |
| 39 | 6.6 Hotel results (renders `hotel_results_ios.png`, `hotel_results_android.png`, `hotel_results_updating_ios.png`, `hotel_results_failure_ios.png`) | Booking.com searching for a property | https://mobbin.com/flows/8d8eb994-cbbb-423d-a4c3-ec42098c9678 |
| 40 | 6.6 Hotel results (renders `hotel_results_ios.png`, `hotel_results_android.png`, `hotel_results_updating_ios.png`, `hotel_results_failure_ios.png`) | Expedia totals and refundable line | https://mobbin.com/screens/3d8826e5-8178-4998-8407-7fad9018bf8e |
| 41 | 6.6 Hotel results (renders `hotel_results_ios.png`, `hotel_results_android.png`, `hotel_results_updating_ios.png`, `hotel_results_failure_ios.png`) | Navan rate results with small count | https://mobbin.com/screens/faa620db-eba4-4715-aa9a-2f0484d9b317 |
| 42 | 6.6 Hotel results (renders `hotel_results_ios.png`, `hotel_results_android.png`, `hotel_results_updating_ios.png`, `hotel_results_failure_ios.png`) | World of Hyatt filtering results | https://mobbin.com/flows/37a82881-0886-4764-8476-40724af6881c |
| 43 | 6.6 Hotel results (renders `hotel_results_ios.png`, `hotel_results_android.png`, `hotel_results_updating_ios.png`, `hotel_results_failure_ios.png`) | Vrbo skeleton | https://mobbin.com/screens/2052b6f4-d359-43b4-8f6d-0ea13b613ec0 |
| 44 | 6.6 Hotel results (renders `hotel_results_ios.png`, `hotel_results_android.png`, `hotel_results_updating_ios.png`, `hotel_results_failure_ios.png`) | Qantas content kept offline | https://mobbin.com/screens/18f77caf-19d5-4199-98b4-a36f34096d23 |
| 45 | 6.6 Hotel results (renders `hotel_results_ios.png`, `hotel_results_android.png`, `hotel_results_updating_ios.png`, `hotel_results_failure_ios.png`) | Airbnb no results with filters | https://mobbin.com/screens/6ce3bee2-db16-4065-8e66-ac1c8c331136 |
| 46 | 6.6 Hotel results (renders `hotel_results_ios.png`, `hotel_results_android.png`, `hotel_results_updating_ios.png`, `hotel_results_failure_ios.png`) | IHG blocking spinner | https://mobbin.com/screens/5fac521f-e313-452a-b580-7edf1be7a889 |
| 47 | 6.6 Hotel results (renders `hotel_results_ios.png`, `hotel_results_android.png`, `hotel_results_updating_ios.png`, `hotel_results_failure_ios.png`) | Singapore Airlines error modal | https://mobbin.com/screens/a9b20e78-a6da-4134-b2f2-2905ed65cbbc |
| 48 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | IHG full-bleed hero detail | https://mobbin.com/screens/71ae6abb-524e-46b9-af1a-63dceeabed6f |
| 49 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | Vrbo selecting a unit | https://mobbin.com/flows/f1c8177d-e76e-47ad-b414-bfee39470354 |
| 50 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | Booking.com check-in/out facts | https://mobbin.com/screens/1a472580-fa63-4577-801b-671f9366cf02 |
| 51 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | Vrbo cancellation policies | https://mobbin.com/flows/b44f3218-ce6b-44ed-8df0-223e6e84485f |
| 52 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | Agoda cancellation policy | https://mobbin.com/flows/e57df257-b1b8-4aba-9bb6-672bb88e52b4 |
| 53 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | Airbnb sticky footer | https://mobbin.com/screens/526d1013-39fb-4ab4-816c-eb248b33fddd |
| 54 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | Trip.com hotel details | https://mobbin.com/flows/c0520c64-fc7d-45ad-9c22-c0306ea377fd |
| 55 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | IHG amount due at property | https://mobbin.com/flows/3a76df01-cf30-41e3-8225-afdd1fd56cd8 |
| 56 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | Careem summary sheet | https://mobbin.com/screens/749054a9-b32a-4475-b298-ab31eecb8743 |
| 57 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | Airbnb price breakdown sheet | https://mobbin.com/screens/ef0e240d-a5d2-465c-bf1c-c34833b1a0c8 |
| 58 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | Turo price details | https://mobbin.com/screens/fb3fd391-6b17-4c95-a810-a1ef06b9c0b1 |
| 59 | 6.7 Hotel detail and price details (renders `hotel_detail_ios.png`, `hotel_detail_android.png`, `hotel_detail_ios_full.png`, `hotel_detail_ios_text130.png`, `price_details_sheet_ios.png`) | Fly Delta dock that opens a sheet | https://mobbin.com/flows/4894ce61-e650-4247-af04-40c39a40704b |
| 60 | 6.8 Flights | American Airlines searching a flight | https://mobbin.com/flows/c3e5d399-71f0-40d6-8c47-a891f9f9e8c3 |
| 61 | 6.8 Flights | Agoda searching flights | https://mobbin.com/flows/e46417f7-0fe0-49e8-9e5b-830834ee3904 |
| 62 | 6.8 Flights | Navan searching flights | https://mobbin.com/flows/3481bbb3-76d6-4536-a310-9151e3eb69cf |
| 63 | 6.8 Flights | Skyscanner "Where from?" | https://mobbin.com/screens/e72e45bb-edd7-4ca3-a152-02c9e5c869e9 |
| 64 | 6.8 Flights | Agoda "Flying from" | https://mobbin.com/screens/9701e1eb-1fb9-45b9-b7f7-de55517424b7 |
| 65 | 6.8 Flights | Trip.com search airports | https://mobbin.com/screens/f7464a40-b948-4b1b-aedb-ffe6d88d6278 |
| 66 | 6.8 Flights | Skyscanner dates | https://mobbin.com/screens/2c10a6c0-1e46-42c6-ba49-9ab8ed55de70 |
| 67 | 6.8 Flights | Agoda passengers and cabin | https://mobbin.com/screens/01e71834-816b-486a-93eb-fdb673c72beb |
| 68 | 6.8 Flights | Singapore Airlines cabin and passengers | https://mobbin.com/screens/6a96e764-48fa-4ed0-a814-94ad7795ab0a |
| 69 | 6.8 Flights | Booking.com flight results | https://mobbin.com/screens/7c5ed1ec-c33a-4fe3-b73a-62bba6cc2414 |
| 70 | 6.8 Flights | Skyscanner flight results | https://mobbin.com/screens/592257d1-e720-4af2-a7fc-33a8c3322123 |
| 71 | 6.8 Flights | Trip.com flight results | https://mobbin.com/screens/2912fe1e-1379-4f94-a989-735b52866b18 |
| 72 | 6.8 Flights | Skyscanner results loading | https://mobbin.com/screens/823e5f0f-da55-460a-ab3d-1f710f35c59d |
| 73 | 6.8 Flights | Trip.com flight itinerary | https://mobbin.com/screens/3b492ed5-b5fa-45f0-a2ed-ad445147d581 |
| 74 | 6.8 Flights | Agoda flight details sheet | https://mobbin.com/screens/323effd0-9127-4d76-9497-c843d6c006b8 |
| 75 | 6.8 Flights | American Airlines flight details | https://mobbin.com/flows/a827b07c-804e-46c5-8c42-72c87337b665 |
| 76 | 6.8 Flights | Klook ticket with time · duration · time | https://mobbin.com/screens/9ad73ef5-699b-443f-b4e4-da7126803d7e |
| 77 | 6.9 Cars | Booking.com booking a car | https://mobbin.com/flows/0b2907c9-62ea-4197-a296-79113439ae9f |
| 78 | 6.9 Cars | Trip.com searching a car rental | https://mobbin.com/flows/35cb1f80-58bc-43c2-8a86-3226476aa774 |
| 79 | 6.9 Cars | Booking.com car search age row | https://mobbin.com/screens/38333752-d639-4e38-844e-dcd546297e7c |
| 80 | 6.9 Cars | CLEAR locations list (structure) | https://mobbin.com/screens/a200f1c2-fc39-460c-8b6b-2c0c3dc6d481 |
| 81 | 6.9 Cars | Turo trip dates | https://mobbin.com/screens/5290d23c-b924-4173-b863-0c009560b837 |
| 82 | 6.9 Cars | Uber rental times | https://mobbin.com/screens/8f631f2a-1c92-4673-9298-8a9543bbe177 |
| 83 | 6.9 Cars | Klook car results | https://mobbin.com/screens/84f3b138-5278-403e-920e-03caf5d02f9d |
| 84 | 6.9 Cars | Booking.com car results | https://mobbin.com/screens/0086805e-2955-4fa7-92f3-f469b13f5f59 |
| 85 | 6.9 Cars | Klook car rental detail | https://mobbin.com/flows/2b1037f7-3ea1-4c9b-a0e6-b5ab7aecc2ac |
| 86 | 6.9 Cars | Turo included in the price | https://mobbin.com/screens/04a0a563-ec52-4b83-81a0-e080bb8817ba |
| 87 | 6.9 Cars | Booking.com car detail | https://mobbin.com/screens/a9bc7b70-344d-485c-8e5f-d33aa27d2972 |
| 88 | 6.9 Cars | Booking.com price breakdown | https://mobbin.com/screens/27dd627b-d3ec-4719-bda6-2a927ffe6961 |
| 89 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Booking.com sticky dock flow | https://mobbin.com/flows/4b416fa8-669a-410e-a2d5-f76b3e588874 |
| 90 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Airbnb identity card first | https://mobbin.com/flows/5b91784c-84a8-41e5-9f29-138275095d5f |
| 91 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Trainline "held until" row | https://mobbin.com/screens/d298edad-9a0e-4d99-9678-c887964f0acf |
| 92 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Peerspace old and new total | https://mobbin.com/screens/28471a72-c525-4aa1-ad10-766ecc730cd5 |
| 93 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Booking.com labels above, errors under | https://mobbin.com/screens/43375562-8f74-4d40-8283-0041c755c727 |
| 94 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Airbnb inline payment rows | https://mobbin.com/screens/0068a3ef-3af5-4e16-8676-e5eb3617d059 |
| 95 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Turo explicit consent before the action | https://mobbin.com/flows/407d1021-4615-4fb8-ace1-c6ec6c9b3648 |
| 96 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | IHG total inside the button | https://mobbin.com/screens/c22fe527-84d9-4cb4-9f48-1e3f358f3355 |
| 97 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Viator decline at the payment step | https://mobbin.com/screens/17684d4a-0325-4e1b-b93d-d591346f82e9 |
| 98 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Zocdoc already booked | https://mobbin.com/screens/3ae545ce-a65f-457d-b54d-a2fc387d9952 |
| 99 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | CRED pay dock (structure; its countdown and struck price rejected) | https://mobbin.com/screens/c64dd8d1-e7be-4c92-9e1f-f18e08ede656 |
| 100 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Expedia blank processing | https://mobbin.com/flows/7d8fd010-ac36-4350-bdcb-b76312c30d59 |
| 101 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Shopee countdown | https://mobbin.com/screens/a39bcb4f-58e8-4a4f-8a1a-22db7f3d34e4 |
| 102 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | Swiggy pay dock | https://mobbin.com/screens/04972635-b301-49c0-b49c-d1e86dcf1743 |
| 103 | 6.10 Checkout (renders `checkout_ios.png`, `checkout_android.png`, `checkout_ios_full.png`, `checkout_ios_text150.png`) | MoonPay status card | https://mobbin.com/screens/f5692db8-3524-4280-a7d7-cc85875837de |
| 104 | 6.11 Receipt and trip receipt (renders `receipt_ios.png`, `receipt_android.png`, `receipt_ios_full.png`) | Qantas trip detail with booking reference and status | https://mobbin.com/flows/7fa216c4-1a6c-4f8b-a16c-90e6fe7f127e |
| 105 | 6.11 Receipt and trip receipt (renders `receipt_ios.png`, `receipt_android.png`, `receipt_ios_full.png`) | Navan receipt ledger | https://mobbin.com/screens/060a2e38-2a45-44c3-acc5-003dc32dddf0 |
| 106 | 6.11 Receipt and trip receipt (renders `receipt_ios.png`, `receipt_android.png`, `receipt_ios_full.png`) | Turo receipt ledger | https://mobbin.com/screens/f20f38f0-cd9a-446a-affb-fa6be3199be8 |
| 107 | 6.11 Receipt and trip receipt (renders `receipt_ios.png`, `receipt_android.png`, `receipt_ios_full.png`) | Booking.com status and reference | https://mobbin.com/screens/7e4cf245-d3db-442c-8b06-b38732818a96 |
| 108 | 6.11 Receipt and trip receipt (renders `receipt_ios.png`, `receipt_android.png`, `receipt_ios_full.png`) | Tock code under status | https://mobbin.com/screens/30629f52-becc-4ead-9170-4d0fe7867819 |
| 109 | 6.11 Receipt and trip receipt (renders `receipt_ios.png`, `receipt_android.png`, `receipt_ios_full.png`) | Klook confirmed in success colour | https://mobbin.com/screens/a5e505b6-a5e7-40fb-bf6f-f74349bcfc33 |
| 110 | 6.11 Receipt and trip receipt (renders `receipt_ios.png`, `receipt_android.png`, `receipt_ios_full.png`) | Fly Delta trip card | https://mobbin.com/screens/864e798d-fa6b-4ea6-aa36-27b5a17fbebd |
| 111 | 6.12 My Trips (renders `my_trips_ios.png`, `my_trips_android.png`, `my_trips_ios_full.png`, `my_trips_ios_text150.png`) | Air NZ trips with a date column (structure) | https://mobbin.com/screens/21121a37-d59a-4aae-bb7e-c4281204852a |
| 112 | 6.12 My Trips (renders `my_trips_ios.png`, `my_trips_android.png`, `my_trips_ios_full.png`, `my_trips_ios_text150.png`) | Qantas trips grouped by date | https://mobbin.com/screens/8f6f9d0f-d3fb-448f-837b-4ff90ad8ef82 |
| 113 | 6.12 My Trips (renders `my_trips_ios.png`, `my_trips_android.png`, `my_trips_ios_full.png`, `my_trips_ios_text150.png`) | Qantas upcoming flow | https://mobbin.com/flows/15868133-041a-45e3-9c61-d211fb6309c8 |
| 114 | 6.12 My Trips (renders `my_trips_ios.png`, `my_trips_android.png`, `my_trips_ios_full.png`, `my_trips_ios_text150.png`) | Fly Delta My Trips with last-updated line | https://mobbin.com/flows/67c6592c-3e21-4692-9f20-da1017f9a54f |
| 115 | 6.12 My Trips (renders `my_trips_ios.png`, `my_trips_android.png`, `my_trips_ios_full.png`, `my_trips_ios_text150.png`) | Booking.com bookings | https://mobbin.com/flows/8910aa8e-ce5c-4b8d-be13-a4baca62520e |
| 116 | 6.12 My Trips (renders `my_trips_ios.png`, `my_trips_android.png`, `my_trips_ios_full.png`, `my_trips_ios_text150.png`) | Marriott trips empty | https://mobbin.com/screens/cf4b3cf1-5e65-46d4-873c-a15a43267996 |
| 117 | 6.12 My Trips (renders `my_trips_ios.png`, `my_trips_android.png`, `my_trips_ios_full.png`, `my_trips_ios_text150.png`) | GetYourGuide past and canceled | https://mobbin.com/flows/2362b3a3-f573-4553-9625-e13fcfe19f9f |
| 118 | 6.12 My Trips (renders `my_trips_ios.png`, `my_trips_android.png`, `my_trips_ios_full.png`, `my_trips_ios_text150.png`) | Agoda cross-sell inside trips | https://mobbin.com/screens/dcf4feee-9ea1-4c59-b25c-a18b020cbc08 |
| 119 | 6.12 My Trips (renders `my_trips_ios.png`, `my_trips_android.png`, `my_trips_ios_full.png`, `my_trips_ios_text150.png`) | Fly Delta countdown photo card | https://mobbin.com/screens/26a84e12-d018-47ec-b1bf-49dd6e184009 |
| 120 | 6.13 Cancellation, cancelled, refunds | Airbnb cancelling a reservation | https://mobbin.com/flows/1fc3307f-6975-43c7-a067-5b35865f3dbd |
| 121 | 6.13 Cancellation, cancelled, refunds | Trainline refund overview | https://mobbin.com/screens/1650f9a6-33ae-482f-8f8e-378c7dea3ac8 |
| 122 | 6.13 Cancellation, cancelled, refunds | Navan confirm cancellation sheet | https://mobbin.com/screens/41f3c954-558c-43b0-b0a8-9a1270720887 |
| 123 | 6.13 Cancellation, cancelled, refunds | Agoda cancel booking sheet | https://mobbin.com/screens/ccdf194b-a86e-450c-af05-7bbd2805d658 |
| 124 | 6.13 Cancellation, cancelled, refunds | Rivian safe action as a full button | https://mobbin.com/flows/d40e081f-2e21-45d9-ade8-f552aab3a392 |
| 125 | 6.13 Cancellation, cancelled, refunds | Trip.com cancellation status | https://mobbin.com/screens/8e72b294-a62b-46ff-b4b7-f4613f4260ab |
| 126 | 6.13 Cancellation, cancelled, refunds | Too Good To Go cancellation status | https://mobbin.com/screens/acfd8d83-7da5-4fee-97ba-93f70147bde6 |
| 127 | 6.13 Cancellation, cancelled, refunds | Booking.com cancelled booking detail | https://mobbin.com/flows/b35f7c47-3441-47db-89e4-6ab3848c489d |
| 128 | 6.13 Cancellation, cancelled, refunds | Marriott "Are you sure" alert | https://mobbin.com/screens/fde741df-34f5-48a1-a44d-4b5e857cbf36 |
| 129 | 6.13 Cancellation, cancelled, refunds | Viator reason survey | https://mobbin.com/flows/fe3e0b1c-994d-4f62-9422-cce26f76d112 |
| 130 | 6.14 Account, saved details, help | Booking.com logging out | https://mobbin.com/flows/df284bbf-47da-4804-a40f-4d35bb7131a4 |
| 131 | 6.14 Account, saved details, help | Agoda logging out | https://mobbin.com/flows/e811dc9e-44ae-45ef-9f68-754f3c5d097d |
| 132 | 6.14 Account, saved details, help | Navan logging out | https://mobbin.com/flows/a5d597ea-89d6-4c38-8e90-d65d339e1826 |
| 133 | 6.14 Account, saved details, help | Marriott Bonvoy logging out | https://mobbin.com/flows/5daef9c1-04ac-4c0f-ad11-b82695820287 |
| 134 | 6.14 Account, saved details, help | Skyscanner adding a traveler | https://mobbin.com/flows/ff49d725-d350-4484-8c3e-e1411ffd5456 |
| 135 | 6.14 Account, saved details, help | Navan personal info | https://mobbin.com/flows/fc52b7b3-f29d-485f-8487-f9a4c8a0075e |
| 136 | 6.14 Account, saved details, help | Klook saved details masked | https://mobbin.com/flows/be7b7e8b-c864-4cbe-b89a-9906ecdfba68 |
| 137 | 6.14 Account, saved details, help | Instacart saved toast (structure) | https://mobbin.com/screens/bc478762-103f-4e2c-ab1a-b8d2e60ec3a7 |
| 138 | 6.14 Account, saved details, help | Urban Company help from a booking (structure) | https://mobbin.com/flows/a4d9b68e-8488-4a92-be56-b27e2e88e09f |
| 139 | 6.14 Account, saved details, help | Trip.com customer support | https://mobbin.com/flows/b0e60342-a837-4b4a-819b-7d2ee8eee9f3 |
| 140 | 6.14 Account, saved details, help | Viator help center | https://mobbin.com/flows/06824ed7-2641-4bdc-b93e-83432f1cf15d |
| 141 | 6.15 Cross-cutting states | Fresha no internet in results (structure) | https://mobbin.com/screens/b6f7d349-7d9f-466f-87ce-a2ed5c95b585 |
| 142 | 6.15 Cross-cutting states | Whering error in place (structure) | https://mobbin.com/screens/a51e3129-3023-4ec3-92ee-0e7643a7bd08 |
| 143 | 6.15 Cross-cutting states | Agoda no results | https://mobbin.com/screens/92c8ae6d-a108-44a7-b5e2-bb6abf59e677 |
| 144 | 6.15 Cross-cutting states | Vrbo end of results | https://mobbin.com/screens/e81c55eb-fd17-4a4c-9541-c649f264fcfd |
| 145 | 6.15 Cross-cutting states | Singapore Airlines flight status freshness | https://mobbin.com/flows/14ad4343-2f8b-4aa7-ad3e-d260a7171369 |
| 146 | 6.16 System pages | Air NZ error with one way out | https://mobbin.com/screens/2eafb709-1cb8-4354-8cc1-0b7f7d000e8f |
| 147 | 6.16 System pages | Subway unable to load product, with Go back (structure) | https://mobbin.com/screens/b8bbfbfb-5299-41c5-a7c5-4874daafc3ad |

## 13. Completeness review log

The review checked these areas, found the gaps below and fixed them in place. It made two Mobbin searches (iOS): "travel app screen asking to update the app to see this content" returned only device-firmware screens and was not cited; "travel app page unavailable error with a button to go back" gave references 146 and 147.

| Area checked | Gap found | Fixed in |
|---|---|---|
| Routes in `app_router.dart` | `UnavailablePage` (unknown or mismatched routes) had no design; the "Choose another …" actions still popped to the root; saved details had no route | 3.2, 6.16 |
| Pages under `lib/features` | Signed-out tabs show the full form inline today; the invitation block now needs a sheet route and a test driver. Account rows had nothing behind them (Security, Terms, Privacy, version). | 6.2, 6.14, 11 |
| Test landmarks | The redesign dropped "Find a stay", "Find a flight", "Rent a car" and "Hotel details" / "Fare details" / "Rental details" / "Trip details", which about 35 test lines and screen-reader heading navigation rely on. Amounts had to stay one `Text.rich`; "Pick-up · YYZ" had to stay findable. | 3.5, 5, 8 |
| States the tests exercise | Unknown kind and malformed details (fail closed); "Cancel before" without a tier; "Booking under review", "Cancellation pending" and "Booking status unavailable" tones; every payment label; the conflict after a My Trips retry; `QUOTE_EXPIRED` on a same-key retry; a deadline during a payment in flight; the return-flight-unavailable path; car Filters and Sort contents, paging, one-way-unavailable; signed-out checkout | 6.7 to 6.13, 6.16 |
| Research open issues | Several r1 to r5 PM questions had not reached section 10 | 10 |
| Contract and catalog | Board prices without their dates; rating, category, amenities and check-in times read from the mock catalog without a presence rule; checkout price details showing a stale offer breakdown | 4.8, 6.4, 6.10 |
| Accessibility | No reading order for flights, cars, pickers, sheets and account; no 200% table; Bold Text ignored by variable Geist; no Increase Contrast rule; content hidden under floating chrome | 4.2, 4.9, 7.1 to 7.4 |
| Orientation and devices | Landscape on iPhone and iPad support are enabled, but no layout was specified | 3.6 |
| Work packages | `app_services.dart`, `travel_format.dart` and `test/support/icons.dart` had no owner; `traveler_session.dart` was assigned to P6 here and to nobody in the plan; two test files mixed two packages' surfaces; no sign-in driver | 11 |
| Renders | Seven defects, one accepted trade-off (the dimmed tier line while updating) and one correction to the spec (the detail stub stacks on phones) | 9.1, 6.7 |

## 14. Native review decisions (PM decisions 98 to 138)
| 138 | 3.1, 3.3, 3.5, 6.2, 6.4, 6.6, 6.12 | R12 did not complete; design round R13 runs first: one centred floating tab capsule sized to its tabs on iOS and Android phones; Explore's form is the page (landmark on the cove's foot, text tabs, full-width rows, one full-width search button); signed-out My Trips shows Explore's places under the invitation; Sign in drops the toggle (primary under the fields, the other form as an outline pill below a divider, test travelers last); RB-01 (keyboard-activated chip painted solid Ink) fixed. The V12 gate is recorded on the R13 build; decision 136's items lost with R12 are follow-ups. |

The first native capture on the iPhone 17 Pro simulator and the Pixel 9 Pro emulator, and the finish and motion reviews on it, produced these decisions. They refine the sections named; PRD.json `v11_decisions` holds the exact text.

| Decision | Refines | In short |
|---|---|---|
| 98 | 6.9 | Car LedgerTotal caption "3 days" under "Rental total". |
| 99 | 6.7 to 6.9 | A detail page opened before its deadline may reserve the after-deadline height, so nothing moves when it passes. |
| 100 | 6.7, 6.13 | The price stub's side-by-side / stacked rule stands; sheets with pinned money actions unpin from 150% text. |
| 101 | 6.11 | The trip id is the booking reference, shown whole in the code role up to 1.5x; a human reference is a contract follow-up. |
| 102 | 6.4 | "Continue your search" per vertical, written after the push, excluded from Android backup. |
| 103 | 6.11, 6.13 | Payment row reports the server status; refunds show on their own row and in the tracker, at a fixed height. |
| 104 | 4.6 | Reduce Motion read from the platform on both systems; iOS pushes fade, the shared photo crossfades, pills switch instantly. |
| 105 | 3.2, 4.6 | Details sit above results in Back history; sheets preview Android predictive Back. |
| 106 | 6.10, 6.11 | Checkout freezes after purchase until the receipt covers it; the receipt header keeps its height. |
| 107 | 4.2, 4.8 | The route arrow is the stroke-rounded glyph with the word "to", never a fallback face. |
| 108 | 6.6, 6.8, 6.9 | One scrolling chip row at a fixed height; one car price ledger; the cars ticket on the route line. |
| 109 | 7.2 | 200% rules for picker sheets, the Explore header, capsules, switches, titles and calendar weekdays. |
| 110 | 9 | Loading motion is captured through a local delay proxy; Android timing is judged from tests and the iOS simulator. |
| 111 | 5, 6.8, 6.14 | Overlay text inherits Geist; one saved-details source; airport rows show the zone place; status-bar tap scrolls to top. |
| 112 | 4.2, 6.10, 6.7 | No drawn line starts with ' · '; the expiry stamp keeps its date and time together; the stay route's end sentences are heard once in its label. |
| 113 | 6.5, 6.8, 6.9, 7.2 | Picker sheets keep Done pinned at every text size; from 150% only the header and summary scroll. Money sheets keep decision 100. |
| 114 | 6.9 | The car dates and times sheet reads header, time rails, counter sentence, then the calendar. |
| 115 | 4.6 | Under reduced motion the shared photo holds its place and crossfades in 150 ms; it never flies. |
| 116 | 3.2 | Android opts in to predictive Back on 14 and 15 (enableOnBackInvokedCallback). |
| 117 | 6.8, 7.2 | Airport zones wait for the contract; 310% mid-word breaks are a known gap; the push-completion hook stays as tested API. |
| 118 | 6.9, 7.2 | From 150% the car dates sheet shows one rule sentence at a time (pick-up first); Done keeps its behaviour and speaks every rule that applies; no rule line is cut. |
| 119 | 6.9, 7.2 | A rule both ends share shows and is spoken once; a break at a word's own hyphen is allowed; phones narrower than the golden devices may scroll a rule under its hairline. |
| 120 | 6.11, 6.13 | Money screens never move: the receipt header keeps one structure (the 'Updated' line always laid out), the refund tracker holds its 'Refunded' row from cancellation (server amount, USD 0.00 until settled), times strike at cancel, and the closing cancellation sheet stays frozen. |
| 121 | 6.4, 6.6 | Search from the Explore ticket pushes results at once onto skeletons, like a board row; first-search outcomes show on results; one 'Searching …' treatment for all three verticals. |
| 122 | 6.15 | Android root Back moves the task to the background; reopening keeps tab, ticket, results and session. Process-death restore is a recorded gap. |
| 123 | 6.15, 7.3 | The iOS status-bar tap scrolls the visible page on the first tap, including a results page pushed over Explore. |
| 124 | 7.2 | Beyond 200%: no ' · ' line start, units together, no clipped codes, no cut rule sentence, 1.5x glyph and title caps, one-line chips; the results capsule scrolls from the unpin size; only a word longer than its line may break at 310%. |
| 125 | 6.4, 6.9, 6.10, 6.11, 7.3 | Rulings: default payment counts as chosen, consent cleared after decline; money grouped like the web ('USD 1,754.00'); recents restore car times; Back from a receipt never opens checkout; refresh resumes after errors; car rows and skeleton; airport names; adopted polish; accepted platform behaviours; booking_journey passes on both devices. |
| 126 | 6.4, 6.10, 6.11 | Fix-round rulings: the pending-purchase panel clears through 'Retry same purchase' or a conflict until the trip carries a purchase reference (contract gap); tallest-state header room at 200% accepted; 'Checking payment' shows a centred progress line under its label; hotel dates shrink together rather than stack; recents saved only once answered; negatives as '-USD 5.00'. |
| 127 | 6.6, 6.11 | R6 rulings: the receipt's refresh failure notice docks at the bottom over the page so nothing above it moves; flight results put a first-search failure under the reserved updating slot like hotels and cars; accepted: the AX5 car dates months under 45%, Back alone in the results bar from 150%, the tight 'Checking payment' line at 200%, the receipt title on two lines at 200%, the dock title ellipsis, the refund tracker inserted under the closing quote sheet, the reserved header room staying in place. |
| 128 | 4.6, 6.11, 7.2 | R7 rulings: every Retry-After countdown keeps its figure and unit together at every size; booking references masked in every golden and capture; the docked notice's shadow, gap, 40% cap and reserved countdown room accepted; the docked notice may cover the page's lower part at rest because the page can scroll every figure clear of it. |
| 129 | 4.3, 6.4 to 6.15, 7.1, 7.2 | V12 pre-check rulings: pickers commit only through Done; flights re-search uses the reserved slot; one airport list with the web; 'Clear search'; Explore keeps its countdown; car results labels and filter; 44 pt / 48 dp targets everywhere; route tags keep units and never clip; My Trips keeps loaded pages; one receipt live region; quote expiry and refund settle never move; checkout processing, announcements and Android dock sizing; form-sheet title caps and saved-details offline states; the iOS Back circle holds through the Hero flight; no black frame on Android reopen; web 429 wording parity; clean-ups. Accepted: 'Lowest total' stays live; stay tiles show the total; the stub keeps the edit glyph. |
| 130 | 6.4, 6.13, 6.15, 7.1 | R8b lane rulings: a cancelled or cancellation-pending receipt's Cancellation document holds one sentence; narrow-phone calendars narrow their padding so day targets never overlap; the hotel dates sheet hides and returns its fields on scroll like flights from 150%; the hotel stay panel row wraps at 310%; spoken amount labels use the exact characters; staff rate-limit wording matches the web; every golden masks references in place. Accepted: the cancellation sheet's 18 pt actions reserve; the refund tracker and 'Cancelling now' keep their own live regions; Android My Trips reads its title from the bar; the price sheet keeps its chevron while a payment is checked; the car dates sheet restores saved values on dismissal. |
| 131 | 6.4, 6.9, 6.11, 6.15, 7.1 | R8c rulings: below 360 dp (Android) or 332 pt (iOS) each calendar day takes a seventh of the row and hit areas never overlap; supported widths keep 44 pt / 48 dp. Fixed: the checkout dock stacks rather than show fewer than 10 title characters; a Pay refusal that drops the quote closes price details; a discarded car dates draft restores the ticket's rule; saved details show one countdown and Edit opens on the shown details; the hotel dates sheet reveals its opening day under the fields. Open: Android reopen without a black frame (129 (16)) until the final device run. |
| 132 | 6.1, 6.4, 6.8, 6.10, 6.11, 7.2, 7.3, 4.6 | Final device run rulings: 129 (16) verified (0 black frames, API 35 and 36). Fix: the first run after a fresh install clears every secure-storage item before any read (install marker removed by uninstall; fails safe); the checkout Final total and every money figure stack code and figure, never wrap inside a figure; the driver-age sheet keeps Done pinned; picker drafts never reach the ticket before Done; checkout recovery only for the matching stored purchase; countdowns keep one height; units together in durations, dates and zones; route line keeps its dashes and draws once in 600 ms; skeletons in the pushed first frame; listed nits. Accepted: updates are not installs; Back circle holds only on Hero pushes; Android Remove animations cuts the drop-off cell; config-change and process-death restore, two-pane detail and real-hardware ANR check stay recorded gaps; Due at property amber is the one price colour exception. |
| 133 | 6.1, 6.10, 6.14, 4.6, 4.9, 7.3 | Fix round R9 rulings: gate and device tests pass on digest 1d145126; iOS reinstall starts signed out. Pre-132 iOS builds were never released, so updating from one clears storage (accepted); an unreadable marker clears and reports; the marker in Application Support may be backed up; the route draw starts at first paint; the carried Hero pill may be masked from the top at its slot; the different-offer wording and taller stub pill stand; TicketAlert covers the car rental rules; the worst-case cove colour lives in the test. Final-run stop rule: only critical or high release-blocking findings stop QA; the rest are recorded V12 gaps. |
| 134 | 6.5, 6.8, 6.9, 6.10, 6.12, 6.15, 4.6, 7.2 | Final review rulings: gate green on build mock-e968eb7ac7e939d2 (runner fix only); 16 material review fixes go to R10 (repriced amount kept whole, section heads never smaller than labels, cancellation_pending tracker truth, HoldRoom re-measures on text scale, expiring cancellation quote keeps its height, ended countdown keeps its room, chip focus after Retry, car sheet opens at its top from 150%, no calendar sliver under headers, car stamps and joiners kept whole, places-failed line in the destination picker), skeletons reserve the count row, every in-text amount uses KeptText, a pending purchase clears on sign-out. V12 evidence = b3c capture plus an R10 delta capture. |
| 135 | 6.5, 6.10, 6.12, 6.13, 7.2 | R10 rulings: the car dates sheet keeps its widest summary room from 175% so no day tap moves the tapped day; it opens at its top and the drop-off rail and counter-hours sentence may start below the fold from 175%; scrolled to the end, every rail and sentence clears the pinned Done; staff and compensation refunds show no cancellation tracker (stub Refunded line only); times stay struck at cancellation_pending; reserved rooms at large text stand; R11 takes the car sheet, the pinned-footer rule and the open test gaps; V12 evidence combines the b3c, R10 and R11 captures with a code-diff audit (decision 135). |
| 136 | 6.5, 6.6, 6.9, 6.10, 6.12, 6.13, 4.6, 7.2 | R11 rulings: a rule notice on the hotel and car dates sheets never moves or covers the tapped day (below 150% it takes the summary line's place in a kept slot; from 150% the footer keeps one whole notice's room from open; one notice style); from 175% the car pick-up rail may start below the fold; scrolled to the end everything sits above the notice and Done, a paragraph taller than the room is read by scrolling; the floating header rests fully shown or hidden and does not float when taller than a quarter of the viewport; the flight summary keeps its widest room and the one-way calendar ends with the last bookable month; a selected and focused chip keeps its Lemon fill with the ring outside on every route; the heading floor covers every sheet title and in-sheet heading; a 429 on Confirm cancellation keeps the quote and holds Confirm; small rulings on the tracker, debug sign-in, car deposit, AX5 tick, car stub stamps, class rail, reduced-motion sheets and overscroll, and 'Add check-out'; R12 evidence on the R12 build |
| 137 | all | Close-out: R12 is the last fix round; the V12 gate is recorded on the R12 build if nothing release-blocking remains; non-blocking review findings, open issues and known gaps become logged follow-ups (release_gates.v12.follow_ups, docs/qa/v12-gate.md) |

Notes from the R4 build that refine these sections:

- 3.2: Explore's stack refuses Back while it is covered by a pushed screen or hidden behind another tab, so predictive Back from a detail lands on its results.
- 4.6: under iOS Reduce Motion a push fades in place over the platform duration and the edge swipe still works; Android cuts in at once. Sheets preview predictive Back by scaling toward 0.9 about the bottom edge and dropping up to 8% of their height; under reduced motion they only drop. Decision 136 (9) (sheets fade on iOS and cut on Android under reduced motion) is not built on the R13 build: iOS sheets keep the platform slide; it is a V12 follow-up.
