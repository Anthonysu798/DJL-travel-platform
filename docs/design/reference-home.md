# Home and bottom navigation

The supplied December 13 mobile reference supersedes the floating capsule and three-tab layout for this revision. The first screen is Home. Explore keeps the existing catalog and search history. My Trips and Profile retain the trips and account journeys.

The source image is bundled as assets/images/home/travel-art.png. HomeArt uses its illustration regions for the waterfront, aircraft, mark, portrait, product icons and city images. The system status area, text, action buttons, fields, sheets, badges and bottom tabs are live controls. The illustration contains an example portrait. It does not represent a verified account photo. Confirm distribution rights before publication.

The local guest preview reads the optional DJL_TRAVELER_NAME build setting. Without it or after sign-in the greeting omits the name. The two planning suggestions use relative dates and make no inventory claim. Successful hotel searches take priority. Destination hearts save a device preference. The bell opens the in-app inbox. The avatar switches to Profile.

The sandbox returns NOT_SUPPORTED on hotel searches. Home keeps the hotel form requested in the reference and displays the supplier response. Explore continues to exclude hotel inventory in that profile. The test API supplies prices for flights and rates for available cars.

## Compact Home search

The latest mobile reference uses black for the selected navigation icon, label and top marker. The background stays white. Hotels, Flights and Cars share the same editable rows and yellow search action. The route row includes the swap action. Add return opens the calendar and selecting a return date switches to a round trip. The cross beside a return date restores one-way travel. The Cars row opens the rental date range and shows the supplier pickup and return times. The connected provider remains in test mode. Explore and the results editors retain their expanded controls.


## Home interactions

The sky and waterfront are fixed behind the Home scroll view. Scrolling the first 72 logical pixels gradually covers the waterfront with a solid reading surface. Returning to the top reveals the image again. The status area changes with the rest of the background. No color overlay covers the scrolling text. The brand, greeting, plane, notification bell, avatar, search card and discovery sections scroll together below the system icons. The bottom tabs stay visible. The bell and road trip glyphs animate their SVG artwork on state changes. System Reduce Motion disables those effects. The avatar and tab selectors use selection haptics. Pulling down requests fresh flight totals, hotel availability where supported, recent searches and booking updates. Home and Explore share an in-flight fare request. Flight and hotel history take precedence over the two planning suggestions.

Swipe Popular destinations horizontally to browse all five places. Tap a heart to save a destination on this device. The red heart and count reflect the selection. Tap the count to filter saved places in the same row, or tap again to show all. This replaces the destination sheet. The Continue planning sheet sizes itself to the visible rows, with All, Flights and Hotels filters when both types are available. Planning choices restore a search without booking. Cards scale and highlight briefly on selection. A yellow outline identifies the form that received the change. When reduced motion is active the feedback uses color without scaling. The weekend selector computes the next four Friday-to-Sunday ranges. Selecting a drive fills the nearby airport counter and dates. These are route suggestions, with availability and prices checked by DJL at search time.

The inbox shows saved-place events and changes to comparable flight totals during the current session. Selecting a fare requests a fresh search. When signed in, the latest booking page supplies current trip and refund states. Read markers use secure storage scoped to the service and session identity. Read markers can persist across restarts. The inbox does not provide remote push delivery or a complete server-side change history.
