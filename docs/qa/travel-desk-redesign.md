# Travel Desk redesign QA

The final integrated build `mock-72a9eb5636c6c09e` was reviewed on 4 December 2026 around 15:49 UTC. The traveler site ran at `http://127.0.0.1:3000/` and staff at `http://localhost:3001/staff`. This review used public synthetic fixtures in Brave Computer Use and isolated real Chromium sessions on macOS.

## Homepage hierarchy and destination links

The opening view has a single booking section with the Hotels & flights heading and search form. The Belize City photo and Stay and flight details rail follow it as one destination feature. At 1440 CSS px the rail sits alongside the photo. At 768 and 390 px it stacks beneath the photo. The three headings and three destination actions have distinct purposes, with no duplicate generic discovery section or horizontal page overflow at the checked widths.

| Visible action | Result and price verification |
|---|---|
| See Belize City stays | Opened `/hotels` with `destination=Belize City`. The destination field stayed populated and the Belize mock stays rendered. |
| Harbour House | Keyboard activation opened `/hotels/hotel-nonrefundable` for Belize City, February 6–7, 2027, one guest and one room. The card and detail agreed on USD 141 for one night, including USD 6 payable at the property. |
| Toronto to Belize City | Keyboard activation opened `/flights/flight-direct` with YYZ to BZE, February 6, 2027, one-way economy, one passenger. Coastal Airways detail retained the route and matched the card’s USD 481.50 per traveler. |

[Clean 1440 px homepage](screenshots/desktop_web/travel-desk/homepage-1440.png), [768 px homepage](screenshots/desktop_web/travel-desk/homepage-768.png), [390 px homepage](screenshots/mobile_web/travel-desk/homepage-390.png), [city stays](screenshots/desktop_web/travel-desk/featured-belize-stays-1440.png), [dated Harbour House](screenshots/desktop_web/travel-desk/featured-harbour-house-1440.png), [dated Coastal Airways](screenshots/desktop_web/travel-desk/featured-yyz-bze-1440.png).

## Search and keyboard

The hotel form submitted Belize City, March 18–20, 2027, two guests, one room. The real results showed eight stays. Opening Harbour House retained the dates and displayed an independent USD 282 stay total, with USD 270 payable online and USD 12 payable at the property. Browser Back restored the result link’s solid outline.

At 390 px, keyboard selection switched the home form to Flights. Submitting YYZ to BZE on March 13, 2027 for two passengers preserved the query. The Air Meridian result showed a March 14 local arrival marked next day, with a USD 877.00 total. A separate real Chromium tablet run repeated the flight route and fit checks at 768 px. The first keyboard target was the visible Skip to content link. [Hotel search detail](screenshots/desktop_web/travel-desk/hotel-detail-1440.png), [390 px flight results](screenshots/mobile_web/travel-desk/flight-search-results-390.png), [768 px flight results](screenshots/desktop_web/travel-desk/flight-search-results-768.png).

## Typography, theme and reduced motion

Both local origins successfully served the same two bundled WOFF2 assets with HTTP 200. Browser font faces showed loaded Newsreader for the headline and Public Sans for interface text. The computed web roles matched on traveler and staff: paper `#FCFAF6`, ink `#242336`, terracotta accent `#AE3A1B`, plum focus `#424785`, and inverse `#28283F`. Shared web contrast checks passed, including 6.14:1 for white primary-button text, 8.15:1 for focus against paper, and 6.77:1 for alert text against rose.

The independently tested staff sign-in showed an indigo outline on the alias field after keyboard Tab. The signed-out refunds route showed a berry-text denial alert on rose. Representative internal traveler detail retained the same new palette and local type. The local browser runs reported no hydration or runtime errors. In reduced-motion profiles at 390 and 768 px, scrolling the actual destination image into view kept FadeContent fully opaque, left the photo untransformed, and produced no running page animations. [Public staff keyboard capture](screenshots/staff_web/travel-desk/staff-sign-in-keyboard-1440.png), [shared palette inputs](../../packages/design-tokens/web-colors.json).

## Disposition

Passed the independent redesign checks on the final build. This review covers signed-out staff UI. The coordinator’s separate clean run exercised authenticated workflow and booking regression evidence. [Coordinator staff journeys](screenshots/staff_web/travel-desk-journeys), [coordinator traveler journeys](screenshots/desktop_web/travel-desk-journeys).
