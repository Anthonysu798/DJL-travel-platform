# Explore · Place detail sheet

The place opens inside the Travel navigator. The photo remains behind a three-position sheet. Pull down to see the destination, tap the handle for planning, or drag up and scroll for search information. A date edit stages the new start until Done. Length changes update the end by calendar days. Flights remain one-way. Cars use the gateway counter. Dates belong to this detail visit and flow to the existing results controllers.

## References reviewed

| Reference | Application in DJL |
|---|---|
| [Apple Maps on Mobbin, iOS](https://mobbin.com/screens/612cb8b2-c283-42a9-967a-f68ed9fb0f51) | Keep the location visible as the traveler moves between overview and actions. |
| [AllTrails on Mobbin, iOS](https://mobbin.com/screens/b8f80f9c-8cc7-491e-96a2-264834760e57) | Prioritize one specific place and a readable introduction with a clear exit. |
| [Booking.com on Mobbin, iOS](https://mobbin.com/screens/42dd45a2-1924-4e6e-b0ac-36c76bca8721) | Keep date selection provisional and show the selected range at confirmation. |
| [Farhan Ahmed Jibon on Dribbble](https://dribbble.com/shots/27734500-Trip-Planner-Map-Mobile-App-UI-UX) | The trip drawer and split start/end display informed the date layout. The destination photo is the geographic context here. |
| [Sk Raju Hossin on Dribbble](https://dribbble.com/shots/27706770-Premium-Travel-Booking-Mobile-App) | Used the multi-service booking concept to group the available actions by product. |

The references are research only. The bundled destination photos retain their existing credits. The custom SVG plane and dashed trail are in apps/mobile/lib/features/home/presentation/pages/trip_dates.dart. The sprite is apps/mobile/assets/images/home/trip-actions.webp. Built-in ImageGen generated the transparent source, compressed to 960 px WebP with the following prompt.

> A single transparent panoramic 3:1 sprite strip for the transport actions in an elegant travel app. Exactly THREE standalone miniature 3D collectibles, individually isolated on a perfectly transparent background with wide transparent spacing. Three equal invisible square cells centered at x 16.7%, 50%, 83.3%, y 50% of image. Each subject fully inside its own square with at least 10% clear padding. First left: one ivory commercial passenger jet, lemon yellow tail and winglets, banking right with nose up at 25 degrees in three-quarter view, silver turbines, no clouds. Center: one charming ivory boutique hotel building with a navy blue mansard roof, tiny golden yellow striped entrance awning, little windows, a pair of miniature green potted trees by front door. Right: one sporty lemon yellow compact crossover car shown in front three-quarter view facing left, black wheels, dark tinted windows. All three objects equal visual weight and size. Sophisticated realistic studio product renders of finely crafted glossy enamel toys, crisp silhouettes, very soft contact shadows directly below, soft warm daylight from top left, slight isometric angle. No people, no text, no lettering, no logo, no icons or buttons, no backgrounds, no ground, no extra objects, no tile edges, no overlapping.

The sheet and controls are in guide_detail.dart, trip_dates.dart and trip_actions.dart. The project already resolved flutter_svg 2.3.0 transitively. It is now a direct dependency. Relevant tests include test/place_sheet_test.dart, test/place_sheet_review.dart and test/guide_journey_test.dart.

## Verification · December 14, 2026

[Native four-state review](review.jpg) · [Interaction clip](trip.mp4) · [Synthetic hotel handoff](stay-results.png)

iPhone SE simulator, guest, local mock service on port 4381, debug Flutter kernel cce49babdae6. Opened Explore → Coast → Tofino, changed from three nights to six, expanded the photo, returned to the planner, opened the calendar, chose January 22 and confirmed. The stay result received Tofino, January 22–28, 2027, one guest. Back retained six nights and the date choice. The hotel listing and price are test data. The clip trims idle time between gestures and holds the final frame.

First pass identified an uncovered photo edge in the expanded image position and a Spanish service label wrapping mid-word. The revised crop covers the full drag range. Long labels stack, and large text uses a 2 × 2 length control. Renders were checked at compact and tablet sizes, including French 200% and Spanish 130%. Tested duration changes, sheet drags and calendar-to-search handoffs at 320 × 568, 375 × 667, 393 × 852, 412 × 915 and 820 × 1180.

From apps/mobile the following targeted tests passed (191) and analysis was clean.

```sh
flutter test --no-pub -r expanded --concurrency=2 test/{place_sheet*,explore*,guide*}.dart test/features/{home_interactions,reference_home,home_inbox}_test.dart test/features/home/home_browse_test.dart test/features/account test/profile_flow_test.dart test/auth_flow_test.dart
flutter analyze --no-pub lib/features/home test/{place_sheet*,explore*,guide*}.dart
```

The iOS debug sync printed the existing native_assets SdkRoot warning. Installation and native interaction succeeded. Android emulator, live availability, physical haptics and a hardware screen reader are unverified for this revision. No live booking, commit or deployment.
