# Search results navigation

The traveler site uses a flat white header at the top of the page. A compact floating surface takes its place while scrolling. On a results page the applied itinerary replaces the links as soon as the main search form moves above the header. The menu button still opens navigation, account controls and language selection. Scrolling back to the form restores the full navigation. This behavior is limited to search pages with usable criteria.

The edit dialog renders the same search component as the main page. It starts from the applied criteria, keeps edits separate until submission and uses the same client and server validation. The drawer and dialog use Radix focus handling. The flight summary shows airport codes and adapts to one-way and return itineraries. Space permitting it includes the cabin. Narrow summaries use the people icon and a number while retaining the full accessible label. Car summaries omit the driver age and residence.

This change builds on [the project's account menu and navigation references](marketplace-redesign.md#navigation-menus-and-account-second-pass). No new imagery was added. The existing menu's Banff photo continues to use the [project's destination assets](licenses/photo-credits.md).

Use `node tests/browser/itinerary-navigation.mjs` on the local flight-enabled website for the search regression and `node tests/browser/traveler-navigation.mjs` for general navigation. Set DJL_CHROME to a local Chromium binary if needed.
