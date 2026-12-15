---
version: 1
slug: "apps-mobile"
primary_target: "apps/mobile"
related_targets: []
---

# Traveler app (apps/mobile)

Scope: every screen of the Flutter traveler app on iOS and Android, phones and tablets, portrait and landscape: launch, sign in and create account, Explore with the Hotels, Flights and Cars search tickets and their pickers, results, offer detail and price details, checkout, receipt, My Trips, trip receipt, cancellation and refunds, Account, saved traveler details, Travel support (pending PM approval), and the system states (the Unavailable page, kinds this build cannot show, configuration and secure-storage errors, session ended). Visitor mode: Operate for search, results, detail, checkout, trips and account; Explore leans Persuade (it sells the marketplace and still starts a search within seconds); Travel support is Read.

Audience and job: general travelers on a phone searching, comparing and booking one stay, flight or rental car, then returning to check or cancel it. Constraints: one backend owns every price, quote, term and refund; only contract fields render (no ratings, reviews, maps or invented counts); every parity-tested sentence, format, semantics label, ValueKey and test hook survives; native controls, safe areas, Dynamic Type and sp, 44 pt and 48 dp targets, reduced motion. Quality bar: Airbnb, Booking.com, Navan, Trainline, Qantas.

Spec: `docs/design/mobile.md`. Brand: `DESIGN.md`, including its "Native traveler app" section.

## Direction contract

THESIS: Ticket and Ledger, carried by one Ink stub. Every transactional object is a printed travel document the traveler can trust: the search is a ticket being filled in, a result is a fare stub, a quote is a held ticket, a receipt is the issued ticket, My Trips is the ledger. It refuses the stock Material form app (floating-label fields, pill tabs over a results list, a default bar with a lemon blob, right-aligned key and value tables) and refuses ticket costume.

OWN-WORLD: white documents on a Muted desk with ink-tinted shadows instead of outlines; Ink type and Ink pills; Lemon only for selected or next; Geist alone, figures large and tabular behind a small currency code; the seam, the dashed route line with its span pill, the double rule over every binding total, and one notched Ink price stub with a Lemon action.

STORY: the traveler fills a ticket over the misty cove, compares stubs whose money sits in the same place on every card, reads dates, terms and price in that order, pays against a held quote under the double rule, and leaves with an issued ticket dated in the ledger. Nothing moves money silently.

FIRST VIEWPORT: Explore on iPhone 17 Pro: the cove photograph behind the status bar under a white veil; the brand row; "Explore Canada" at 44 / 800; the web's one-line promise; the frosted Hotels · Flights · Cars switch with a Lemon pill at about 400 pt; the raised search ticket overlapping the photograph's foot (Destination, Check-in · 2 nights · Check-out, Guests and the Ink "Search hotels" on its stub); the first board title peeking above the floating Lemon-selected tab capsule. The primary action is the Ink pill on the ticket stub.

FORM: native app shell (tab bar, stack, sheets) with the world entering through type, palette, density and the four marks; seed: none (pinned) — the PM brief: "KEEP the DJL brand world the user already approved on the web" and the user's "start with our design"; direction chosen by judging three directors (Ticket and Ledger, Editorial Atlas, Native Precision) and grafting the price stub, the cove hero and per-row pickers.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

## Recorded adaptations

- The web's notched fare ticket becomes one object on mobile, the price stub; everywhere else the ticket lives in composition (face, seam, stub), not in ornament.
- Cancellation tiers use the web's tones (free mint; fee, late and ended amber; none neutral), never Lemon.
- Web copy is reused wherever it exists (hero line, board titles, "Price details", the board's offline line); new lines wait for PM approval.
- Explore boards follow DESIGN.md's base Live Numbers Rule: numbers come from one fixed sample search (the web's, by default), each board names its dates and party with the web's own line, and a board with no data, or with sample dates in the past, does not render. (PM decision 61: the web's sample searches; DESIGN.md corrected.)
- Every screen keeps today's title string as its one landmark (`docs/design/mobile.md` 3.5): the tickets open with "Find a stay", "Find a flight" and "Rent a car", and detail keeps "Hotel details", "Fare details" and "Rental details" as its navigation title. Amounts are one `Text.rich` reading "USD 486.00".
- Text values sit under their labels; only amounts right-align, as a ledger. This keeps the key and value table DESIGN.md refuses off the receipt.
- The search stub carries an edit glyph, not a filter glyph; the price stub keeps its notches in both layouts and never sits over the Android gesture handle.
- Rows with nothing behind them do not ship (Security, and Terms and Privacy until an in-app browser is approved).
- Orientation and large screens are designed (`mobile.md` 3.6): iPhone landscape, iPad and Android tablets at 600 and 840, because the app allows them today.
- Accessibility settings beyond text size are designed (`mobile.md` 4.2, 4.9, 7.1 to 7.4): Bold Text on variable Geist, Increase Contrast, reduced transparency, a reading order per screen, and a 200% table.

## Unresolved

- PM decisions listed in `docs/design/mobile.md` section 10 (17 items), chiefly: new copy; the board source (the web's fixed sample search or the API's undated browse default); on-device recent searches; packaging the cove, destination photographs and vehicle-class artwork; the hotel card tier line; My Trips grouping and paging; the Account rows (no password reset, Terms and Privacy, Travel support, masked saved details); the iPad tab placement; the price stub's scoped test assertions; a haptics platform channel; the full Geist family; and dark appearance (not designed this release; the app stays light).
- DESIGN.md's native section needs one correction (the Live Numbers line), which this step does not own.
- Goldens still missing: flights, cars, pickers, sign-in, account, the cancellation sheet, the refund tracker, skeleton, empty and offline states, system pages, 200%, Bold Text, Increase Contrast, landscape and tablet widths. The seven render defects in `mobile.md` 9.1 are fixed in the build.
- The finish review and the documenter run after the build, on simulator and emulator captures of the running app.
