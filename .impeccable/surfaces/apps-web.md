---
version: 1
slug: "apps-web"
primary_target: "apps/web"
related_targets: []
---

# Traveler website (apps/web)

Scope: every traveler route (home, hotel and flight results, offer detail, checkout, My trips, trip receipt, account, support, error and loading). Visitor mode: Operate for every task route; the home page is Persuade (2026-12-06): it sells the marketplace and still starts a search within seconds.

Audience and job: general travelers searching, comparing and booking one hotel stay or one flight, then returning to check or cancel. Constraints: native date inputs, selects and labels stay (browser tests drive them); money and airport-time formats stay; no invented ratings sources, reviews, claims or inventory.

Quality bar: Airbnb, Expedia, Booking.com, Navan / Mindtrip.

## Direction contract

PIN (user, 2026-12-06): "I want the hotel home ui/ux page to be like this, with categories, using that exactly theme as well", with a reference shot of a travel landing page: a giant black sans headline centred over a soft, misty photograph in a rounded frame, frosted floating cards either side, a white search card with bold segment labels and a round black search button overlapping the photo's bottom edge, a "Select category" rail of outlined cards with line icons and pastel badges, pill navigation with a lemon selected state, and a black "Sign up" pill. The user also asked for a B2B-grade card layout for hotels and flights, Canada and other large countries instead of Belize, real stock photos, Higgsfield imagery and GSAP scroll motion. The pin replaced the "one blue" category-standard world; no direction roll was run.

THESIS: A calm, high-key travel world in black and lemon. Big confident type over misty water, generous white, outlined cards, and a single lemon highlight for whatever is selected or next.

OWN-WORLD: White ground with warm-neutral grey panels, near-black ink for type and primary buttons, lemon (#F3EF6B) as the only accent (selected nav, chips, arrows, footer field, ticket planes), and pastel mint, peach and rose for small status badges. Geist throughout, 800 weight for display, tabular numerals for every price and time. Pill buttons, 28px panels with 20px inner photos, hairline borders, soft tinted shadows only on raised or floating parts.

STORY: The visitor lands on "Explore Canada", searches straight from the floating card or browses by stay type, compares photographed stays filtered by country, opens a city from the bento, scans fares on ticket cards, then reads why the totals hold before creating an account.

FIRST VIEWPORT: 68px white header (horizon mark and DJL Travel left; Hotels · Flights · My trips centred with a lemon sliding pill; help, Log in and a black Sign up pill right). Below it a rounded hero photograph (generated cove with a boathouse in the mist) holds a centred 7rem "Explore Canada", one supporting line, an overlapping row of city thumbnails with "11 cities in 5 countries", a frosted Banff card on the left and a YYZ to LHR fare ticket on the right. The hotel/flight tabs and the search card overlap the photo's lower edge. Signature motion: the headline rises out of its mask while the photo settles from 1.14 scale, the floating cards unblur in, and on scroll the photo drifts down while the cards drift up at different depths.

FORM: user-pinned (reference shot); no seed.

## Recorded adaptations

- Task routes keep left-aligned page titles; only the home hero and the closing sections centre, as the pin shows.
- Radii: pills for every button and chip, 14px controls, 28px panels and cards with 20px photos inside an 8px inset (concentric), 44px hero frame.
- Home numbers are live: category counts, per-night prices, city counts and fares come from the synthetic API for one fixed sample search (Feb 6 to 8, 2027), never typed into the page.
- The reference's emoji reactions and "Loved from 500k users" line were replaced with city thumbnails and a true city count, because the product has no such reviews or user numbers.
- Category badges only state data the catalog holds: Refundable when every stay in the type is refundable, otherwise the top rating.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
