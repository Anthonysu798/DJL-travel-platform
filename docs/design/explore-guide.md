# DJL Explore · 14 December 2026

**Design read**  A traveler can open this tab in a bright airport queue with one thumb and no itinerary. Show a place, a reason to go and a way to keep it in the first screen. Keep booking fields on Home. The new brief supersedes the Explore ticket layout in mobile.md §6.4 and V12-MOB-EXPLORE.1 for this screen.

## What changed

| Before | After |
|---|---|
| The cove, introduction and three booking forms competed with Home. | A compact title, origin, flexible date and one large photograph lead straight to a trip idea. |
| A traveler had to pick dates and airports before most discovery. | Local editorial ideas work offline. Filters expose a matching count. The detail opens a dated plan that can be changed before a search. |
| Home had a five-city local saved list. | Both tabs observe the same save state. Local lists are scoped to guest or signed-in owner. The optional platform controller retains its own merge consent and queue. |
| Flight and stay boards appeared below search fields. | A mood strip and trip-length collections make browsing independent of supply. A separate test fare collection uses the shared, dated response. |

## Directions weighed before building

| Criterion | Photo-led guide | Geographic browser | Preference-first shortlist |
|---|---|---|---|
| Immediate usefulness | First idea without input | Requires geographic context | Needs preferences |
| Originality | Collectible miniatures and a randomized trip reveal | Familiar pin and map pairing | Useful but resembles a search |
| Difference from Home | Full photo instead of form | Strongest | Weak |
| Navigation | Swipe, tap, Back | Pan, zoom and synchronize | Multiple sheets |
| Booking path | Detail to existing result routes | Marker to detail to search | Short once configured |
| Discoverability | Visible options | Off-camera places hidden | Places invisible until setup |
| Thumb reach | Mood strip and sheet actions | Small marker targets | Strong sheet ergonomics |
| Performance | Bundled WebP and lazy lists | Tile IO and camera work | Cheap locally |
| Data fit | Twelve credited places already available | No map SDK, destination coordinates, licensed offline map tiles or approved tile service in mobile | Only six sample routes by default |
| Scale | Add reviewed stories to the catalog | Needs clustering, attribution and region data | Needs much broader comparable inventory |

The guide wins for an undecided traveler. Borrow the shortlist's optional constraints. Avoid implying that a gateway airport represents an exact destination coordinate. No location permission is required.

## Reference decisions

* [Skyscanner Explore on Mobbin, iOS](https://mobbin.com/screens/ff19cc3d-c3f7-463e-9cfc-f5956afd76be) showed editorial content and a separate Saved entry. Lead with a photograph and retain a heart at the point of interest. DJL has no verified price-drop history to promote.
* [KAYAK on Mobbin, web](https://mobbin.com/screens/fd764e27-e35c-468b-bf81-8862878c3dd3) showed a selected result in context with filters still in reach. Keep the filter state and restore the selected photograph after detail. [KAYAK's Explore instructions](https://www.kayak.com/c/help/search/) informed the departure and fare controls.
* [Airbnb's wishlist help](https://www.airbnb.com/help/article/1236) informed the save control on both card and detail. DJL saves a place only. A saved photo makes no price promise.
* The original DJL [Home](../qa/explore/ios/home-before.png), [My Trips](../qa/explore/ios/trips-before.png), [destination rail](../qa/explore/ios/destinations-before.png) and [profile sheets](../qa/screenshots/ios/V12-MOB-ACCOUNT/profile-sheets.jpg) informed the native sheet silhouette, accessible tap targets, local photos and model materials.

## Assets and implementation

Destination images use the existing [photo and license manifest](../../packages/travel-data/catalog.json) and [credits](licenses/photo-credits.md). These show places, not supplier properties. The new mobile files under `apps/mobile/assets/images/destinations/` are banff.webp, montreal.webp, muskoka.webp, quebec-city.webp, tofino.webp and whistler.webp. Montréal was converted from the catalog JPEG. Other destinations reuse their bundled originals.

Built-in ImageGen produced one transparent sprite strip, compressed as `apps/mobile/assets/images/home/guide-souvenirs.webp` (1200 px wide). It provides a balloon for Surprise me and four mood illustrations. All uses the existing profile globe. Prompt follows.

> A single transparent horizontal sprite strip for a premium travel app, exact 3:1 wide panoramic canvas. Exactly FIVE independent small tactile polished 3D collectible souvenirs in one straight row, ALL equally spaced and centered in five equal-width cells at 10%, 30%, 50%, 70%, 90% horizontal centers, vertical centerline 50%. Keep each object within its own cell, about 15% of canvas width, clean transparent gaps. Same size and visual weight. From left to right: 1 bright lemon yellow and ivory striped hot air balloon with little brown wicker basket, 2 tiny teal mountain diorama with snowy peaks and pine trees, 3 miniature city skyline of blue glass skyscrapers with yellow sun, 4 tiny tropical sand island with green palm tree and a blue wave, 5 miniature lemon yellow retro travel van with roof luggage. Front three-quarter views, high-end industrial toy product renders, soft tactile realism, warm sunlight from upper left, smooth surfaces, slightly rounded edges. No frames, no labels, no text, no shared ground, no grids, no extra objects, absolutely no background.

Under `apps/mobile/lib/features/home/`, `data/explore_guide.dart` owns the editorial catalog, date/range choices, sample matching and draw. `data/guide_saves.dart` links both UIs. In `presentation/pages/`, `explore_page.dart` owns the root and handoffs, `guide_cards.dart` the photographs and collections, `guide_sheets.dart` the filters and reveal, and `guide_detail.dart` the trip plan. Shared search controllers moved to `booking_searches.dart`. `travel_home.dart` reads the shared saves and supplies thumbnails for additional saved cities. Existing booking routes, tab shell, money logic and provider config are unchanged. Copy additions live in `packages/i18n/messages/{fr,es,zh-Hans,zh-Hant}.json`. See [verification](../qa/explore/README.md).
