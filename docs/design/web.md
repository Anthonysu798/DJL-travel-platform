# Web discovery and staff design

The [current website design](travel-desk.md) records the eight Mobbin screens, typefaces, colors, component choices and artwork used for the new traveler and staff sites. The sections below document the original mock release and its component migration.

## Original Mobbin evidence

Web search used one Mobbin flow query for hotel search and booking. Observations are from the visual previews of the linked flow.

- Step 1 places destination, arrival/departure and guest count together over the hotel entry image. DJL keeps these inputs in one labeled form below the editorial introduction, so all fields stay legible and the form remains visible at narrow widths. [Klook, Searching hotels, step 1](https://mobbin.com/screens/677ea72e-a9f4-4c52-87e4-3238b1095a57)
- Step 2 keeps the surrounding query visible while dates are being edited. DJL persists the complete search query in the results URL, which also keeps the dates and occupancy together when someone changes one input or uses Back. [Klook, Searching hotels, step 2](https://mobbin.com/screens/4f4ee2cf-34af-4946-8118-8b0202357b29)
- Step 3 repeats the search query above a separately sorted list and aligns the rate and action across rows. DJL keeps the edit form above results, gives fees and total a consistent place, and shows the rate's currency and basis beside the number. [Klook, Searching hotels, step 3](https://mobbin.com/screens/4d92c754-d62a-44a8-a044-14488580e6bf)

## Visual system

The traveler home pairs a broad left headline and labeled booking controls with a single architectural photograph. Search results and staff queues use horizontal rules and compact rows for scanning. Rollovers and discovery image motion acknowledge navigation and selection. Checkout and staff controls use stable positions, tabular totals, explicit statuses, and visible focus. Reduced motion disables discovery animation and transitions.

The traveler hero pairs deep harbor with sea-glass lettering. The same harbor field anchors the staff header. Lagoon identifies the primary action on both sites, pale sea glass marks selection and confirmation, and oxblood identifies errors. Prices use lagoon on light surfaces. Both Next.js apps use locally owned shadcn/ui registry components with Radix interactions and the shared coastal tokens.

## Asset rights

Mobbin imagery is referenced by link for interaction study. DJL does not ship those images. Traveler photography in the app is generated for the synthetic release and represents fictional properties.

- `apps/web/public/images/harbour-house.webp` is an original generated image of a fictional hotel lounge, used on the travel home and Harbour House room.
- `apps/web/public/images/reef-flight.webp` is an original generated image of a Caribbean coastline viewed from a mock journey, used on initial flight discovery.

[Native flow findings and platform decisions](mobile.md) cover date entry, inventory selection and trip servicing. The shared palette checker checks that both websites import the shared CSS, verifies the Flutter palette binding, and measures text, control and focus contrast. To change a color, edit the shared JSON and run `python3 packages/design-tokens/generate.py`. Run `python3 packages/design-tokens/verify.py`. The Chromium layout suite exercises keyboard focus, reduced-motion media, complete price breakdowns and content wrapping at 390, 768 and 1440 pixels.


## Website components

Both apps have a `components.json` configured for Tailwind v4, Radix, Lucide and the Aceternity registry. The component sources live under each app’s `src/components/ui`; the shared `packages/design-tokens/components.css` maps shadcn’s color roles onto the website palette. Field labels, native selects and checkboxes retain their form names and accessible relationships. Feedback uses Alert, status indicators use Badge, and search, account, checkout, receipts and staff records compose Card and Field primitives. Staff queues use Item; traveler navigation uses NavigationMenu. [shadcn configuration](https://ui.shadcn.com/docs/components-json) · [shadcn license notice](licenses/shadcn-ui.txt).

The traveler hero uses Aceternity Hero Highlight with a harbor-colored dot field. Travel discovery and the authorized staff module list use Card Hover Effect composed with shadcn Card. Pointer and keyboard interactions share one highlight per group. Reduced-motion users get static cards, visible keyboard focus and a static hero. Labels and prices remain readable without the effect, and the staff server supplies only modules that the current session may open. [Hero Highlight](https://ui.aceternity.com/components/hero-highlight) · [Card Hover Effect](https://ui.aceternity.com/components/card-hover-effect).

To add a component, run the shadcn CLI from the owning app, inspect the registry source and use the existing semantic color roles. Both apps can resolve names such as `@aceternity/card-hover-effect`. Keep local adaptations when updating a previously imported component.
