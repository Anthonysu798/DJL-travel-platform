# My Trips · December 14, 2026

Local build cf70b548a51d8001. V12-MOB-TRIPS.1 remains open for release. [Implementation files](files.md)

[SE before and after](guest.jpg) · [Bookings and empty states](reservations.jpg) · [Android navigation](android.jpg) · [Controlled size comparisons](responsive.jpg) · [SE interactions](shortcuts.mp4)

## Experience

- The guest view opens on a coastal panorama with a short plane entrance. A paper ticket groups the account actions. All three search shortcuts and the Explore action fit on the iPhone SE at standard text size. Tiles react to touch and respect reduced motion and the existing haptics preference. Larger type switches the product row to a list.
- Signed-in travelers can search, filter by period, open the illustrated booking-type sheet and view an itinerary. It uses the same loaded reservations and filters as the list. Upcoming local events come first, followed by previous dates. Only confirmed or ticketed events with valid dates appear. Selecting one routes to the existing receipt. Cards preserve the original status, refund state, quote and payment handling.
- The next reservation uses a matching photo when available. A generic aircraft-wing image or illustrated route provides context for other bookings. The destination name, route and local dates come from the booking. The countdown follows the device's calendar day. No fee, deadline, ticket or availability is calculated by the new design.
- The empty state offers one main search action and direct product shortcuts. French, Spanish and both Chinese catalogs include revised countdown and empty-state text. The shared tab label now fits its widest word to keep longer translations readable.

## Checks

Guest and synthetic Traveler A ran against the local test service on port 4386. The native screenshots span the review passes. No real bookings or charges were created.

| Check | Observation |
| --- | --- |
| iPhone SE 3, 375 × 667 | [Original](before-guest.png) and [updated](se-guest.png) guest view. Rent a car opened [Cars on Home](se-cars.png). [Explore destinations](se-explore.png) preserved the existing discovery selection. The video removes idle stretches. |
| Android API 36, 1080 × 2400 | [Guest](android/guest.png), [loading](android/loading.png), [booked](android/trips.png), [type picker](android/types.png), [hotel filter](android/hotels.png), [itinerary](android/timeline.png). Search returned a synthetic January 18 stay and a flight under review. The filtered timeline only shows the stay. The countdown changed from 34 to 35 days after the local-date correction. |
| Controlled renders | The paired booked and empty comparison uses Flutter widgets with mock repositories and the January 7, 2027 fixture clock. Other examples include [pressed state](states/pressed-375-en.png), [flight](states/flight-375-en.png), [search](states/search-375-en.png) and [upcoming itinerary](states/timeline-375-en.png). These are separate from the native captures. |
| Layout coverage | Guest, empty and booked views exercised at 320 × 568, 375 × 667, 440 × 956, 360 × 800, 390 × 844, 412 × 915 and 820 × 1180. Include French at 200%, Spanish at 130%, Simplified and Traditional Chinese, and reduced motion. |
| Automated checks | [955 selected tests](regressions.txt) passed before the final image prefetch adjustment. [153 focused tests](focused.txt) and [scoped analysis](analysis.txt) passed afterward. The sets overlap. |

Use the [local test setup](../mobile-refresh/README.md) for the API. From the mobile directory, run the following commands. Controlled screenshots go to the local trips-review output folder.

```sh
flutter analyze --no-pub lib test/trips_visual_review.dart test/organizer_test.dart test/loading_geometry_test.dart test/features/trips/
flutter test --no-pub -r expanded --concurrency=3 test/trips_visual_review.dart test/features/trips/ test/loading_geometry_test.dart test/organizer_test.dart
flutter test --no-pub -r expanded --concurrency=3 test/{trips_visual_review,mobile_refresh_test,inbox_swipe_test,tour_test,organizer_test,loading_geometry_test,loading_review,refresh_review,explore_review,place_sheet_review,place_sheet_test,explore*_test,guide*_test}.dart test/features/{home_interactions,reference_home,home_inbox}_test.dart test/features/home/home_browse_test.dart test/features/account test/profile_flow_test.dart test/auth_flow_test.dart test/core/language_test.dart test/features/trips/ test/features/{hotels,cars,flights,checkout} test/features/platform_discovery_test.dart test/ui/components_test.dart test/traveler_session_test.dart
```

## Artwork

[Original panorama](../../../apps/mobile/assets/images/home/trips-riviera.webp) generated with ImageGen and encoded as a 1600-pixel-wide WebP. This is decorative artwork and does not identify an accommodation. The other illustrations reuse the existing app assets, including the suitcase, passport and three product miniatures. The Explore banner uses the [existing Banff photograph](../mobile-refresh/credits.md).

Create a production-ready landscape background artwork only, ultra-wide panoramic 3:1 ratio, full bleed edge to edge. Cinematic photo-real editorial travel photography of a sunlit Mediterranean headland on the Ligurian coast seen from a boat offshore. A cluster of picturesque tiny pastel ochre, apricot and ivory buildings terraced on a lush green cliff firmly on the RIGHT third. Looking across turquoise sparkling sea to the left with two small white sailboats. A soft faraway layered blue mountain coastline, gorgeous simple coastal shapes. Strong leading lines. The top 48 percent is open pale powder blue sky with only a few soft hazy wisps, particularly leave the upper LEFT completely empty and pale for a title to be added by the developer. Most town detail concentrated in the middle-right around the horizontal center line. Sunlit water across the bottom 27 percent. Fresh natural colors, rich sea blue, warm afternoon sun, an airy breezy optimistic Riviera holiday photograph, crisp small details readable at thumbnail scale. No words, no type, no frames, no UI elements, no mockups, no illustration overlays, no plane, no people close by, no luggage, no logos. Landscape crop as wide as possible.

The additional 16 Pro Max simulator stalled during two launch attempts. The 440 × 956 examples are controlled Flutter renders. Android recovered after the emulator finished booting. Its captures precede the last picker image prefetch change. The SE guest screen was verified again afterward.

Physical-device vibration and frame pacing, screen-reader quality, live inventory and the complete release matrix were not verified. All work remained local.
