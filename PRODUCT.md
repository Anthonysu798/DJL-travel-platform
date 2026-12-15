# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

General travelers on a broad hotel and flight marketplace: anyone searching for a place to stay or a flight, comparing options, paying, and later returning to check, change or cancel a trip. Travelers belong to organizations in the data model, but the site serves them as individual travelers.

## Product Purpose

DJL Travel lets a traveler search, compare and book an individual hotel stay or flight, then service it (receipt, cancellation, refund) from any client. Success is a booking the traveler understands before paying, at a price that does not change after the final quote, and a trip that stays serviceable on web, iOS and Android.

## Positioning

One backend owns every price, quote, cancellation term and refund decision, so what a traveler sees on any client is the server's binding answer: final quotes, explicit cancellation deadlines and fees, and property-collected charges are shown before payment, never discovered after it.

## Operating Context

Traveler web app (Next.js) at the root origin: home with combined hotel/flight/car search, hotel results and room detail, flight results and fare detail, car rental results and vehicle detail, checkout with a synthetic payment, My Trips with receipts and cancellation, account and support. A separate staff console and a Flutter app share the same API. This release runs locally on synthetic fixtures and mock suppliers.

## Capabilities and Constraints

- Hotels, flights and car rentals are independent transactions; bundled packages are out of scope.
- Car rentals: pick-up and drop-off counters (one-way within one country), counter-local dates and times within counter hours, 1 to 30 days, driver age band. Young-driver and one-way fees are charged online in the total; the deposit, extra-kilometre charges and other counter fees are paid at the counter in the counter currency (details.depositCurrency). Cancellation is tiered: free, fee, late (fee until pick-up) or none.
- One-way and round-trip flights with cabin and passenger count; hotel stays with dates, guests and rooms.
- Refundable and nonrefundable rates, cancellation deadlines with fees, and pay-at-property amounts are real states the UI must show.
- Prices, authorization and risk decisions live on the server; the client only formats them.
- Redesign scope (Dec 2026): the traveler website and the staff console share the black and lemon theme, type and motion rules of the traveler home page. The Flutter app keeps its native layouts on the shared native tokens.

## Brand Commitments

- The name "DJL Travel" stays. The mark was redrawn on 2026-12-06 as a lemon sun over a horizon on an ink tile.
- DJL Travel is a Canadian company (stated by the user, 2026-12-06). Copy leads with Canada and other large countries, not Belize. The Belize records stay in the synthetic catalog only as test fixtures.
- Pinned look (2026-12-06, replaces the Dec 2026 "category standard" preference): black and lemon-yellow, after a reference travel landing page the user supplied. Details are in `.impeccable/surfaces/apps-web.md`. Quality bar: Airbnb, Expedia, Booking.com, Navan / Mindtrip and TravelPerk.

## Evidence on Hand

- Synthetic inventory only: seeded hotels (e.g. Grand Resort & Residences, Harbour House in Belize City) and flights (e.g. YYZ to BZE). Labelled synthetic; no real suppliers, reviews, ratings sources, customers or press exist.
- Images: `apps/web/public/images/` (Belize waterfront illustration, Harbour House, reef flight), all generated or synthetic.
- No testimonials, partner logos, award claims or traveler counts exist; none may be invented.

## Product Principles

1. The price you see is the price you pay: totals, fees and property charges are visible before commitment.
2. Cancellation terms are first-class information, not fine print.
3. Search first: a traveler can start a search from the first screen without signing in.
4. One trip, every client: what a traveler books here must read the same on mobile.

## Accessibility & Inclusion

Every required screen must be reachable with a keyboard; reduced motion is honored; WCAG AA contrast for text and controls.
