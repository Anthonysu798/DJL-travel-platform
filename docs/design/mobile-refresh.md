# A trip from first open to receipt

A returning traveler should be able to start a familiar search on Home, open Explore without travel dates, then check a saved booking in My Trips. The yellow horizon, small travel objects, Geist, pale paper and ink carry across the three tasks. Reserve large, high-contrast photos for the places themselves. The illustrated onboarding scenes introduce the product and never represent a hotel offer.

## Reference review

| Observed screen | Decision |
| --- | --- |
| [Qantas trip overview](https://mobbin.com/screens/49071a71-2f4e-474c-bcd9-cfd59a2aab60) | Put the next confirmed journey first. Use dates for scanning and preserve the booking status on every card. |
| [Deel inbox](https://mobbin.com/screens/301d2fe0-80c5-456e-94f1-1315a50ec1eb) and [Revolut notifications](https://mobbin.com/screens/f279e075-cb96-414a-90d8-071cb1e7d3ff) | Pair an unread selector with chronological headings. Give swipe actions an accessible menu equivalent and a five-second undo window. |
| [Expedia launch](https://mobbin.com/screens/0616602f-576d-42f1-b921-1dd76ac194c6) and [Airbnb](https://mobbin.com/screens/f070057a-bb3f-44f4-a224-ca83e4c25685) | Match the native mark to the Flutter handoff. Keep the illustration and explanation in the skippable tour. |
| [Earlier Explore research](explore-guide.md) | Keep the photograph, mood miniatures and place sheet, add regional coverage beyond the first collections and keep search available while scrolling. |

The reference layouts were studied for interaction and hierarchy. The application contains no copied Mobbin imagery. The previous guide's offline behavior has changed. A first visit requires the published guide, and later sessions can restore public records. Cached metadata does not guarantee offline access to remote photographs.

## Illustration sources

Three original ImageGen assets ship as optimized WebP files in `apps/mobile/assets/images/home/`. The sheet and avatar illustrations from the previous iteration remain in place. The new files use these prompts.

### inbox.webp

One coherent horizontal 3:1 strip of exactly THREE premium 3D collectible miniatures for an illustrated travel app. Fully TRANSPARENT alpha. Each occupies its own square spaced apart with clear transparent margins, each centered horizontally at 1/6, 1/2, 5/6. Left: glossy lemon yellow rounded classic mailbox with raised red flag and a white envelope peeking out. Center: plump red enamel heart resting on a tiny folded ivory and pale-blue travel map. Right: black leather wallet with a yellow payment card and one floating gold coin. Studio soft key light, equal scale at the same angle, rounded tactile edges, polished stop-motion art direction with material detail. Each is one unified object completely separated from the others. No text, background, grid, labels, watermarks, scenery, or frames.

### journey-case.webp

Square transparent isolated premium 3D travel app illustration of a miniature open lemon yellow hard-shell suitcase containing a neatly folded light blue paper map, ivory boarding cards with a tiny plane emblem, a small vintage black camera and a navy passport with gold globe. A tiny single white airplane with yellow tail climbs out of the suitcase to the upper right. Whimsical tactile collectible, elegant industrial toy design, three quarter angle with camera slightly above. Soft realistic studio lighting, fine material detail and crisp edges, no lettering, no figures, no numbers, no watermark, no UI, no background, whole silhouette centered with clear transparent margin 6 percent. Intended for My Trips empty state.

### tour-plan.webp

Vertical 4:5 premium toy photography for a travel app onboarding panel. A tiny ivory and navy mansard hotel with amber lit windows and lemon-yellow striped awning sits on a green hilly coastal promontory, with a winding pale road carrying one tiny bright yellow vintage car down to the turquoise seaside. A single miniature ivory passenger jet with a lemon tail and silver engines flies in the pastel blue sky above the little hotel. Beautiful carefully art directed 3D stop motion diorama, realistic tactile model details, soft sunlight from left, white puffy clouds. Bright and clean full bleed, subjects centered in safe middle 70 percent, no letters, no logos or type or interface. Clearly an illustrated miniature, not a real property photo.

## Photographs

The [photo register](../qa/mobile-refresh/credits.md) covers all catalog photographs. The new entries were selected through a one-time manual import using Wikipedia page metadata and Commons file metadata. Review the linked source, attribution and license for every new photograph before publication. Preserve credits and license links on derivatives. See [Commons reuse guidance](https://commons.wikimedia.org/wiki/Commons:Reusing_content_outside_Wikimedia/licenses/en) and the [Unsplash license](https://unsplash.com/license). The app calls DJL for the guide and media. There is no runtime Wikipedia, geocoding or photo search dependency. [Nominatim](https://operations.osmfoundation.org/policies/nominatim/) and [OurAirports](https://ourairports.com/data/) were evaluated as possible enrichment sources. Neither is a new runtime provider.
