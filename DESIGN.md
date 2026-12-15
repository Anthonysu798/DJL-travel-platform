---
name: DJL Travel
description: The traveler website for searching, comparing and booking one hotel stay or one flight, with the final price and terms shown before payment.
colors:
  ink: "#0E0E10"
  ink-hover: "#2B2B30"
  paper: "#FFFFFF"
  surface: "#FFFFFF"
  lemon: "#F3EF6B"
  on-lemon: "#0E0E10"
  muted: "#F4F4F2"
  hairline: "#E8E8E5"
  control-border: "#8B8D94"
  secondary-text: "#5C5E66"
  focus: "#0E0E10"
  success: "#0B7347"
  success-surface: "#E5F4EC"
  warning: "#8A5800"
  warning-surface: "#FFF2D6"
  error: "#BE1E3A"
  error-surface: "#FDEDEF"
  error-border: "#EFA6B2"
  peach-surface: "rgb(253 232 214)"
  on-peach: "rgb(122 62 10)"
  rose-surface: "rgb(252 225 228)"
  on-rose: "rgb(155 35 53)"
typography:
  hero:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "clamp(3.4rem, 1.2rem + 8.4vw, 7.25rem)"
    fontWeight: 800
    lineHeight: 0.98
    letterSpacing: "-0.04em"
  display:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "clamp(2rem, 1.25rem + 2.4vw, 3.25rem)"
    fontWeight: 800
    lineHeight: 1.02
    letterSpacing: "-0.04em"
  headline:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "clamp(1.75rem, 1.3rem + 1.6vw, 2.5rem)"
    fontWeight: 720
    lineHeight: 1.12
    letterSpacing: "-0.03em"
  title:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "clamp(1.375rem, 1.2rem + 0.6vw, 1.75rem)"
    fontWeight: 750
    lineHeight: 1.1
    letterSpacing: "-0.035em"
  title-sm:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1.125rem"
    fontWeight: 680
    lineHeight: 1.25
    letterSpacing: "-0.02em"
  price:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1.5rem"
    fontWeight: 700
    lineHeight: 1.15
    letterSpacing: "-0.025em"
    fontFeature: "\"tnum\""
  body:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1rem"
    fontWeight: 400
    lineHeight: 1.5
    fontFeature: "\"ss01\", \"cv11\""
  lead:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "clamp(1.0625rem, 1rem + 0.3vw, 1.25rem)"
    fontWeight: 400
    lineHeight: 1.45
  label:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "0.875rem"
    fontWeight: 600
    lineHeight: 1.4
  search-label:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1.0625rem"
    fontWeight: 700
    lineHeight: 1.3
    letterSpacing: "-0.01em"
  caption:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "0.8125rem"
    fontWeight: 400
    lineHeight: 1.35
  wordmark-giant:
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif"
    fontSize: "min(16rem, 14.5vw)"
    fontWeight: 800
    lineHeight: 0.78
    letterSpacing: "-0.04em"
rounded:
  check: "6px"
  badge: "8px"
  item: "10px"
  control: "14px"
  menu: "16px"
  photo: "20px"
  card: "20px"
  float: "22px"
  panel: "28px"
  cta: "40px"
  hero: "44px"
  pill: "999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "20px"
  2xl: "24px"
  3xl: "28px"
  4xl: "40px"
  gutter: "clamp(16px, 4vw, 40px)"
  section: "clamp(72px, 9vw, 128px)"
components:
  button-primary:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.paper}"
    rounded: "{rounded.pill}"
    typography: "{typography.label}"
    height: "44px"
    padding: "8px 16px"
  button-primary-hover:
    backgroundColor: "{colors.ink-hover}"
    textColor: "{colors.paper}"
  button-outline:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    height: "44px"
    padding: "8px 16px"
  pill-link:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    height: "52px"
    padding: "0 22px"
  signup-pill:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.paper}"
    rounded: "{rounded.pill}"
    height: "46px"
    padding: "0 22px"
  nav-link:
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    height: "40px"
    padding: "8px 16px"
  nav-link-current:
    backgroundColor: "{colors.lemon}"
    textColor: "{colors.on-lemon}"
  mode-tab:
    backgroundColor: "{colors.muted}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    height: "44px"
    padding: "0 16px"
  mode-tab-selected:
    backgroundColor: "{colors.lemon}"
    textColor: "{colors.on-lemon}"
  search-card:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.panel}"
    padding: "10px"
  search-segment-focus:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.photo}"
    padding: "14px 22px"
  search-submit:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.paper}"
    rounded: "{rounded.pill}"
    size: "72px"
  filter-chip:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    height: "46px"
    padding: "0 18px"
  filter-chip-selected:
    backgroundColor: "{colors.lemon}"
    textColor: "{colors.on-lemon}"
  rail-arrow-next:
    backgroundColor: "{colors.lemon}"
    textColor: "{colors.on-lemon}"
    rounded: "{rounded.pill}"
    size: "60px"
  category-card:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.panel}"
    padding: "28px"
  stay-card:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.panel}"
    padding: "8px 8px 18px"
  stay-photo:
    backgroundColor: "{colors.muted}"
    rounded: "{rounded.photo}"
  ticket:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.panel}"
    padding: "22px 24px"
  ticket-plane:
    backgroundColor: "{colors.lemon}"
    textColor: "{colors.on-lemon}"
    rounded: "{rounded.pill}"
    size: "36px"
  place-tile:
    backgroundColor: "{colors.muted}"
    textColor: "{colors.paper}"
    rounded: "{rounded.panel}"
    padding: "24px"
  feature-card:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.panel}"
    padding: "clamp(24px, 2.6vw, 32px)"
  feature-card-lemon:
    backgroundColor: "{colors.lemon}"
    textColor: "{colors.on-lemon}"
  feature-card-ink:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.paper}"
  cta-band:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.paper}"
    rounded: "{rounded.cta}"
    padding: "clamp(56px, 8vw, 104px) clamp(16px, 4vw, 40px)"
  cta-primary:
    backgroundColor: "{colors.lemon}"
    textColor: "{colors.on-lemon}"
    rounded: "{rounded.pill}"
    height: "54px"
    padding: "0 26px"
  footer:
    backgroundColor: "{colors.lemon}"
    textColor: "{colors.on-lemon}"
  badge-mint:
    backgroundColor: "{colors.success-surface}"
    textColor: "{colors.success}"
    rounded: "{rounded.pill}"
    padding: "5px 12px"
  badge-peach:
    backgroundColor: "{colors.peach-surface}"
    textColor: "{colors.on-peach}"
    rounded: "{rounded.pill}"
    padding: "5px 12px"
  badge-rose:
    backgroundColor: "{colors.rose-surface}"
    textColor: "{colors.on-rose}"
    rounded: "{rounded.pill}"
    padding: "5px 12px"
  input:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.control}"
    height: "44px"
  result-card:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.card}"
    padding: "12px"
  menu:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.menu}"
    padding: "6px"
    width: "264px"
  calendar-day-edge:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.paper}"
    rounded: "{rounded.pill}"
    size: "42px"
  calendar-range:
    backgroundColor: "{colors.lemon}"
    textColor: "{colors.ink}"
---

# Design System: DJL Travel (traveler website)

Scope: `apps/web`, plus the staff console (`apps/staff`), which shares the traveler theme and is described in its own section at the end (see also `docs/design/staff-redesign.md`), and the Flutter traveler app (`apps/mobile`), whose native extensions are in the last section (see also `docs/design/mobile.md`). Traveler colors are generated from `packages/design-tokens/traveler-colors.json` into `traveler-theme.css`; shadows, radii and everything else live in `apps/web/src/app/globals.css`. The pastel peach and rose badge colors are written directly in `globals.css` and are not yet in the token file.

## Overview

**Creative North Star: "Lemon Light on Misty Water"**

A calm, high-key travel world in black and lemon. Big confident Geist type sits over soft, misty photography in generously rounded frames; everything around it is white ground, warm grey panels and outlined cards. Black does the work: type, primary buttons, the round search button, the closing band. Lemon is the one accent and it always means the same thing: this is selected, or this is next. It fills the sliding nav pill, the selected mode tab and filter chip, the forward rail arrow, the ticket planes, the date range band, the primary call to action on black, and the whole footer.

The home page persuades (a centred 7rem headline over the cove photo, frosted floating cards, a search card overlapping the photo's lower edge, then a stay-type rail, photographed stays, a destination bento, fare tickets, a feature bento and a black call-to-action band). Task routes (results, detail, checkout, trips, account) keep the same palette and pills but stay left-aligned and denser, with 20px cards instead of the home page's 28px panels. Every number on the page (counts, nightly prices, fares, totals) comes from the synthetic API for a fixed sample search; nothing is typed in as a claim.

This world replaced the earlier "one blue" category-standard world on 2026-12-06 (user-pinned reference: `.impeccable/mocks/pinned-reference.webp`). Action blue and its tints are retired from the traveler website.

**Key Characteristics:**
- White ground, warm grey Muted panels, near-black Ink for type and primary actions, one lemon accent.
- Geist variable sans only; 800 weight for hero, section and footer display, tabular numerals for every price, time and count.
- Pills for every button, tab, chip and badge; 28px panels with 20px photos inside an 8px inset on the home page; 44px hero frame.
- Outlined cards on hairlines that turn ink and lift 3 to 4px on hover; soft ink-tinted shadows only on raised, floating or hovered parts.
- Misty, high-key photography with white gradients or frosted glass carrying text over it.
- GSAP for one authored hero entrance and quiet scroll reveals and parallax; Motion springs for sliding lemon pills; reduced motion is static.

## Colors

A warm achromatic palette with one lemon accent, three semantic money signals and three pastel badge pairs.

### Primary
- **Ink** (`ink`): all primary text, and the fill of every primary action: shadcn accent buttons, the round search submit, the Sign up pill, the footer call to action, calendar start and end days, the current checkout step, the signed-in avatar, the brand-mark tile, the rating badge and tooltip. It is also the focus ring (`focus`) and the hover border of every outlined card.
- **Ink Hover** (`ink-hover`): hover fill of ink buttons.

### Secondary
- **Lemon** (`lemon`) with **On Lemon** (`on-lemon`): selected and next. The sliding header nav pill, the selected Hotels/Flights mode tab, the selected filter chip (a pill that slides between chips), the forward category-rail arrow, the dot behind each search-segment label, the plane disc on fare tickets, the arrow discs on stay cards and place tiles when hovered, the date-range band, the finished step on the feature timeline and status list, the price-receipt feature card, the call-to-action primary on black, trip and carrier icon tiles, text selection and the full footer field. Text on lemon is always Ink.

### Neutral
- **Paper / Surface** (`paper`, `surface`): page ground and every card, panel, menu and the search card. Both pure white.
- **Muted** (`muted`): hero backing, results header band, segmented trays, hovered search segments and menu rows, the whole search card while it holds focus, stay-card arrow discs at rest, placeholder photo fields, consent rows, guest avatar.
- **Hairline** (`hairline`): every border and divider at rest, including outlined cards, chips, rail arrows and the dashed ticket and receipt rules.
- **Control Border** (`control-border`): input strokes, stepper buttons, timeline dots at rest, dashed route lines, struck past calendar days, dashed empty states.
- **Secondary Text** (`secondary-text`): leads, captions, meta, placeholders, inactive tabs.

### Semantic and pastel
- **Success** on **Success Surface**: refundable, confirmed families, assurance checks; doubles as the mint badge.
- **Warning** on **Warning Surface**: amounts due at the property, pending families, next-day arrivals, stop dots, the offline notice.
- **Error / Error Surface / Error Border**: alerts, invalid search segments, the danger menu row.
- **Peach** and **Rose** badge pairs: peach carries a category's top guest rating, rose carries "Nonrefundable" on stays and a stay count on categories.

**The One Lemon Rule.** Lemon marks what is selected or what comes next, and the footer field. It never colors text, a heading or a price, and Ink always sits on it.

**The Black Action Rule.** The primary action on any white surface is an Ink pill (or the round Ink search button). On an Ink surface the primary flips to Lemon.

**The Money Signal Rule.** Mint, amber and rose speak only about refund terms, property fees, status and rating. A price itself is always Ink.

## Typography

**Display Font:** Geist (variable, self-hosted latin and latin-ext, falling back to ui-sans-serif, system-ui)
**Body Font:** Geist
**Label Font:** Geist. Booking references use tabular, slashed-zero numerals with +0.01em tracking; there is no monospace face.

**Character:** One neutral grotesque pushed to 800 for display, with tracking tightened to -0.04em as size grows. Hierarchy comes from size and weight, never a second family. Body text enables Geist's `ss01` and `cv11` alternates; headings balance, paragraphs wrap pretty.

### Hierarchy
- **Hero** (800, fluid 54 to 116px, 0.98, -0.04em): "Explore Canada" only, centred, each word rising out of its own mask.
- **Display** (800, fluid 32 to 52px, 1.02, -0.04em): home section titles and the flights intro. The call-to-action heading uses the same voice at up to 68px; place-tile names at 750 up to 56px.
- **Headline** (720, fluid 28 to 40px, 1.12, -0.03em): page titles on task routes.
- **Title** (750, fluid 22 to 28px, 1.1, -0.035em): feature-card heads. Category names sit at 24px / 650.
- **Title Small** (680, 18px, 1.25): stay-card names; result-card names use 620.
- **Price** (700, 24px, tabular): result-card totals and stat values. Stay and ticket totals sit at 18px / 720; ticket airport codes at up to 38px / 750.
- **Body** (400, 16px, 1.5).
- **Lead** (400, fluid 17 to 20px, 1.45): supporting lines under display titles, secondary text, at most 46ch.
- **Search Label** (700, 17px, -0.01em): the bold segment labels in the search card ("Destination", "Check-in"), each with a lemon dot behind its first letter.
- **Label** (600, 14px): form labels. Nav links and footer links run at 16px.
- **Caption** (400, 13px, 1.35): price notes, terms, meta.
- **Footer Wordmark** (800, up to 256px, 0.78, -0.04em): the giant "DJL Travel" set across the lemon footer.

**The Tabular Money Rule.** Every price, fare, time, date, count and reference renders with tabular numerals.

**The Sentence Case Rule.** Labels, tabs, chips and buttons are sentence case at normal tracking. There are no uppercase tracked labels or kickers above headings.

## Layout

A centred column of at most 1240px with a fluid gutter (16 to 40px). The sticky header is 68px: horizon mark and wordmark left, Hotels · Flights · My trips centred as plain links separated by small ink dots with a lemon pill that slides to the hovered or current link, help icon, Log in and a black Sign up pill right. It rests at 86% white with a 14px blur and gains a hairline and faint drop once scrolled.

Home page structure, top to bottom: a hero frame inset 8 to 16px from the viewport (44px radius, 620 to 820px tall) holding the centred headline, a line of copy, an overlapping row of city thumbnails with a live city and country count, a frosted Banff card on the left and a fare ticket on the right; the mode tabs (right-aligned) and the search card overlapping the frame's bottom edge by 116px; then sections spaced 72 to 128px apart, each with a left-aligned 800 title and lead (the feature bento head is centred): stay-type rail, stays grid (four across), destination bento (one 2x2 tile plus four), flights band (photo intro beside a two-up ticket grid), feature bento (three columns, two tall cards), call-to-action band. The lemon footer follows on every route.

Results pages repeat the home world: a 40px photo frame (the destination's photo, the stay type's photo, the cove for other hotel searches, the wing for flights) with a white veil from the left and an 800-weight title, the search card overlapping its lower edge, then a 288px sticky filter panel beside the result list; detail and checkout with a 320 to 380px sticky price aside; account sign-in split with a photograph; the signed-in dashboard with a 248px sticky sidebar.

Spacing is a 4px rhythm used mostly at 8, 12, 16, 20, 24 and 28px; grid gaps are 20px on the home page. Breakpoints: 1080px (search card to two columns of bordered tiles with a full-width labelled submit, floating hero cards and decorative rings hidden, stays and bento to two columns, flights band and feature bento restack, sticky rails go static), 720px (hero radius 28px, header nav drops to a scrolling second row, stays become a horizontal snap rail at 84%, category cards 78%, tickets and features one column, result rows restack, calendar one month), 460px (bento one column, tighter search segments).

**The Live Numbers Rule.** Counts, nightly prices, fares, totals and the city count come from the API for one fixed sample search. A section with no data does not render; nothing is typed in to fill it.

## Elevation & Depth

Mostly flat and outlined. Structure comes from hairlines and the Muted tone; shadows are soft, long and tinted with ink (`rgb(14 14 16)`), and appear on the search card, on floating and frosted parts, and as a response to hover.

### Shadow Vocabulary
- **Soft** (`0 1px 2px rgb(14 14 16 / .04), 0 4px 12px -4px rgb(14 14 16 / .08)`): outline buttons, result and trip cards at rest, place-tile arrow discs, city thumbnails, hovered pill links.
- **Lift** (`0 1px 2px rgb(14 14 16 / .05), 0 16px 36px -14px rgb(14 14 16 / .22)`): hovered category cards, stay cards, tickets, result rows, Sign up and ink buttons; the focused search segment.
- **Raised** (`0 1px 2px rgb(14 14 16 / .05), 0 24px 56px -20px rgb(14 14 16 / .2)`): the search card and the sticky price summary.
- **Frosted float** (`0 18px 40px -18px rgb(14 14 16 / .3)`, hover `.38`): the hero's floating cards, on 74% white with an 18px blur.
- **Receipt** (`0 18px 36px -20px rgb(14 14 16 / .35)`): the white receipt sitting inside the lemon feature card.
- **Floating**: menus, listbox, stepper and calendar share one 16px white surface with a hairline and a long drop.

**The Hover Lift Rule.** Clickable home cards rest flat on a hairline; on hover the border turns Ink, the card takes Lift and rises 4px (tickets 3px). Photos inside scale 1.05 to 1.06 and arrow discs turn lemon and rotate 45 degrees.

**The Raised Means Actionable Rule.** Only the search card and the price summary are raised at rest; only open menus float. Feature cards, category cards and stat tiles stay flat.

## Shapes

Generously rounded and concentric. Every button, tab, chip, badge, avatar, arrow disc and calendar day is a full pill. Home panels (category cards, stay cards, tickets, place tiles, feature cards, flights intro, search card) are 28px; photos inside a stay card are 20px within its 8px inset, and the receipt and frosted glass panels inside feature cards are 20px. The hero frame is 44px (28px under 720px), the call-to-action band 40px, frosted floating cards 22px with 14px thumbnails. Result rows and the filter panel are 28px with 20px photos and a 20px price panel inside an 8px inset; other task-route cards (panels, stat tiles, dashboard sidebar) use 20px; inputs and alerts 14px; menus and the calendar 16px; menu rows and small "Done" buttons 10px; tooltips and the rating badge 8px; checkboxes 6px.

Fare tickets carry half-circle notches cut into both sides at 58% height and a dashed hairline above the fare. Search segments and route lines use dashed Control Border rules. Images carry a 1px inset outline at 8% black; photographs inside frames drop it.

**The Concentric Radius Rule.** An inner element's radius is the outer radius minus the padding between them: 28px panels hold 20px photos at an 8px inset.

## Components

### Buttons
Pills throughout, sentence case.
- **Primary:** Ink fill, white text, 620 weight, 44px minimum, a 1px contact shadow with a faint inner top highlight; hover moves to Ink Hover with Lift.
- **Sign up / footer call to action:** 46px Ink pills at 650; the footer one carries an up-right arrow that nudges 2px on hover.
- **Pill link:** 52px white pill with a hairline; hover turns the border Ink and adds Soft; the trailing arrow slides 2px. A light variant (92% white) sits on photographs.
- **Outline:** white, hairline, Soft; hover border to Control Border.
- **Text link:** 600 weight with a 2px hairline underline that darkens to Ink on hover.
- **Press:** every button scales to 0.96 on active over 160ms.

### Header
- **Wordmark:** "**DJL** Travel" at 20px (800 on DJL, 450 on Travel, -0.035em) beside the horizon mark: a 32px Ink tile with a lemon half-sun on a white horizon line that rises 1.6px on hover.
- **Nav:** 40px pill links at 16px / 560 (650 when current), separated by 3px ink dots. A lemon pill slides to the hovered link and returns to the current page on a Motion spring (stiffness 520, damping 40).
- **End:** a 40px help icon with an ink tooltip, a Log in text pill that fills Muted on hover, and the Sign up pill. Signed in, the account trigger is a 44px outline pill with an Ink initials avatar and the floating account menu.

### Search Card (signature)
A single white card (28px, 10px padding, hairline, Raised) split into segments by inset hairlines. Each segment stacks a bold 17px label over a 15px value; a 17px lemon dot sits behind the start of each label and grows to 1.25 when the segment takes focus. Hovering a segment fills it Muted; when any segment has focus the whole card recedes to Muted and the focused segment lifts to a white 20px pill with Lift. Keyboard focus outlines the segment in Ink. The submit is a 72px round Ink button with a 26px magnifier that tilts -12 degrees on hover; its label is visually hidden on desktop and shown when it spans full width below 1080px. Native date inputs and selects stay underneath; the date range calendar opens on the floating surface with Ink start and end days and a Lemon range band. Above the card, Hotels / Flights mode tabs are 44px pills on 78% frosted white; the selected tab is Lemon.

### Category Rail
A horizontally scrolling, snap-aligned row of outlined category cards (about 4.4 visible, fading out on the right edge) with a control cluster above: an "All hotels" pill link, a 60px white back arrow and a 60px Lemon forward arrow, which disable at the ends. Each card is 28px, 28px padding, at least 232px tall: a 52px light-weight Hugeicons (Stroke Rounded) line icon, a pastel badge top right (mint "Refundable" when every stay is refundable, otherwise peach with the top rating, otherwise rose with the stay count), the type name at 24px / 650, and tabular meta ("1 stay", "From USD 311.00 a night"). Hover turns the border Ink, lifts 4px and tips the icon -6 degrees at 1.08.

### Stay Card
A 28px outlined card with an 8px inset holding a 20px photo (4:3.1). Over the photo, a frosted white rating pill top left and a mint or rose refundability flag top right. Below, the name (18px / 680) as a stretched link, a pin-icon place line and room line in secondary text, then a hairline-topped foot with the stay total at 18px / 720 tabular, its tax or property-fee note, and a 40px Muted arrow disc that turns lemon and rotates 45 degrees on hover. Above the grid, country filter chips (46px pills with a tabular count) share a Lemon pill that slides to the selected chip; cards re-layout on a Motion spring (stiffness 380, damping 36) and fade and scale in from 0.96.

### Destination Bento
A four-column grid with one 2x2 tile and four single tiles, rows 200 to 290px. Each tile is a 28px photograph with an ink gradient rising from the bottom, the city name at 750 (up to 56px on the large tile) and a tabular stay-count and nightly-price line in 86% white, and a 48px white arrow disc top right that turns lemon and rotates on hover while the photo scales 1.06. Remaining cities follow as 46px outlined pill links with the country in secondary text.

### Ticket Card
Fare tickets in a two-up grid beside a photographic flights intro. A 28px outlined card (22px by 24px padding) with side notches: carrier and a mint stop badge on top, then origin and destination codes (up to 38px / 750) with their cities, joined by a dashed Control Border route line that draws in from the left with a 36px Lemon plane disc at its centre, which glides 18px on hover; below a dashed hairline, departure and arrival times with duration and the fare at 18px / 720. The hero's floating fare ticket repeats this in frosted form.

### Feature Bento
Three columns, two rows, all 28px panels: a tall Lemon card with the live price receipt (a white 20px dashed-row receipt with a Receipt shadow, base, taxes, property fee and a bold total); a tall photograph card with a frosted white glass panel; a white card with a cancellation timeline (24px dots, the first filled Lemon with an Ink ring); and an Ink card whose refund status steps sit on 8% white rows, the last one Lemon. Feature cards carry no icon tiles.

### Call-to-Action Band
A 40px Ink band, centred: a white 800 heading up to 68px at -0.04em, a 74% white line, a 54px Lemon primary pill (hover to white) and a translucent-outlined secondary pill. A single faint lemon ring arcs off the top right corner.

### Footer
A full-bleed Lemon field with Ink text: the wordmark, a short note and an Ink call-to-action pill on the left; Book, Cities and Manage link columns (16px, underline appears on hover); then the giant "DJL Travel" wordmark spanning the width, cropped by its own 0.78 line height; then a base line with copyright and the synthetic-data notice.

### Chips and Badges
- **Soft badges:** 13px / 600 pills (5px by 12px) in mint, peach or rose, tabular.
- **Chips:** 26px pills at 13px / 600 (22px small): neutral Muted, success, warning, accent Lemon, danger. Status pills reuse them.

### Inputs / Fields
- **Style:** 14px radius, Control Border stroke, white, 16px text; labels 14px / 600 above.
- **Focus:** 2px Ink outline offset 2px.
- **Error:** invalid search segments fill Error Surface; alerts use Error on Error Surface.

### Form validation
- **Never the browser bubble.** Traveler forms set `noValidate` and keep their native constraints (`required`, `type="email"`, `maxLength`) as the source of truth. `useFieldErrors` in `apps/web/src/components/form-validation.tsx` checks them on submit.
- **Inline and red:** the field label turns Danger, the control gets a Danger border with a 4px soft Danger ring, and a 14px / 560 message with an alert-circle icon sits under the field (`role="alert"`). It rises 4px out of a 2px blur in about 300ms and leaves in 120ms. Reduced motion only fades it.
- **Behaviour:** the first invalid field takes focus after its message renders. A message clears or updates as soon as the value changes, for example "Use at least 15 characters: 4 more to go."
- **Search bar:** one Danger-surface pill under the card names everything missing ("Enter a destination and choose check-in and check-out dates.") and the empty segments turn red. Date-order and airport problems use the same pill.
- **Copy:** say what to do, not what went wrong ("Enter your password.", "Enter an email address like name@example.com.").
- **Staff console:** the same rules in the shared traveler palette, from `apps/staff/src/components/form-validation.tsx`. Sign-in, invite staff and every record action form set `noValidate`. Field components pass their wording through `useValidation().control(id, {missing, short, format})`, and `required`, `minLength` and `pattern` stay on the control. The message is 13px / 560 with a 15px circle-alert icon. Invalid controls get a Danger border with a 3px 14% Danger ring, and the focus outline turns Danger. Required Radix checkboxes are checked through `aria-required` and `aria-checked`, with the message indented under the label. Examples: "Enter an amount like 25 or 25.50.", "Choose whether to approve or reject the refund."

### Task-route cards
### Results page
- **Header:** a 40px frame holding a place photograph under a white veil, an 800-weight title up to 68px (for example "Stays in Toronto", "City stays", "Flights from YYZ to LHR") and one lead line. The search card overlaps the frame's lower edge by 92px. The photo settles from 1.08 scale on load.
- **Filter panel:** 28px, sticky, 24px padding. The "Refundable only" row is an 18px-radius bordered row that turns green on Success Surface when checked. The sort select is 48px tall. Apply is a full-width black pill.
- **Stay-type chips:** a scrolling row of pill links (All stays plus the seven catalog types) above the list. The current type is filled Lemon.
- **Result rows:** 28px cards with an 8px inset: a 280px photo (20px radius, with a white type tag top-left), the body (21px name at 720, location, a Lemon rating pill with a star, room and dates, the refundability chip, terms) and a Muted price panel (20px radius) holding the 28px / 800 total, the night count, the per-night price, any amount paid at the property, and a full-width black "View room" pill whose arrow nudges right on row hover. Rows rise in staggered at 60ms steps; hover lifts with an Ink border and scales the photo to 1.05.
- **Back to results:** a plain document link, not a client-side Link (Next 16.2 can drop a client navigation back to the page just left). Focus returns to the result the traveler opened.

### Room detail page
- **Header:** the stay type as a Peach badge with "in {city}", the hotel name at the results-page title size (800, up to 68px, -0.04em), the address and the rate chips. The nightly price with taxes sits right-aligned at 36px / 800 (left-aligned below 1080px).
- **Gallery:** a 40px frame with an 8px inset holding three 32px tiles: the room photograph (spans both rows), the city photograph with its name in white over a dark scrim, and a Lemon tile with five stars and the guest rating at up to 64px / 800. Below 1080px the room photo runs full width with the two tiles side by side.
- **Stay strip:** an Ink panel (28px) with the room name at 800 and the check-in, check-out and guest facts in translucent 18px tiles with Lemon icons. The room name is not repeated as a fact.
- **Amenities:** Muted 18px tiles with 30px light icons; one column of icon-and-label rows on phones.
- **Cancellation timeline:** the terms text, then three steps: when you book (amount paid online and at the property), the deadline (Lemon, or Warning Surface "No refund after booking" for nonrefundable rates) and check-in. Steps only show facts the offer carries; a refundable rate without a deadline shows no deadline step.
- **Price card:** a 28px card with an 8px inset: a Lemon 20px head (the "Price details" heading, the stay total at up to 40px / 800, one caption), then the cost lines, the black "Check final price" pill and the assurances. Flights use the same card.
- **Motion:** the gallery tiles and main sections rise in at 60 to 80ms steps and the room photo settles from 1.08 scale; the price card never animates. Reduced motion shows everything at once.

Trip cards and the dashboard keep their established structure. Their icon tiles (trip, carrier, summary thumbnail, benefit) are Lemon with Ink glyphs; the dashboard scrollspy and sign-in tabs use sliding pills (Lemon on desktop, white in Muted trays on mobile).

### Icons
Every traveler icon is Hugeicons, free Stroke Rounded (`@hugeicons/core-free-icons` through `@hugeicons/react`), reached only through `apps/web/src/components/icons.tsx`. That file maps stable local names (for example `BedDouble`, `Plane`, `Island`) to Hugeicons glyphs. Icons render at 16 to 20px inline and 52px on category cards. The stroke is 1.5 by default, 1.25 for `weight="light"` and 2.2 for `weight="bold"`. `weight="fill"` fills the glyph, as on rating stars. No other icon library ships.

### Motion
Defined in `apps/web/src/features/home/home-motion.tsx` (GSAP with ScrollTrigger, `expo.out`) and Motion for React.
- **Hero entrance:** the photo settles from 1.14 to 1 over 2.2s; each headline word rises from 112% out of its mask over 1.2s, 0.09s apart; the floating cards fade, rise 32px, scale from 0.94 and unblur from 8px, 0.14s apart.
- **Hero scroll:** scrubbed over the hero's height, the photo drifts down 14%, the copy rises 18% and fades to 0.35, and the floating cards rise 90px and 160px at different depths.
- **Reveals:** cards marked for reveal batch in from 40px below over 1s, 0.08s apart, once.
- **Parallax:** bento and flights photographs drift from -7% to 7% across the viewport.
- **Route lines:** ticket dashes draw from scaleX 0 over 1.2s, once.
- **Springs:** nav pill (520 / 40), filter-chip pill and stay re-layout (380 / 36).
- **State changes:** 160 to 240ms on `cubic-bezier(.16, 1, .3, 1)`; photo zooms 600 to 700ms.
- **Reduced motion:** GSAP only runs under `prefers-reduced-motion: no-preference`, so content renders in place; CSS transitions collapse to 0.01ms, hover lifts and zooms are removed, springs snap, the search progress sweep freezes.

## Do's and Don'ts

### Do:
- **Do** use Lemon only for what is selected or next (nav pill, mode tab, filter chip, forward arrow, ticket plane, date range) and for the footer field, always with Ink on it.
- **Do** make the primary action an Ink pill on white and a Lemon pill on Ink.
- **Do** set every price, fare, time, date, count and reference with tabular numerals.
- **Do** pull every count, price and fare from the API; hide a section that has no data.
- **Do** nest radii concentrically: 28px panels around 20px photos at an 8px inset, pills for every control.
- **Do** rest home cards flat on a hairline and, on hover, turn the border Ink, lift 3 to 4px and turn the arrow disc lemon.
- **Do** carry text over photographs with a white gradient, an ink gradient or a frosted white panel.
- **Do** keep native date inputs, selects and labels in forms; the calendar and custom menus enhance them.
- **Do** run hero and scroll motion only when reduced motion is not requested, with content visible by default.

### Don't:
- **Don't** bring back action blue, blue tints or the "one blue" category-standard look on the traveler website.
- **Don't** set text, headings or prices in Lemon, or put white text on Lemon.
- **Don't** introduce a second typeface or a monospace face; Geist carries display, body, labels and references.
- **Don't** add uppercase tracked kickers or eyebrows above headings.
- **Don't** invent ratings sources, reviews, user counts, claims or inventory; the pin's emoji reactions and user-count line were replaced with real city data for this reason.
- **Don't** use mint, amber or rose for decoration or for a price.
- **Don't** raise informational panels at rest; only the search card and price summary are raised.
- **Don't** put icon tiles on feature cards.

## Staff console (`apps/staff`)

The staff console uses the traveler theme in Operate mode: precise, calm, restrained motion. Details and the preserved test hooks are in `docs/design/staff-redesign.md`.

- **Theme:** `apps/staff/src/app/globals.css` imports `theme.css`, `states.css`, `components.css`, then `traveler-theme.css` (the same order as apps/web), then `packages/design-tokens/surface.css` for radii (20 card, 14 control, 28 panel), easing, shadows (built with `color-mix` from Ink, no hex) and status-pill tones. `verify.py` fails if that order changes, if staff source imports lucide-react or a serif, or if Lemon is used as a text colour.
- **Type:** Geist only, from the same woff2 files as apps/web. Body 15px. Page titles 750, the sign-in title and ink-band titles 800 with -0.04em tracking. Money, counts, versions and references use tabular numerals; references are monospace with slashed zero.
- **Shell:** sticky white header at 94% with blur and a hairline; horizon mark plus "**DJL** Staff". The signed-in identity is a muted pill (ink initials avatar, alias, role pill), not a control; Sign out is a visible outline pill. The module rail is a white 20px card with 12px items (concentric with its 8px padding). The current item is a Lemon pill with an ink dot and `aria-current`. A muted hover pill follows pointer and keyboard focus and does not move under reduced motion. At 672px and below the rail becomes a horizontally scrolling pill strip that scrolls the current item into view.
- **Sign-in:** a title and the passkey card (28px radius, the one raised surface) beside an ink panel that echoes the home call-to-action band: Lemon rings, the mark, one statement and three factual lines from the access rules. The rings, mark and icons are `aria-hidden`; the statement and facts stay readable by assistive technology. The panel holds nothing focusable and is hidden below 900px.
- **Workspace:** a compact ink band with the title, then module tiles: white 20px cards, a 44px Lemon icon tile (a staff exception to the feature-card rule, because tiles are navigation, not marketing), the title at 700 and the record count at 32px / 800.
- **Queues and records:** a white search card; result rows at least 64px with a muted hover; the row link is the title only, underlined on hover with a 2px arrow nudge. Record details are receipt rows with dashed separators. Action choices are full-width 48px buttons with a 14px radius; the selected one is Lemon with an ink border and a check. Submit buttons are ink pills. The actions card is sticky only from 961px wide and 860px tall, so a long form's submit is never held below the fold. On success, focus moves to the result message.
- **Status pills:** Success on Success Surface for settled, approved, active and similar; Warning on Warning Surface for pending, held, review; Error on Error Surface for rejected, declined, suspended, revoked; anything else Muted. The label is always text.
- **States:** empty states are centred with a dashed border and a 56px muted icon circle; unavailable and error pages are a centred 520px card with a 48px Error Surface circle. The access check shows title and row skeletons, never a spinner.
- **Focus:** a 2px Ink outline everywhere; on ink surfaces (`.on-ink`) the focus role switches to Lemon. Both pairs are checked at 3:1 by `verify.py`.

## Native traveler app (`apps/mobile`)

The Flutter app for iOS and Android, recorded from what ships: the code in `lib/ui`, `lib/ui/shell` and `lib/core/travel_theme.dart`, `packages/design-tokens`, and the goldens in `test/goldens` (iPhone at 402 pt and Android at 360 dp, the component sheets at 100, 130, 150 and 200% and Bold Text, the screen goldens in `p1` to `p6` and `shell`, and the R9 goldens for the checkout Final total at 312% on iOS and 200% on Android and the driver-age sheet at 200% and AX5). Recorded on the R13.1 build: build `mock-e529493752a3911f`, mobile fingerprint `40b32f41827bc8f8`, `lib` and `test` digest `4de3f491…f50e` (R13 plus the FAB-R13-1 chip fix and the owner-approved polish, PM decision 138). The rules above hold unless this section says how the app applies them. The screen-by-screen spec, states and Mobbin flows are in `docs/design/mobile.md`, the surface brief is `.impeccable/surfaces/apps-mobile.md`, and PM decisions 60 to 138 in `PRD.json` settle the open points (138 is the R13 redesign round: the floating capsule, Explore's form as the page, signed-out My Trips with places, Sign in without the toggle, and the RB-01 chip fix; the decision 136 items that R12 was to build are follow-ups and are not recorded here unless the code does them). Mode: Operate for search, results, detail, checkout, trips and account; Explore leans Persuade; Travel support is Read.

### World: Ticket and Ledger

Every transactional object is a printed travel document: the search is a form filled in on the page, a result is a fare stub, a quote is a held ticket, a receipt is the issued ticket and My Trips is the ledger. White documents rest on the Desk (`muted`) under Ink-tinted shadows instead of outlines. Type and primary actions are Ink, and Lemon marks only what is selected or next. Geist is the only face and Hugeicons stroke-rounded the only icon set. Four marks carry the world: the **seam** (a hairline between a document's face and its money stub, and between the rows of the search form), the **route line** (a dashed Control Border rule between two anchors, with the span on a capsule), the **double rule** (two Ink hairlines over every binding total) and the **price stub** (one notched Ink stub with a Lemon action).

- Grounds: Explore and offer detail on Paper; results, checkout, receipts, My Trips and Account on the Desk; sheets on Paper. The section bar's scroll-edge fade takes the ground of the page under it (Paper on Explore, Desk on results, My Trips and Account).
- Light only: there is no dark theme and the app stays light when the system is dark. Status and navigation bars are transparent with dark glyphs, except over the offer detail's photograph, where the status glyphs turn light until the photo scrolls away. Both platforms launch on plain Ink with no mark; the brand row is the first drawn frame.
- Imagery: the web's licensed cove sits behind Explore's status bar under a Paper veil (94% to 90% behind the text block, ending where the text ends, then thinning from 90% to nothing over the first half of the photo gap; solid with a hard edge under Increase Contrast) and dissolves into Paper over the last 18% of its height. The selected vertical's landmark ("Find a stay") sits on that fading foot; the vertical tabs and the search form sit on the Paper below it, never on the photograph. The photo gap is 128 pt, closing to 44 once the text factor reaches 1.3 (`djlTextScale`), so text never runs onto the bare photo. The cove never moves. Destination thumbnails come from the web's licensed set and stay photos from the catalog. Every photo carries a 1 px inset outline (`photoOutline`); a missing photo is a Desk panel that says "Property photo unavailable". Vehicles show a labelled class placeholder drawn from the icon set.
- Icons: `TravelIcons` names every glyph (the same drawings as the web). Stroke 1.6 at rest and 2.1 when selected, because stroke-rounded has no filled variant. Tabs: Explore `Search01`, My Trips `Luggage01`, Account `User`. The route arrow between codes or times is the `ArrowRight02` glyph sized to the cap height, its stroke following the weight of the codes beside it (1.2 to 2.4), and read as "to"; never a U+2192 character (decision 107). The vertical tabs on Explore carry no glyphs.

### Colour roles

Every colour comes from `packages/design-tokens/tokens.json` (its top-level roles and its `native` block) through `generate.py` into `lib/core/travel_palette.g.dart`, and is read as `DjlColor` in `lib/ui/tokens.dart`. Translucent steps are derived from those roles in code; no screen types a hex value.

| Native role | `tokens.json` key | Job |
|---|---|---|
| ink, inkHover | `ink`, `accentHover` | Text, Ink pills (pressed: Ink Hover), the selected vertical tab's underline, the price stub, the refund tracker |
| paper | `paper` | Explore, detail, documents, cards, sheets |
| desk | `muted` | Ground of task screens, trays, skeleton blocks, "Continue your search" rows |
| stub | `native.stub` (#F7F7F5) | Money stubs, stamp rows and the selected choice row inside white documents |
| hairline, control | `border`, `controlBorder` | Seams and dividers (the search form's row seams, the line under the vertical tabs, the sign-in sheet's divider); field strokes, route dashes, the grabber |
| secondary | `secondaryText` | Captions, meta, ticket labels, unselected vertical tabs, inactive tab labels, currency codes |
| lemon, onLemon | `tint`, `onTint` | Selected or next only |
| focus | `focus` | The 2 px keyboard focus ring (Lemon instead on an Ink pill) |
| error, errorSurface, errorBorder | `error`, `errorSurface`, `errorBorder` | Declines, field and region failures |
| success, warning pairs | `native.success`, `native.successSurface`, `native.warning`, `native.warningSurface` | Tiers, status pills, notices; only the `native` block carries them in `tokens.json` |
| onInk, onInkQuiet, onInkRule | `native.onInk`, `native.onInkQuiet` (74%), `native.onInkRule` (22%) | Text, quiet text and perforations on Ink |
| inkRaised | `native.inkRaised` | The disabled Lemon action on Ink |
| photoOutline | `native.photoOutline` (8% black) | The inset outline on every photo |
| frost | Paper at 90%, in code | The floating tab capsule (iOS and Android phones), the classic iOS bar, glass circles and the iOS navigation bar (18 blur) |

The peach and rose badge pairs are not used: the app shows no ratings and no "Nonrefundable" badge, and a declined status uses the Error pair.

Contrast pairs asserted by `test/brand_theme_test.dart` (text at least 4.5:1, edges at least 3:1), with their measured ratios: Ink on Paper 19.3, on Desk 17.5, on Stub 18.0, on Hairline 15.7 and on Lemon 16.0; Secondary on Paper 6.5, on Desk 5.9, on Stub 6.0 (pinned) and on Hairline 5.3 (the disabled Ink pill); Success on its surface 5.2 and on Paper 5.9; Warning on its surface 5.4, on Paper 6.0 and on Stub 5.6; Error on its surface 5.4 and on Paper 6.1; white on Ink 19.3 and on Ink Hover 14.1; On Ink Quiet on Ink 10.7 (pinned) and on Ink Raised 8.3; at 3:1, the Lemon action's edge on Ink 16.0, Control Border on Paper 3.3 and on Stub 3.1, the Error outline and the Ink focus ring on Paper. The test still measures Ink and Secondary on the 90% frost over the cove's darkest pixel (#05110B, kept in the test, not in the palette; decisions 132 (21) and 133 (8)): 15.6 and 5.2; since R13 no frosted control sits on the cove (the landmark sits on the photo's Paper foot and the tabs below it), so that pair is a margin, not a live surface. The Explore promise is body text in Ink at 80% on the veil (about 10.7 on Paper); no test asserts that pair.

Increase Contrast (`MediaQuery.highContrastOf`): hairlines and seams step up to Control Border and Secondary text to Ink; frosted surfaces (the tab capsule, the classic bar, glass circles) become opaque Paper with a 1 px Control Border and no blur; documents and selected segments gain a Control Border; chips gain an Ink edge and status pills a 1 px border in their text colour; the Explore veil turns solid, the landmark sits on solid Paper with a hard edge, and the scroll-edge fades end opaque; an updating list dims to 80% instead of 60%.

### Type

Geist only, converted from the web's files: `Geist` (latin) with `GeistExt` (latin-ext) as its fallback, both variable. Every style pins `wght` through `FontVariation` with the nearest `FontWeight`, so Bold Text is applied by the app: it adds 150 to every weight, capped at 900. Every style sets tabular figures. The latin subset has `tnum` but no `ss01`, `cv11` or slashed zero, so references use their own tracked role. Sizes are points on iOS and sp on Android and follow the reader's text size within the caps under Large text. Sentence case everywhere.

Roles (`DjlType`; size / weight / leading / tracking):
- **display** 44 / 800 / 0.98 / -0.04em: "Explore Canada" only.
- **largeTitle** 34 / 780 / 1.04 / -0.035em: My Trips and Account; it scrolls with the page.
- **boardTitle** 26 / 790 / 1.08 / -0.035em: Explore boards and the places board on signed-out My Trips.
- **title1** 28 / 760 / 1.06 / -0.03em: results titles, detail and receipt names.
- **title2** 22 / 720 / 1.15 / -0.025em: sheet titles, the quote title, "Continue your search".
- **cardTitle** 21 / 730 / 1.12 / -0.025em: result cards and place rows.
- **section** 19 / 700 / 1.2 / -0.015em: task sections and search-form landmarks ("Find a stay", on Explore set on the cove's foot), always smaller than the money they introduce.
- **headline** 17 / 650 / 1.3 / -0.01em: iOS navigation titles and row titles. **appBarTitle** 20 / 640 / 1.2 / -0.015em: the Android top app bar title.
- **body** 16 / 400 / 1.45 (also the Explore promise, in Ink at 80%, and the sign-in lead in Secondary); **callout** 15 / 450 / 1.4 (ledger rows, timeline text); **label** 14 / 600 / 1.35 (field labels, chips); **caption** 13 / 450 / 1.35 in Secondary; **ticketLabel** 12.5 / 600 / 1.2 in Secondary (search-form row labels); **button** 15.5 / 640 / 1.15.
- Search-form values (in `TicketCell`, not a named role): 20 / 720 / 1.2, the destination 24 / 760 / 1.12 / -0.03em, an empty row's placeholder 20 / 560 in Secondary.
- **Vertical tabs** (in `VerticalTabs`): 16 / 1.2, the selected tab at 700 in Ink, the others at 600 in Secondary; each tab keeps the width of its 700 label.
- **tab** 11.5 / 560 in Secondary, selected 11.5 / 700 in Ink (iOS); on Android the same capsule sets 12 / 560 and 12 / 700.
- **reference** 15 / 600 / +0.02em: the booking reference (today the trip id, decision 101), selectable.
- Figures, all tabular: **figXL** 40 / 800 / -0.035em (the checkout final total), **figL** 30 / 770 / -0.03em (times on dated routes, detail, sheet and receipt totals), **figM** 24 / 750 / -0.025em (card totals, the stub amount, the refunded amount), **figS** 17 / 700 / -0.01em (board prices, trip stub totals), **code** 40 / 760 / -0.04em (airport and counter codes), **currency** 13 / 650 / +0.02em in Secondary (74% white on Ink) before every figure.

### Large text

The app reads the reader's text size as a factor measured at 12 pt, where Android 14's nonlinear scaling is still linear (decision 109).
- **From 130%** (factor 1.25): side-by-side layouts stack: route anchors (with the span between them on a short rule), the ticket stub's action, the price stub, ledger amounts, a notice's Retry, the receipt's "Refresh status", and a quote's thumbnail under its title.
- **From 150%** (1.45): the price stub unpins into the end of the page, as it also does with the keyboard open or in a viewport under 480 pt; money sheets (price details, cancellation quote) put their stub at the end of the scroll; picker sheets scroll their header and summary with the calendar while Done stays pinned at every size; the medium pickers (guests, driver age) open at the large detent with Done pinned in a footer clear of the home indicator (decision 132 (3)); calendar weekday heads become single letters; on results the bar holds Back alone and the search capsule becomes the list's first row (decisions 124 and 127).
- **From 175%** (1.75): a date sheet's two end fields become one summary line; the flight trip-type switch drops its glyphs; a trip's date gutter becomes a dated line above its stub.
- **At 200%**: the trip-type switch scrolls sideways and keeps the selected segment in view. Explore's vertical tabs sit 28 pt apart, then 16, then 8 when that does not fit; past that the three tabs share the row evenly and every label drops to one smaller size so the widest fits whole. The row never scrolls, splits a word or truncates, and each tab stays at least 44 pt (48 dp) wide as well as tall (R13.1). At any size, a segmented switch whose labels no longer fit side by side stacks as full-width rows at the 14 radius. At 100%, hotel dates that do not fit side by side both shrink by the same factor, never below 16 pt, rather than stack (decision 126). At AX5 a two-digit calendar day is set a little smaller so neighbouring numerals keep a third of the day's pitch between them (decision 132 (12)).
- **Caps**: titles in the display, large, board, title1 and title2 roles stop at 1.5x (`DjlType.titleScaleCap`, decisions 77 and 109), as do sign-in, create-account and saved-details sheet titles and the search-form landmark; navigation titles stop at 1.3x and then scale down to fit one line; tab labels in the floating capsule and the classic bar, the rail's labels and the wordmark stop at 1.5x (`djlTabTextScaleCap`); inline glyphs, the busy ring and line, timeline and stop dots stop at 1.5x (decisions 66 and 97), the next dot at 1.25x, the booking reference at 1.5x. The heading floor: a picker sheet's title (`PickerTitle`: the guests, passengers and driver-age titles) and the section heads of checkout and the receipt ("Booking details", "Cancellation") are never drawn smaller than the labels under them, growing past the title cap with them (decisions 132 (19) and 134 (1)). Body text, amounts, labels and actions grow to 200%. Fixed chrome keeps its size: 24 pt tab glyphs, 44 pt circles, the 48 pt identity disc.
- **No broken words** (`FitText`, `WordFit`, `KeptText`): titles, choice labels, stepper labels and board city names wrap between words. A single word wider than its line is set just small enough to fit, never below 16 pt (the body size at 100%), and a hyphenated word may break after its own hyphen (decisions 82 and 119). A route line whose codes do not fit shrinks whole rather than clip a code (decision 124). An amount's currency code and figure are two unbreakable pieces: side by side while they fit, stacked when they do not, and a figure wider than its line on its own is set just small enough to fit, never wrapped inside (`FitAmount`; the checkout Final total and the consent row included, decision 132 (2)). Units stay together ("1 passenger", "2 nights", "Jan 8 – 10", "1 h 35 min", "Feb 6, 2027", "Toronto time", every Retry-After "30 seconds"; `PhraseText`, `OneLine`, decision 132 (7)), a drawn line never starts with " · ", and a closing "(Toronto time)" moves to the next line whole; screen readers hear the exact words (decision 112). Beyond 200% the same rules hold and chips keep one line in their sideways row.
- Known gaps (decisions 117, 124 and 127, and R13): at 310% (AX5) a single word longer than its line at its capped size may still break inside the word on any screen, and the car dates sheet may keep less than 45% of its height for the months.

### Layout and spacing

- Spacing (`DjlSpace`, a 4 pt rhythm): 4, 8, 12, 16, 20, 24, 32, 44. The page gutter is 20 pt (iOS) and 20 dp (Android); documents sit 16 from the edge so their shadow ring lines up with text at 20. The search form's rows reach past the column by their own ring and padding so their words and seams sit on the 20 gutter (`TicketRows`). Spacing and motion values live in `lib/ui/tokens.dart`, the shipping source (decision 132 (29)): the `space` (4 to 64) and `motionMs` (140, 220) entries in `tokens.json` are not read by the generator and do not match what ships; aligning them is a roadmap item.
- Targets: at least 44 pt on iOS and 48 dp on Android on every interactive element, car time slots, calendar days, vertical tabs and section tabs included (decision 129); visible chips are 40 pt inside that target; steppers use 44 pt round buttons. A calendar day takes a seventh of the row, at least the platform target and at most 64; on narrow phones the date sheets narrow their side padding to 12 so seven targets fit, and below 332 pt (iOS) or 360 dp (Android) each day takes exactly a seventh, hit areas never overlapping (decisions 130 and 131).
- Width: one column centred on the page ground at every size. It is at most 640 on Explore, results, detail, pickers and the cancellation quote, and on checkout, receipts and My Trips below 840 wide (720 from 840); at most 720 on Account, saved details and Travel support; at most 560 for the price stub and the form sheets (sign in, saved details); 520 for system error cards; 420 for the floating tab capsule. Android shows the navigation rail from 600 dp; iOS keeps the bottom capsule on iPad. There are no two-pane or two-column layouts (decision 61 approved a two-pane detail from 840; it is not built, a recorded V12 gap per decisions 132 (29) and 137 (4)). iPhone allows portrait and landscape and iPad every orientation; Android is not locked.
- A page under the floating tab capsule, a floating price stub, or the receipt's docked notice gets bottom room of that object's height plus its gap and the bottom inset, so its last row and a focused field scroll clear. The capsule and the stub float above the home indicator and the Android gesture inset.

### Elevation

Shadows are Ink-tinted, layered, offset and blurred, and the first layer of each is a 1 px ring standing in for a border (`DjlShadow`). These native values replace the web strings above on the app.
- **ring** (1 px spread, Ink at 8%): chips at rest, outline pills; the next dot's ring is 16%.
- **rest** (ring at 5%, `0 1 2` at 4%, `0 10 24 -14` at 10%): documents, result cards, trip stubs, inset groups, the invitation block.
- **raised** (ring at 5%, `0 1 2` at 5%, `0 22 44 -20` at 20%): kept in `DjlShadow` and behind `DjlDocument(raised: true)`, but since R13 no surface sets it: the search form sits flat on the page.
- **float** (1 px ring at 6%, `0 12 32 -10` at 16%): the floating tab capsule on iOS and Android phones, glass circles, the results search capsule, the floating price stub, the receipt's docked notice, the iOS toast.
- **pill** (`0 6 14 -8` at 24%): under an enabled Ink pill only.
- Frost is Paper at 90% with an 18 blur, legible without the blur because Flutter does not expose Reduce Transparency.
- Content scrolling under the tab capsule (both platforms, starting 24 pt above it) or a floating price stub dissolves into the page ground (a fade from 0 through 71% to 94%; opaque under Increase Contrast). Once a root page has scrolled, its ground covers the status bar solidly and fades over the 16 pt below it, so content never sits under the status glyphs.
- Sheets sit over an Ink scrim at 32%.

### Shapes

Radii are concentric by construction, inner equals outer minus inset (`DjlRadius`): check 6, row 12, control 14, inner 20, card 24, document 28, ticket 32, priceStub 38, pill 999.
- A document or result card (28) holds its photo and money stub (20) at 8. A trip stub card (24) holds its money stub (16) at 8. An inset group (20) holds 12 rows at 8. A stacked-segment tray (18) holds 14 rows at 4. The price stub is a 76 pt capsule holding a 52 pt pill at 12; stacked, its 38 corners hold the 26 pill at 12. The tab capsule (pill) holds its sliding Lemon pill (pill) at 5.
- Fields, search-form rows (their focus and error rings), notices, tier blocks, stamp rows and snackbars use 14; "Continue your search" rows sit in a Desk panel at 20; dialogs and the Material date picker 28; sheet tops, the iOS form sheet and the price-details and cancellation sheets 32 (`ticket`).
- Every button, chip, tab, status pill and disc is a pill. The selected vertical tab's 3 pt underline has pill ends.
- The ticket's half-circle notches and dashed perforation (4 pt dashes every 8 pt) appear on the price stub only.

### Motion

Tokens (`DjlMotion`): press 160 ms, fast 150, status 200, state 220, fill 240, enter 320, exit 140, field error in 200 and out 120, stagger 50 for at most six items, route draw 600. The state curve is the web's `Cubic(.16, 1, .3, 1)`; exits use `Cubic(.4, 0, 1, 1)`. Press scale 0.96 (whole cards 0.98), rise 8 pt. Animations are implicit and interruptible.
- **Press**: controls scale to 0.96 and whole cards to 0.98 over 160 ms and return from wherever they are; this is the touch form of the Hover Lift Rule. iOS has no splash; Android keeps the Material ripple on stock rows and icon buttons.
- **Selection**: a Lemon pill slides 220 ms in the tab capsule (both platforms) and in the flight trip-type switch; on Explore the selected vertical tab's Ink underline fades across in 220 ms, and the landmark and the form crossfade in 150 ms with the outgoing one held, so no frame shows an empty form (decision 132 (20)); a chip's check scales in from 0.25 with a fade; the next dot appears the same way and moves as rows fill; the airport swap button turns half a turn in 200 ms. A counter chosen on the Cars board scrolls the page back to the form over 320 ms.
- **Lists**: a search pushes its results route at once, with the real header and chips over card-shaped skeletons that are already in the pushed page's first frame, on hotels, flights and cars alike, with one set of skeleton tokens (decisions 121 and 132 (15, 20)); their highlight sweeps 1.2 s a pass five times and then rests. On flights the route line draws from the left in 600 ms the first time a skeleton or a fare card paints after a search, once per search: never again on scroll or rebuild, and cards below the fold draw when they are built (`RouteDrawScope`, decisions 132 (14) and 133 (4)). When the answer lands, the skeletons fade out where they were over 320 ms while results and trips rise 8 pt and fade in under them over 320 ms with a 50 ms stagger for at most six items (`HandOffFade`), so no frame is empty; the rise runs on a first load only, never on refresh or re-search. A filter re-search dims the list to 60% in 150 ms under a 2 pt Ink progress line in a reserved slot with "Updating results", and nothing moves.
- **Money**: the price stub's action label crossfades in 150 ms while its pill keeps its width; while a payment or purchase is checked, a 32 by 3 pt segment glides to and fro under the centred label (700 ms a pass) in place of the ring (decision 126). Amounts never roll or count. Receipt status pills swap in 200 ms without both reaching full opacity, and a booking confirmed while the receipt is open draws its check once, left to right, in 200 ms. Refund steps fill in 240 ms only when the state changes on a visible page, and the settled pill fades in over 200 ms. While price details slide in, slide out or are dragged down, the sheet's stub is drawn at its resting place over the page's stub, so a money stub always shows (decision 132 (20)).
- **Messages**: a field message rises 4 pt and fades in over 200 ms and leaves in 120 ms; the receipt's docked notice rises 8 pt and fades in over 200 ms and drifts down and out in 140 ms; the iOS toast fades and rises in 220 ms, holds 4 s and leaves in 140 ms. A Retry-After wait on the sign-in primary drains a 6% Ink band inside the pill once a second.
- **Navigation**: the stay photo flies from its card to the detail (Hero), following the Cupertino push on iOS (about 370 ms), carrying the category pill under its foot; that copy is drawn only above the foot of its landing slot, so it never passes over the incoming title (`LandingCopyClip`, decisions 132 (20) and 133 (5)). The iOS Back circle holds one place for the whole flight on these Hero pushes only; on fare and vehicle detail it travels with the page (decision 132 (23)). iOS pushes slide with the edge swipe live; Android uses the predictive Back page transition. Modal sheets preview Android's predictive Back by shrinking toward 0.9 about their bottom edge and dropping up to 8% of their height, and spring back on cancel. A sheet that starts closing takes no more taps, so a tap right after it reaches the screen beneath (decision 132 (18)).
- The cove never moves. There is no parallax, load choreography or count-up.

**Reduced motion** (decisions 68, 104, 115 and 125). Both platforms use one reading: `MediaQuery.disableAnimations` (Android Remove animations) or the platform's `reduceMotion` accessibility feature (iOS Reduce Motion, which never sets `disableAnimations`). `DjlMotionScope` folds it in live, so a change while the app runs applies at once, and every duration read through `DjlMotion.of` becomes zero. Under it:
- presses stay still; the tab capsule pill, the trip-type pill, the vertical tabs' underline, Explore's landmark and form, the chip check, the next dot and the swap button change at once;
- an iOS push fades in place over the platform's duration with no slide, and the edge swipe still works and fades the page with the finger; an Android push or pop cuts at once;
- the stay photo never flies: on iOS it holds its place on the detail and crossfades in 150 ms; under Android Remove animations card to detail is a cut;
- iOS sheets keep the platform's slide; Android sheets preview predictive Back by dropping only, with no scale, and settle at once (decision 136 (9), a fade on iOS and a cut on Android in both directions, is not built; it is a V12 follow-up);
- first loads fade with no rise and no stagger (320 ms; 150 ms on car results); skeletons are still, the busy ring is a still three-quarter ring, the busy line a still three-quarter segment, the progress line a still bar, the route line is already drawn and the re-search dim applies at once; the skeletons' hand-off is not read through `DjlMotion.of`, so it stays a 320 ms fade (opacity only) under iOS Reduce Motion, and Flutter's own shortening of animations makes it near-instant under Android Remove animations;
- field messages and the docked notice appear and leave at once; the toast fades without rising; the confirmed pill only crossfades; refund fills and the settled pill are already there; the sign-in drain steps once a second without easing; the one-way drop-off cell on the cars form crossfades in 150 ms under iOS Reduce Motion and cuts under Android Remove animations (decision 132 (24)); size changes jump (`SizeMotion`).

### Haptics

Flutter's `HapticFeedback` only, with no platform channel (decision 61). A haptic always comes with a visible and announced change, never instead of one, and reduced motion does not change it.
- **Selection click**: section changes (the capsule, the classic bar and the rail), Explore's vertical tabs, the flight trip-type switch, filter chips and the car class rail, choice rows and stacked segments, steppers, the airport swap, calendar days and time slots.
- **Light impact**: opening price details from the stub; a pull to refresh on My Trips and the trip receipt.
- **Medium impact** (success): a payment completes; a cancellation is confirmed.
- **Heavy impact** (warning): a quote expires in place at checkout or in the cancellation quote; Pay is refused because the quote expired or was repriced (decision 129); a payment is declined.

### Components

`lib/ui`, exported by `lib/ui/ui.dart`, with component sheets in `test/goldens/components`. Stock Material widgets that tests find by type (FilledButton, OutlinedButton, TextButton, FilterChip, Switch, NavigationRail, TextField) are themed into the world in `lib/ui/theme.dart`, never replaced. (The Material `NavigationBar` theme is still defined there, but since R13 no screen builds a `NavigationBar`.)
- **Pressable / PressScale**: one semantics button with the press scale, a 2 px Ink keyboard focus ring and the platform's minimum target. States: rest, pressed, disabled.
- **DjlPill** (ink, outline, lemon): 48 pt, or 52 pt (`large`) as the primary of a search form, a stub, a sheet or the sign-in sheet; `expand` sets it at the full width. States: rest, pressed (Ink Hover; a 6% Ink wash on the outline pill; an 8% Ink wash on Lemon), busy (a `BusyRing` takes the glyph's slot, the colours stay and the width never changes; the price stub's glyphless pill shows the `BusyLine` under its label instead, with a 3 pt gap that grows with the text and its margins grown to keep the gap, the line and the gap again, so that pill is taller above 100%; decisions 132 (16) and 133 (6)), disabled (Ink steps down to a Hairline capsule with Secondary text; Lemon on Ink steps down to Ink Raised with quiet text). Keyboard focus is a 2 px Lemon edge on an Ink pill and Ink elsewhere. Labels wrap rather than truncate, keep their units together, and keep the height of every label they may take in place (`reserveLabels`). The Lemon tone sits only on Ink (the price stub). The unused quiet tone was removed (decision 132 (21)).
- **TextAction**: 15 / 600 with a hairline underline and a 44 pt target. **FrostedCircle**: the 44 pt iOS glass circle for back, close and refresh.
- **Shell** (`lib/ui/shell`): DjlTabBar (the floating capsule, or the classic bar before iOS 26), DjlNavigationRail, DjlNavBar, DjlGrabber, BrandRow (the horizon mark and "DJL Travel", with a "Local demo" capsule in development builds only, wrapping under the wordmark at 200%), ScrollEdgeFade, StatusBarEdge, task sheets and the form sheet route. See Platform chrome.
- **VerticalTabs** (Explore C): Hotels · Flights · Cars as a text tab row under the landmark, no glyphs; the selected tab in Ink at 700 over a 3 pt Ink underline with pill ends, the others in Secondary at 600, one hairline under the whole row. Each tab keeps the width of its selected label, so nothing shifts as the selection moves; each is a button with its selected state, the focus ring and at least the platform target. Each vertical keeps its own search.
- **VerticalSwitch**: a segmented switch with a sliding Lemon pill. Since R13 it ships only as the flight form's One way · Round trip on a Desk tray (`frosted: false`); its frosted variant is unused. From 175% it drops its glyphs, at 200% it scrolls sideways, and when its labels cannot sit side by side it becomes stacked segments.
- **SearchTicket / TicketRows / TicketSeam / TicketCell / NextDot / SearchStub** (Explore C, "the form is the page"): the search form has no card. It opens with its landmark ("Find a stay", "Find a flight", "Rent a car") in section type unless its host sets the landmark above it (`TicketLandmarkAbove`: Explore, on the cove's foot); then full-width rows on the page, each a small label (ticketLabel, with an optional 16 pt glyph) over a large value, split by hairline seams that run gutter to gutter (`TicketSeam`, 6 pt above and below, 12 pt from a row's words); then the party (or driver age) row and a closing seam; then one full-width 52 pt Ink action 16 pt under it, with the Retry-After wait under the action. Each row is one button read as "label · value". Row states: filled; empty, with its placeholder in Secondary and the 9 pt Lemon next dot (a 1 px Ink ring at 16%) in the margin before the next unanswered label, centred on its first line and never over a glyph; invalid (an Error label and a 1.5 Error ring with a 3 pt Error 14% halo on Paper, plus one Error Surface line under the form, and Search is never disabled for it); locked while a search runs. The form's error line and the rules under a car rental's ends (`TicketAlert`, shown by Done or Search) are announced (a polite live region, plus an announcement on iOS) and, once grown in, scrolled clear of the floating tab capsule; other per-field messages keep their `FieldError` and take focus on Search (decisions 132 (10, 11) and 133 (7)). On results, the search stub is a Paper capsule with an edit glyph and the float shadow that reopens the same form, prefilled, in a large task sheet, where the form shows its own landmark at its head. Every search field's clear control reads "Clear search".
- **Pickers**: RangeCalendar (day targets as under Layout; Ink discs for start and end, the Lemon band between, today ringed, unavailable days struck; no prices), SlotRail (30-minute slots, the selected one Lemon, outside opening hours struck), RangeSummaryLine (from 175%), and sheet bodies whose Done stays pinned and carries the selection and any rule in its spoken label. A picker commits only through Done; Close, a swipe down, the scrim and system Back discard the draft, and ticket rows bind only to committed values (decisions 129 and 132 (4)). The guests and driver-age pickers share one scaffold, Done pinned in a footer clear of the home indicator. A dates sheet never draws a cut row of the calendar under its pinned or floating header: a row the header's edge crosses is left out whole and the band is Paper (`WholeRows`, `OpaqueEdge`, decisions 132 (9) and 134 (1)). A rule a day tap causes grows in as a field message above Done (`AnimatedFieldMessage`); an unset hotel check-out end field reads "–" (spoken "not chosen"), and the flight sheet's unset return reads "Add return".
- **BrandField**: the label above (14 / 600), a 52 pt field with a 14 radius and a Control Border stroke, the helper below. Focused: an Ink 1.5 stroke with a 4 pt ring at Ink 10%. Error: an Error 1.5 stroke with a 4 pt ring at Error 14%, an Error label, and the message in place of the helper. Read-only: 60%. No field has a floating label.
- **ConsentRow** (the whole row toggles; the amount bold and tabular; the box aligns with the label's first line), **ChoiceGroup** (an iOS trailing Ink disc with a white check, an Android Ink radio, the selected row on the Stub tone), **DjlStepper** (one adjustable node), **StackedSegments**. (`SegmentSwitch`, the old sign-in mode switch, is still defined in `features/account/presentation/widgets/account_controls.dart` but no screen builds it since R13.)
- **DjlChip / ChipRow**: off on Paper with a hairline ring, on in Lemon with a check whose slot is reserved so the width never changes; held during a re-search. Keyboard focus shows only while the platform shows focus highlights (keyboard, switch access); focus a touch on Retry gives back leaves no ring (decision 132 (17)). In focus, a selected chip keeps its Lemon fill, its Ink label and its check, with the 2 pt Ink focus ring drawn as the chip's edge around the fill; an off chip in focus takes the Desk focus fill under the same ring. The chip's own Material focus highlight is switched off (focus colour transparent), so a chip turned on under focus by Enter, Space or a keyboard Retry never paints a solid Ink pill (RB-01, decisions 134 (1) FAB-3, 136 (6) and 138 (2); `test/features/rb01_chip_focus_test.dart`). One sideways row at a fixed height, toggles first, then sort, Filters last, with the first chip on the gutter and a 24 pt trailing fade; car results keep the class rail ("Any class" first) above it. A keyboard Retry that gives focus back to a filter chip also brings the chip fully into view (`focusChipInView`): its row, then the page, move only as far as they must, at once under reduced motion (FAB-R13-1, release-blocking under decision 133, fixed in R13.1).
- **Amount**: one `Text.rich` whose text is exactly "USD 486.00", a small currency code then the figure, with en-CA digit grouping ("USD 1,754.00") on every surface and in every spoken label (decision 125); the code and the figure are unbreakable pieces that stack rather than truncate or wrap, and scale down only when the figure alone is wider than its line (`FitAmount`, decision 132 (2)).
- **StatusPill** (success, warning, error, neutral, ink): a dot or glyph and the word. **TierLine / TierBlock**: the server's exact sentence with a glyph (a check for free; coins for fee, late and ended; a cancel circle for none) in the tier's tone, the block on its surface. No side bars.
- **Ledger**: Hairline (the seam), DoubleRule, LedgerRow (amounts right-aligned against their label; text values sit under their label; an optional tone for the amber "Due at property" line), LedgerTotal (label and caption on the left, the figL amount on the right, dropping under the label at large text).
- **Documents**: DjlDocument (white, rest shadow, 28), DjlStub (the Stub tone, 20 at 8), PhotoFrame (loaded, missing), PhotoHero, DocumentTitle, StampRow (a label over a static tabular value such as "Quote expires"), SectionHead (19 / 700 header; on checkout and the receipt it grows with its section's labels past the title cap, so it is never smaller than them, decisions 132 (19) and 134 (1)), StatusCard, the layout keepers (`HoldRoom`, `ReserveRoom`, `FitRow`) that reserve a later state's room so a deadline passing or a status changing moves nothing (`HoldRoom` re-measures when the text scale changes), and `KeepBelowInPlace`, which keeps Explore's boards where the traveler left them when "Continue your search" gains a row while results cover Explore (decision 132 (20)).
- **Result cards**: StayStubCard (a 2:1 photo, the face, the tier line, the money stub; rest, pressed, ended tier, missing photo) and FareStubCard (one or two legs, one amber dot per stop on the route line, no tier line; a stacked leg keeps a short route rule with its dots; durations and dates kept whole; on results each leg's line draws in once per search); car results draw their own card in `features/cars`. Each card is one button read as one sentence.
- **Route**: RouteLine (dashes drop under 110 pt unless a layout sets its own minimum, so the Flights form keeps its dashes for every route at 100%, decision 132 (13); a line with a `drawKey` draws in only on its first paint in its `RouteDrawScope`), RouteTag (the span capsule, units kept together, never clipping its line; on the hotel form it sits between Check-in and Check-out; muted on a cancelled booking), PlaneDisc (Lemon), DatedRoute (struck when cancelled), RouteText.
- **PriceStub / PriceDetailsSheet**: see the price stub rule below. **QuoteDocument**: requesting, quoted, repriced, expired, pending, conflict and unavailable; the face always stays.
- **The ledger of trips**: DateGutter (month, the day at 25 / 780, weekday; the next trip's day on a Lemon disc), TripStubCard (a 24 card holding a 16 money stub; next, upcoming, past, and cancelled with struck anchors in Secondary), RefundTracker (the receipt's only Ink surface: from the server's state only, its first step reads "Cancellation requested" as the current step while the booking is `cancellation_pending` and "Booking cancelled" once it is cancelled, then "Refund pending" and "Refund settled"; the current step Lemon, settled shown with a Lemon check and a Success pill in a reserved row; from cancellation a "Refunded" row reads the server's amount, USD 0.00 until it settles, so only the digits change; the tracker keeps its reserved height from Confirm; a confirmed booking with a staff refund or a recovery_required booking with a compensation refund shows no tracker, decisions 134 (1) FAM-1 and 135 (4)), CancellationTimeline (dated steps on a hairline rail; the tier in force a Lemon dot with an Ink ring). The receipt itself is composed in `features/trips` (ReceiptStatus and its row, two progress rows, the "Updated" line, the reference with Copy, booking details, the payment and the binding total) on one header structure that never moves between pending, confirmed, failed and cancelled (decision 120); there is no `ReceiptDocument` component (removed by decision 129).
- **Notices and states**: InlineNotice (error, warning, neutral; Retry inside on the trailing side, moving under the sentence from 130% or when the sentence would keep less than 60%), NoticeRetry (40% while a Retry-After wait runs), WaitLine ("Retry paused", its figure and unit kept together, keeping the room of its starting count and every count it will pass through, so the notice, stub or sheet it sits in never changes height on a tick; drawn through `RetryWait`; decision 132 (6)), DockedNotice (a page-level notice docked at the bottom over the scrolling page, 12 pt above the safe inset, float shadow, at most 40% of the screen; the receipt's failed status refresh, decision 127), Skeleton (shaped like the final card), the iOS toast and Android SnackBar for transient success only, UnsupportedKindNotice, UnavailableState, InvitationBlock (a white 24 card at rest: the lead, an Ink "Sign in" pill keyed `sign-in-open` and a "Create account" text action), InsetGroup and InsetRow, IdentityRow (a 48 pt Ink disc).
- **Boards** (`features/home/presentation/widgets/explore_boards.dart`): BoardHead (the board title and its basis line), StaysRail, PlacesBoard, FaresBoard, CountersBoard, BoardsLoading (row skeletons) and BoardsUnavailable (the Warning notice). PlacesBoard ships on Explore and, signed out, on My Trips.

### Screens the R13 round changed

- **Explore** (`features/home/presentation/pages/explore_page.dart`): the cove and its veil behind the brand row, "Explore Canada" and the promise; the selected vertical's landmark on the photo's Paper foot (a header; the hotel landmark also names the route); just under it the VerticalTabs; 8 pt under them the selected vertical's form on Paper, no card, at most 640 wide on the 20 gutter. At 100% on the reference phones every vertical's full-width action rests above the floating tab capsule on the first screen: the photo gap above the landmark shrinks from 128 toward 44 (24 at least) for the taller Flights and Cars forms, and on an iPhone choosing Flights or Cars also scrolls the page (no further than "Explore Canada" reaching the status bar), instantly under reduced motion; choosing Hotels again scrolls back (R13.1, F-R13-01). The landmark and the form crossfade together when the vertical changes; only the selected ones are in the focus and semantics trees. Under the form, built only from live data: the boards-unavailable notice, "Continue your search" (title2 over Desk rows split by Paper hairlines in a 20 panel; the selected vertical's recent searches, each restoring the whole search and each removable; hidden when there are none), then the vertical's boards ("Stays worth the trip" and "Coast to coast, and beyond"; "Fly from Canada"; "Pick up a car where you land"), 44 pt apart.
- **My Trips, signed out** (`features/trips/presentation/pages/trips_page.dart`): the large title, then the invitation block 16 from the edges, then, 44 under it, Explore's "Coast to coast, and beyond" exactly as Explore sets it (title, basis line and rows, from the same sample search, shared with Explore through the shell): row skeletons while it loads ("Loading places", its blocks one step darker than Explore's so they read on the Desk), nothing when it failed, found no places or its dates have passed. A place row shows Explore, back on its first screen, and opens that city's hotel results as Explore's own row does.
- **Sign in** (`features/account/presentation/pages/sign_in_page.dart`, in `FormSheet`): one scrolling column with nothing pinned: Close, the title ("Sign in" / "Create your account"), the lead in Secondary, Email, Password (the create-mode helper as its hint, then the length meter) with its visibility button, the form error as an InlineNotice, the full-width 52 pt Ink primary ("Sign in with email" / "Create account") right under the fields with its progress inside and the Retry-After countdown under it, a hairline 24 pt below, then a full-width outline pill for the other mode ("Create account" in sign-in mode, "Sign in" in create mode). With the keyboard up the column scrolls to the primary. The synthetic travelers come last in a dashed slot ("or use a test traveler", "Sign in as Traveler A", "Test profiles with sample trips. No password needed."), only in sign-in mode and only when `showDemoProfiles` is true, which release builds never set. Switching modes moves no focus: a keyboard focus stays on the outline pill, which then names the other mode. There is no Sign in / Create account toggle.

### Rules as the app applies them

- **The One Lemon Rule.** Lemon marks the selected section (the sliding pill in the floating capsule on both platforms or in the classic iOS bar, the indicator on Android's rail), the selected trip type, selected filter chips and car class, the chosen row once a segmented switch stacks, the next dot, the date-range band, the selected time slot, the tier in force on a timeline, the current refund step, the next trip's date disc, the plane disc, text selection, the sun of the horizon mark and the action on the price stub. It is never text and never the fill behind a status word, and Ink always sits on it. Explore's selected vertical is drawn without Lemon: Ink at 700 over an Ink underline. A selected chip in keyboard focus stays Lemon; its focus is the ring, never a change of fill.
- **The Black Action Rule.** The primary on Paper or the Desk is an Ink pill with the pill shadow; secondary actions are outline pills (the sign-in sheet's other-mode pill among them); on the Ink price stub the primary flips to a Lemon pill. Destructive confirmations use the platform's own controls, with the action in Error.
- **The Money Signal Rule.** A price is Ink (white on Ink), with one accepted exception (decision 132 (28)): the "Due at property" ledger line, label and amount, is Warning. Tones otherwise speak only about terms and status. Success: the free tier, confirmed, paid (the receipt's payment value, turning neutral once refunded), refund settled. Warning: fee, late and ended tiers, pending, cancellation pending, amounts due at the property, next-day arrivals, stop dots, the offline, boards-unavailable and refresh-failure notices. Error: declined, field and region failures. Everything else is neutral. A tier is always the server's exact sentence with its glyph.
- **The price stub** (the Ticket Card's geometry, on one object only). One Ink stub carries the money from offer detail through checkout: the facts (the amount, or on checkout what is bought, with a caption) and one Lemon action, split by a notched perforation. It sits side by side when the whole amount and the whole action fit (a vertical perforation, notches top and bottom), and otherwise, and from 130% text, stacks (a horizontal perforation, notches left and right, the action at full width). On checkout its pill is sized to the current phase's labels alone ("Pay USD …" and "Checking payment", or "Retry same purchase" and "Checking purchase"), so the seam never moves within a phase, and the title takes up to two lines before an ellipsis; it stacks when fewer than 10 drawn characters of the title would show. It floats with the float shadow over a fade into the page, and sits in the page from 150% text, with the keyboard open or in a viewport under 480 pt. A Retry-After wait sits under a side-by-side capsule in Secondary, or under a stacked stub's action in quiet white, and never changes the layout. Its facts are one button that opens price details, with a chevron pointing up while the sheet is closed and down while it is open; the sheet ends with the stub as its foot, at the page stub's position.
- **The Raised Means Actionable Rule.** Since R13 nothing on the app is raised: the search form is the page, flat on Paper, and is marked as the action by its full-width Ink button. Floating chrome uses float; everything else rests.
- **The Live Numbers Rule.** Explore's boards come from the web's fixed sample searches on the existing hotel and flight endpoints (`HomeSamples`), one vertical at a time: Hotels shows "Stays worth the trip" (stay totals, "total, taxes included") then "Coast to coast, and beyond"; Flights shows "Fly from Canada" (loading reads "Loading fares"); Cars shows "Pick up a car where you land", counted from the counters it lists. Signed-out My Trips shows the same "Coast to coast, and beyond" from the same load. Each names its dates and party in the web's own lines and counts only what it lists. A board hides when its search fails (one Warning notice on Explore says live prices are unavailable and search still works), when it finds nothing, or when its sample dates have passed on the app's clock. "Continue your search" lists only the selected vertical's recent searches on this device and hides when there are none.
- **The Tabular Money and Sentence Case Rules** apply as written.

### Platform chrome

The section bar shows on the three roots and on results, and hides from offer detail onward (detail, checkout, receipts and every sheet). Sections are Explore, My Trips and Account, the same signed in and signed out.

| | iOS | Android |
|---|---|---|
| Section bar | iOS 26 and later (and iPad): one floating translucent capsule, centred, only as wide as its three labelled tabs need: each tab is the widest label (drawn at the selected weight, with Bold Text) plus 20 either side, so the three are equal and the capsule keeps its width as the selection moves; at least 62 pt tall with a 5 pt inset, at most 420 wide and never closer than 22 to the sides (the padding gives way first, a label is never cut); frost, the float shadow, a Lemon pill sliding behind the selected section. Its gap above the foot is the home-indicator inset less 10, kept between 10 and 40. Before iOS 26: the full-width translucent bar (frost, a hairline above, at least 56 pt over the home indicator) with a Lemon capsule behind the selected section. | Phones (under 600 dp): the same floating capsule. Over the gesture handle (a bottom inset of 32 dp or less) it rests on the inset's top edge, at least 10 above the foot; over the 3-button (or 2-button) bar it clears that bar by 10. Labels 12 / 560 and 12 / 700. Android lays the shell's first frame out at zero width before it reports the window; the tab width is clamped at zero so that frame never throws and the capsule takes its real size and gap when the window arrives (R13, `test/ui/shell_capsule_test.dart`). From 600 dp: the Material navigation rail (88 dp, labels always shown, Paper with a hairline toward the content, the Lemon indicator). |
| Under the bar | The scaffold extends its body under the capsule; content fades into the page ground over the 24 pt above it, and each page pads its end by the bar's height. | The same. |
| Pushed page bar | 56 pt on the page ground: a 44 pt glass back circle, the title centred in 17 / 650. Over a photo the bar is clear and the title fades in once the photo scrolls away. | 64 dp: the Material back arrow (`ArrowLeft02`) and a left-aligned title in 20 / 640. Over a photo the arrow sits on a frosted disc and the title fades in the same way. |
| Tab roots | Large titles; My Trips refreshes from a glass circle beside its title. Tapping the status bar scrolls the visible page to the top, a results page pushed over Explore included. | The large title under a top action row; My Trips refreshes from a 48 dp icon button in that row, and its title is read from the top bar. |
| Task sheets: dates, guests, passengers, driver age, sort, filters, the search form over results, price details, the cancellation quote | A modal bottom sheet on the root navigator over the 32% scrim, with a 32 radius top and a 36 by 5 grabber, either large (94% of the screen) or sized to its content. | The same sheet, with the predictive Back preview. |
| Form sheets: sign in and create account, the saved-details editor, the destination, airport and counter pickers | A large-detent Cupertino sheet (the screen beneath steps back) with a grabber, at most 560 wide; forms close with a 44 pt glass circle, pickers with a "Cancel" text action. | A full-screen dialog with a 48 dp Close glyph at the start and predictive Back. |
| Destructive confirmation (Sign out, Remove saved details) | An action sheet with the action in Error. | A Material dialog with Cancel and the action in Error. |
| Transient success | An Ink capsule toast above the tab bar for 4 s. | A floating Ink SnackBar (Lemon action text) for 4 s. |
| Back | The edge swipe, always live except while a payment or cancellation is in flight. | Predictive Back on every route and sheet (`enableOnBackInvokedCallback`), held the same way; system Back at a root tab moves the app to the background without finishing it, so reopening returns to the same tab and state (decision 122). |
| Press | Scale only, no splash. | Scale; stock rows and icon buttons keep the ripple. |
| Reduced motion | A push fades in place; sheets keep the platform slide. | A push cuts; card to detail cuts; sheets drop without scale on predictive Back. |

### Do and don't on native
- **Do** keep the platform's own controls (navigation stack, sheets, switches, steppers, inset grouped lists, the rail) and let the world enter through type, palette, density and the four marks. The floating section capsule is the app's own drawing of the iOS 26 bar, used on Android phones too (decision 138).
- **Do** keep every parity-tested sentence, format, semantics label, ValueKey and test hook when restyling; theme the stock widget rather than replace it. The behaviour contracts are listed in `docs/design/mobile.md`.
- **Do** take every colour from `tokens.json` through the generator and derive translucent steps from its roles in code.
- **Do** read reduced motion only through `DjlMotion.reduced` and `DjlMotion.of`, and use `SizeMotion` rather than `AnimatedSize` for size changes.
- **Do** grow inline glyphs with the text up to 1.5x and keep fixed chrome fixed.
- **Do** reserve the room of a later state (`HoldRoom`, `ReserveRoom`, `reserveLabels`) so money screens never move under the reader.
- **Do** guard every width computed from a layout against a zero-width first frame on Android.
- **Do** mask the booking reference in every golden and capture.
- **Don't** ship stock Material fields with floating labels, a default navigation bar, right-aligned key and value tables or a centred spinner over content.
- **Don't** put the search form back in a card or raise it; it is the page.
- **Don't** add barcodes, QR codes, ruled paper or notches beyond the price stub.
- **Don't** show ratings, reviews, maps, counts or refund dates the contract does not provide.
- **Don't** set text or a price in Lemon, or put Lemon behind a status word; don't let a focus state replace a selected fill.
- **Don't** break a word inside itself at any text size up to 200%.
