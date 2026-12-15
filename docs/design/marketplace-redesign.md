# Traveler website redesign (December 2026)

The traveler website follows the category standard for hotel and flight marketplaces. It replaces the earlier cream paper, Newsreader serif and burnt-orange look described in [travel-desk.md](travel-desk.md). The staff console and the Flutter app keep their existing palettes. The quality bar is Airbnb, Expedia, Booking.com and Navan / Mindtrip.

## Mobbin references

Each screen was inspected through Mobbin MCP. Layout patterns are adapted, and no Mobbin preview, copy or brand asset is used in the product.

| Reference | Screen | Decision in DJL |
| --- | --- | --- |
| [Expedia](https://mobbin.com/screens/3748378f-5b55-4355-b2f4-24dae74830ef) | Stays home | Product tabs sit directly on one contiguous search bar. |
| [KAYAK](https://mobbin.com/screens/89307915-8f3b-4ab1-b6ee-4ee01298ced9) | Flights home | One raised search row with a single primary search action at its end. |
| [Perk (TravelPerk)](https://mobbin.com/screens/3a424130-ef10-4935-837a-8d8d775ccec8) | Booking home | The chosen mode changes the fields in the search bar. |
| [Expedia](https://mobbin.com/screens/64392bef-4acb-43d4-9372-459b6e6c202e) | Hotel results | A left filter rail beside photo, details and price columns, with refundability marked on each result. |
| [Perk (TravelPerk)](https://mobbin.com/screens/ba4331ed-3c86-4c7b-bd19-7153a30b5b8b) | Hotel results | The price column is fixed to the right edge and holds the primary action. |
| [Mindtrip](https://mobbin.com/screens/8f31c0ed-f92d-42d2-ab42-299700ace18c) | Flight results | Times, duration and stops are read as one row per leg. |
| [Navan](https://mobbin.com/screens/d3ea6546-936d-49b3-8b9b-41d259377104) | Room options | Cancellation terms sit next to the rate. |
| [Mindtrip](https://mobbin.com/screens/ffe48557-c0d3-440b-a6d9-eaa588f4871f) | Trip summary | The itinerary is on the left and a sticky cost summary is on the right. |
| [Kiwi.com](https://mobbin.com/screens/12181c41-fe71-46e2-985a-328d8a9dccf5) | Checkout | Visible checkout steps sit above a two-column payment page. |
| [KAYAK](https://mobbin.com/screens/6ef67be6-358b-4249-b955-2e47b3be50bd) | Trips | One trip per row, with status and the next action. |

## Type and palette

Geist, a variable sans-serif, sets every size from 12px captions to 56px page titles. Hierarchy comes from size and weight steps (450 to 700). All prices, times and dates use tabular numerals. The font is self-hosted from `packages/design-tokens/fonts/geist` ([licence](licenses/geist-OFL.txt)).

The palette lives in [traveler-colors.json](../../packages/design-tokens/traveler-colors.json). `generate.py` turns it into `traveler-theme.css`, which only the traveler app loads after the shared theme. `verify.py` checks every text, focus and status pair for contrast. The palette is:

- a white ground and cool grey panels;
- near-black ink;
- one blue for actions, selection and focus;
- green for refundable, amber for amounts paid at the property, red for errors.

## Components

- **shadcn/ui:** buttons, fields, native selects, checkboxes, alerts and pagination.
- **HeroUI v3:** breadcrumbs on detail, checkout and trip pages; chips for refundable and nonrefundable rates and property fees; an accordion for secondary price and booking notes.
  - Imported per component (`@heroui/react/chip`).
  - Styled by DJL roles in `globals.css`, because HeroUI's own theme reuses the same Tailwind colour names.
- **Aceternity Card Hover Effect:** the Belize City offer rail.
- **React Bits Fade Content:** the destination photograph.

Native date inputs and selects are kept so the browser and accessibility tests keep driving the real controls. An empty date shows an "Add date" hint in place of the browser's `yyyy-mm-dd` mask.

## Navigation, menus and account (second pass)

| Reference | Screen | Decision in DJL |
| --- | --- | --- |
| [Expedia](https://mobbin.com/screens/7c0048d9-ac37-448d-9dcf-eb1d04e61de3) | Account menu | The menu header names the traveler, then account links, then sign-out under a divider. |
| [KAYAK](https://mobbin.com/screens/4f091bef-fda8-4ccd-92b5-be4b61ddd548) | Account menu | The avatar trigger shows the profile name, and the menu opens from the top-right edge. |
| [GetYourGuide](https://mobbin.com/screens/2fb73c82-5b1a-48c5-84ed-9edda27c319d) | Profile menu | Every menu row has an icon, with support and sign-out set apart from the main links. |
| [Navan](https://mobbin.com/screens/76e19aef-1fb0-4350-a261-f6edf499a80c) | Guests picker | Guest counts use minus and plus steppers with a Done action instead of a list. |
| [Expedia](https://mobbin.com/screens/0570c9bd-363b-4589-8c84-7c97570cd09a) | Travelers picker | The stepper panel opens under its own search field. |
| [Expedia](https://mobbin.com/flows/61cba8c4-db06-4483-8df8-597a22ad3d0c) | Sign-in flow | A focused single-column form with one primary action. |
| [Navan](https://mobbin.com/screens/7d992d12-6653-45af-8b29-dd2ac45e6e5c) | Profile settings | A left section nav beside the account content. |
| [KAYAK](https://mobbin.com/screens/38c39e03-cc27-43c1-b13f-fc3a856da8d2) | Trips overview | The next trip is promoted above the trip list. |

Dribbble search results for "dropdown menu", "travel login page" and "travel dashboard" were used for visual calibration only. The calibration covered floating menus with icon rows and check marks, split sign-in layouts with a destination photograph, and dashboard stat rows. No Dribbble artwork is used in the product.

- **Navbar:** a sticky translucent header that gains a hairline and shadow once content scrolls under it. Hotels, Flights and My trips sit in a segmented pill whose white highlight slides between items (Motion `layoutId`). Help sits beside a Radix dropdown account menu that changes with the session.
- **Dropdowns:** every native select keeps its element, value and label. On fine pointers, a custom animated listbox (or a stepper for guests and passengers) replaces the platform popup. Touch devices keep the native picker.
- **Dates:** a two-month range calendar writes into the native date inputs. Filled dates are shown as "Sat, Feb 6".
- **Search state:** a progress line runs under the header and stale results dim while a new search loads, so a stale result cannot be opened.
- **Account:** signed-out visitors get a split sign-in screen with Sign in and Create account tabs.
  - **Create account** asks for an email and a password. A live rule turns green at 15 characters, and an eye button shows or hides the password. A new traveler is signed in straight away and lands on the dashboard under "Your account is ready".
  - **Sign in** puts email and password first. Below an "or use a test traveler" divider, the Traveler A and B test profiles stay one click away; the browser tests use them.
  - Signed-in travelers get a dashboard with section navigation, trip counts, the next trip, recent bookings and saved traveler details.

## Home page and theme (third pass, December 6, 2026)

The traveler site moved from "one blue" to a black and lemon-yellow theme, following a reference travel landing page the user supplied. The home page was rebuilt around it. The palette lives in [traveler-colors.json](../../packages/design-tokens/traveler-colors.json):

- black (`#0E0E10`) for type and primary buttons;
- lemon (`#F3EF6B`) for selected and "next" states and the footer;
- mint, peach and rose for small badges.

| Reference | Section | Decision in DJL |
| --- | --- | --- |
| [TravelPerk](https://mobbin.com/sites/sections/248d0038-1aa0-4aae-95fd-5dda4d1182ef) | Hero | Floating UI cards around a centred headline. DJL's cards show a live Banff rate and a live Toronto to London fare. |
| [TravelPerk](https://mobbin.com/sites/sections/0e3573b7-0cf1-4b65-a96f-6a788cc39a26) | Feature bento | Mixed cards: one lemon, one photograph, one interface card. |
| [Ramp](https://mobbin.com/sites/sections/c2278adb-74bb-4181-af8a-d801936e8309) | Feature cards | Each card carries a small working interface: a receipt, a cancellation timeline, refund steps. |
| [TravelPerk](https://mobbin.com/sites/sections/338aab87-bc64-496c-9ab5-a716e5da4f2f) | Footer | A brand-coloured footer with link columns over a giant wordmark. |
| [Kiwi.com](https://mobbin.com/screens/d7019bfa-8308-4ac1-9a2f-322ee7056dbd) | Stay cards | Destination chips above a row of priced stay cards. |
| [Airbnb](https://mobbin.com/screens/99e4c984-570e-4675-b8ec-e035c6298b2f) | Stay cards | Photo-first cards with a badge on the image and the price at the foot. |
| [Navan](https://mobbin.com/screens/967c1ebe-fb71-491f-8124-2815a5d0d7ce) | Business booking | Totals and refundability are stated on every card. |

The new home page has these sections:

1. **Hero:** "Explore Canada" over a generated misty cove. It has city thumbnails with a live city count, frosted cards for Banff and a Toronto to London fare, and the search card overlapping its lower edge.
2. **Browse by stay type:** a scrolling rail of seven categories (Beachfront, Lakefront, Mountain, Ski, Waterfront, City, Historic) with line icons. Counts and "from" prices come from the API, and each card links to a category search. The API's `/v1/hotels` endpoint gained a `category` query.
3. **Stays worth the trip:** 12 photographed stays with country filter chips. Motion layout animates the filtering.
4. **Coast to coast, and beyond:** a city bento with parallax photos, plus chips for the remaining cities.
5. **Fly from Canada:** ticket cards for six routes. A dashed line draws in on scroll, and the plane slides on hover.
6. **Built for trips that have to add up:** a sample receipt, the My trips photo card, a cancellation timeline and refund steps, all using real sample offer data.
7. **Call to action band, then the lemon footer.**

Other changes in this pass:

- **Inventory:** the synthetic catalog gained 12 fictional stays in Canada, the United States, the United Kingdom, Japan and France, and five airports (YVR, YYC, LHR, CDG, HND). Flights on routes outside the original Belize fixtures use distance-based schedules and fares; Belize fixtures and their tests are unchanged.
- **Icons:** every traveler icon comes through `apps/web/src/components/icons.tsx` (Hugeicons since December 6, 2026; see below).
- **Logo:** the mark is a lemon sun over a horizon on an ink tile. The favicon is rendered by `packages/design-tokens/compass.py` (`horizon_png`).
- **Photo sources:** listed in [licenses/photo-credits.md](licenses/photo-credits.md).

## Results page (fourth pass, December 6, 2026)

| Reference | Screen | Decision in DJL |
| --- | --- | --- |
| [Perk (TravelPerk)](https://mobbin.com/screens/ba4331ed-3c86-4c7b-bd19-7153a30b5b8b) | Hotel results | A grouped filter sidebar beside photo-left cards, with one strong black action. |
| [Kiwi.com](https://mobbin.com/screens/861fe098-3ac6-468d-95e5-9565d273bc75) | Hotel results | Quick filter chips above the list, with the selected chip filled. |
| [Expedia](https://mobbin.com/screens/366ef02f-e2a3-450b-ac04-bbc7fe6892c3) | Hotel results | Refundability and totals stated on every card. |
| [Navan](https://mobbin.com/screens/b4d82333-f812-4cc2-b3ac-d2a8ca55a973) | Hotel results | The price sits in its own column with the total spelled out. |

The hotel and flight results pages now use the home page's world:

- a photographed header frame with the search card overlapping it;
- lemon stay-type chips that link to category searches;
- a rounded filter panel with a black Apply pill;
- concentric result cards with a muted price panel and a staggered entrance.

The native selects, checkbox, labels and price text that the browser tests drive are unchanged.

The "Back to results" link on room and fare pages is now a plain document link. In Next 16.2.10 the client router sometimes dropped that navigation: the server answered with a complete 200 response, but the page never changed. `tests/browser/traveler.mjs` failed about one run in three because of it. A plain link goes through the browser, and `ResultLink` still restores keyboard focus to the result the traveler opened, by checking the referrer.

## Icons (December 6, 2026)

At the user's request, the traveler site's icons moved from Phosphor to Hugeicons, free Stroke Rounded (`@hugeicons/react` 1.1.10, `@hugeicons/core-free-icons` 4.4.0).

- Names were resolved with the Hugeicons MCP `search_icons` and checked against the installed package.
- The shim `apps/web/src/components/icons.tsx` keeps every local name, so call sites did not change.
- Phosphor and lucide-react were removed from `apps/web`.
- Travel glyphs in use: `Beach02`, `Sailboat`, `Mountain`, `Snowflake`, `Lighthouse`, `City01`, `Castle01`, `BedDouble`, `Airplane01`, `AirplaneTakeOff01`, `AirplaneLanding01`, `Luggage01` and `Location01`.

## Room detail page (December 6, 2026)

The hotel room page (`apps/web/src/features/hotels/offer-detail.tsx`) now follows the home and results pages:

- A big tight title with the stay type badge and the nightly price beside it.
- A three-tile gallery in a 40px frame: room photo, city photo (from `placePhoto`), and a Lemon guest-rating tile.
- An Ink "stay at a glance" strip, amenity tiles, and a cancellation timeline built only from the offer's own terms, deadline and check-in.
- A Lemon-headed price card, shared with the flight detail page.

Checkout keeps its own layout: `HotelFacts` and `CancellationPolicy` are unchanged there (`HotelFacts` gained optional `className` and `showRoom` props). The "Price details" heading, "Back to results" link and "Check final price" link keep their names, so the browser tests still find them.

## Product registry, accessibility and performance pass (December 7, 2026)

Package `web-traveler`. The black and Lemon home design, and every label and role the browser tests drive, are unchanged.

### One registry for product kinds

- `apps/web/src/lib/products.ts` maps each kind (`hotel`, `flight`, and a disabled `car`) to its route, label, trip label, Hugeicons glyph, fallback photo, party-size field, sort options and copy (search region, button, empty state, price notes, totals, pending status).
- `apps/web/src/features/products/` holds one view module per kind (`hotel-view.tsx`, `flight-view.tsx`) plus `fallback-view.tsx`, registered in `registry.ts`. Pages compose shared layout around a kind's view; no page branches on "hotel or else flight".
- Unknown kinds fail closed: `productForKind` returns a neutral fallback (title, subtitle, terms and price only) and routes outside the enabled set (`isSearchKind`) send checkout back to "Choose a trip first".
- Cars: the entry exists with label "Cars", route `/cars`, `Car01Icon` and a fallback photo (`destinations/banff.webp` until a credited car photo lands under `public/images/cars/`). It stays hidden from navigation, the mode switch, the sitemap and checkout until `enabled` is set. Shipping it means: flip `enabled`, add `car-view.tsx` with one line in `registry.ts`, and add entries to the per-route tables in `listings.tsx`, `search-form.tsx` and `search-validation.ts` (TypeScript flags each one).

### Accessibility

- Home scroll reveals animate opacity and transform only. Nothing is hidden with `visibility`, so destination tiles and fare tickets stay in the Tab order and the accessibility tree before they scroll in; focusing inside one reveals it at once. Reduced motion is unchanged (static, visible).
- Dark panels (`.cta-band`, `.feature-card.ink`, `.flights-intro`) set `--color-focus` to Lemon, so the focus ring stays visible on ink.
- Every route has its own title: search titles follow the results heading ("Stays in Banff | DJL Travel"), detail titles use the offer name, and private pages use generic titles with `noindex`. No customer identifiers appear in titles.
- `/terms` and `/privacy` carry a fixed "Placeholder text for counsel review" banner. They are linked from the footer and from a line under the checkout consent box, outside its label, so the box keeps its accessible name.
- A branded 404 (`app/not-found.tsx`), `robots.txt` (disallows `/account`, `/checkout`, `/trips`, `/backend/`) and a sitemap of public pages only. Set `DJL_PUBLIC_WEB_ORIGIN` in production for canonical URLs.

### Search validation

`features/hotels/search-validation.ts` mirrors the API's rules as pure functions: required fields, no start date before today (device calendar; date inputs also get `min` after mount), an end date after the start, hotel stays of 1 to 30 nights, and three-letter, distinct airports ("yyz — Toronto" becomes `YYZ`). Messages appear in the existing red inline error under the bar. The server stays authoritative.

### Layout shift

The root `loading.tsx` skeleton was replaced by a Suspense boundary inside the results page. The photographed header and search card render immediately from the query; only the results area waits, behind a placeholder that keeps the "Loading travel options…" status and reserves at least a viewport of height. Home and other routes no longer swap a generic skeleton for the real page.

### Responsive images

Photos in `public/images/{home,destinations,stays}` have width variants next to the originals (`name-<width>.webp`): hero 960/1600, destinations 160/480/800, stays 480, wing and lounge 700, shoreline 600. They were resized with macOS `sips` (lossless PNG intermediate) and encoded with `cwebp -q 80 -m 6`:

```sh
sips -s format png --resampleWidth 480 banff.webp --out /tmp/v.png && cwebp -q 80 -m 6 /tmp/v.png -o banff-480.webp
```

`lib/images.ts` lists them; `responsiveImage(path, sizes)` returns `src`, `srcSet`, `sizes` and intrinsic `width`/`height`, and `thumbnail(path, min)` serves the 160px copy to the 52px avatar stack and the hero float card (which is now lazy, so phones that hide it do not download it). Paths not in the list, including supplier photos and `harbour-house.webp` (the fallback test blocks that exact URL), load exactly as before.
