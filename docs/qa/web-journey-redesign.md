# Traveler web checks

December 13, 2026, Toronto. Source fingerprint `mock-63ea1e7f71a9b47e`, traveler web `2db72da1f1c0d78f`. Local Next.js production build and the isolated provider sandbox. Unpinned system clock. Synthetic traveler roles A and B. No production deployment or real transactions.

| Journey | Observed result |
|---|---|
| Guest rental search | Selected dates on the calendar, edited age and residence, filtered reservable rates, sorted by price and signed in. The selected search was restored. A separate airport shortcut retained its changed date. |
| Traveler A | Requested a final Duffel Test Drive quote, confirmed a pay-at-counter reservation, checked the three-component breakdown in My trips and canceled it. No payment was taken. |
| Traveler B | Switched sign-up and login tabs, signed in, viewed the first rental breakdown, checked History and confirmed canceled rows were absent from Active. |
| Flight search | Typed city names, selected by pointer and keyboard, swapped the route and searched Vancouver to Tokyo for January 17. The sandbox returned 13 results. The fare detail page opened with itinerary information. |
| Hotel results | Separate mock profile on ephemeral local ports rendered a two-night Banff stay. Duffel Stays remains blocked by the account's HTTP 403. Both preview processes were stopped. |
| Layout | Automated Chromium checks covered 320, 390, 760, 800, 1024, 1100 and 1440 CSS pixels. No page-level horizontal overflow or client errors were reported on the final run. The guest views were also checked at 320. |
| Accessibility | The automated WCAG A and AA checks on the home, guest trips, car, flight and sign-in pages reported no violations. Keyboard testing covered airport selection. This does not certify screen-reader support. |

The Next.js production build and type checks passed. The traveler suite passed 656 tests across 55 files, including regression cases for keyboard airport selection, canceled totals and inconsistent quote breakdowns. The automated price test does not assume a permanent sandbox price. These checks do not certify production inventory, payment or account security.

[Desktop captures](screenshots/desktop_web/journey-redesign/) and [mobile viewport captures](screenshots/mobile_web/journey-redesign/) are from the website. The [reservation example](screenshots/desktop_web/journey-redesign/rental-history.png) masks traveler and reservation details. The masked blocks are not part of the interface.
