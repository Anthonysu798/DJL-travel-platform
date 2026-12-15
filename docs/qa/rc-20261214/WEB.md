# Web acceptance notes

## Reading text over photography

On Dec 15 at 00:14–00:19 Toronto, the local integrated-3 build `mock-4dd930dd69368739` was running Chromium against the isolated traveler and staff sites. The general accessibility suite examined 68 page states and 28 interaction probes. There were no automatic failures, baselined violations or pages skipped. Axe marked 53 contrast groups containing 703 elements for manual review. That result alone did not establish legibility.

A second pass compared the original pixels with a render in which only the text paint was transparent. Measurements used the actual rendered backing under the glyphs and the declared foreground, with transparency applied before calculating the contrast ratio. Captures used for measurement stayed in memory. Controls hidden by other panels in an entire-page capture were rechecked with their own section visible. The first focused review of 92 title and caption readings found 17 below the target. The narrow flight promotion and the account creation caption lost contrast over bright parts of their photos.

On the integrated-4 build `mock-efcdedee1afaa323` from 00:23–00:27 Toronto, the corrected shading followed the copy. The search panel also allowed longer captions to grow. The [measurement summary](photo-contrast.json) covers 708 readings, all passing. Minimum observed contrast was 5.934 to 1 for normal text and 4.140 to 1 for large text. No tested caption crossed the panel boundary or search controls.

- The guest pages covered stays, flights, cars, three result headers, two detail captions, registration, sign-in and the flight promotion. Each ran in English, French, Spanish and both Chinese scripts at 320, 375, 390, 768, 1024 and 1440 CSS pixels. Additional English checks scrolled each of the twelve destination cards into view at 390 and 1440.
- Inactive calendar inputs are transparent by design. Their sibling spans render the actual dates and hints. The staff lookup becomes an icon at compact widths. The outlined vehicle class is decorative and its text is also in the vehicle header. Sampled visible staff text had a minimum measured ratio of 4.884 to 1. This was a targeted review. It does not constitute formal accessibility certification.
- Twelve running-product captures were inspected at 00:37. They revealed an untranslated rental heading and planning date, recorded as RC-W09. A missing property image in the hotel test data correctly shows a fallback. Do not substitute a picture of another property.

| Stage | Running product evidence |
| --- | --- |
| Search | [Traditional Chinese, 320 px](../screenshots/mobile_web/RC-20261214/contrast/flights.png) · [Cars, 390 px](../screenshots/mobile_web/RC-20261214/contrast/car-results.png) · [Stays, 1440 px](../screenshots/desktop_web/RC-20261214/contrast/large.png) |
| Guest access | [Spanish account creation](../screenshots/mobile_web/RC-20261214/contrast/create.png) · [Desktop account creation](../screenshots/desktop_web/RC-20261214/contrast/account.png) |
| Price and conditions | [Hotel detail](../screenshots/mobile_web/RC-20261214/contrast/hotel-detail.png) · [Flight detail](../screenshots/mobile_web/RC-20261214/contrast/flight-detail.png) · [Car detail](../screenshots/mobile_web/RC-20261214/contrast/car-detail.png) |
| Home | [Mobile flight caption](../screenshots/mobile_web/RC-20261214/contrast/flight-captions.png) |

To repeat, install the locked `tests/browser` dependencies. With discovery enabled on an isolated built mock stack, set the matching local web and API ports and run `node tests/browser/photo-contrast.mjs --full`. There are no remote translation calls. This test waits for the local fonts and images. It fails if required titles or content are absent. Repeat the normal accessibility, navigation and language checks separately.

## Local boundaries

Only the colleague-facing internal mock build is under consideration. Unsupported actions remain hidden. Unconnected support, unverified external providers, production identity and independent audits are covered in [the handoff register](BOUNDARIES.md). Web language work corrects booking meaning. Original inventory names may retain supplier wording. Each translation still needs a native speaker's review for any public launch.

On Dec 15 at 01:13–01:16 Toronto the repeat on `mock-710466d979c1c6ea` after correcting rental terms and dates returned 708/708, including all 30 language and viewport combinations. Minimum readings were 5.934 to 1 for normal text and 4.152 to 1 for large text. The [updated measurement log](photo-contrast.json) includes both passes.

## Follow-up for all 53 incomplete contrast results

On Dec 15, 04:20–04:26 EST, Chromium run `contrast-all-14c` on `mock-87b51305f6435586` scanned the traveler and staff sites at 390 and 1440 px. All 68 states loaded and 28 keyboard, layout, focus and text-spacing probes passed, including 320 px text spacing. The accessibility scanner returned zero automatic violations, zero accepted exceptions and 53 page/viewport results requiring a contrast decision.

[All 703 individual measurements](browser-contrast.json) matched the original count. The supplement uses visible text rectangles and the background pixels at those rectangles with text removed before capture. It checks alpha and computed foreground color. It emits numbers and generic element types without account details, DOM text, source selectors or saved page pixels. Review included a visual check of the compact destination rail, hotel caption, itinerary arrival time, car heading and both date states. The earlier pass had compared some captions against the sticky price bar. Centering those elements and respecting the bar's bounds corrected the measurement.

| Measurement | Count | Lowest ratio | Target |
| --- | ---: | ---: | ---: |
| Normal text | 589 | 4.913 to 1 | 4.5 to 1 |
| Large text and the compact icon | 114 | 3.413 to 1 | 3 to 1 |

663 were ordinary text runs, 24 were formatted date labels and hints painted over native input fields, 15 were the named search glyph on a compact staff navigation link and one was the outlined vehicle class. All 1,409,803 sampled points met the assigned thresholds with no unmatched or partially visible target. The base scanner still reports these as incomplete. This supplemental check is specific to the tested English fixtures and pixel positions. The separate photo assessment above covers five languages. No claim of full screen-reader or accessibility certification.


## Five-language cancellation decision

**RC-W15, W16.** On Dec 15, 05:42–05:48 EST, integration 29, web `1a7654caa2609cd5`, API `821df46ac88e924e`. The new [loopback test](../../../tests/browser/cancellation-language.mjs) created a disposable traveler, explicitly accepted an overnight flight and reviewed the same booked fare in all five locales. One unaccelerated five-minute run removed the old confirmation on expiry. After another request the customer could confirm at the original USD 75.00 fee. One cancelled supplier order, one USD 454.50 capture and one USD 379.50 refund to the original method matched the database. The first screenshot pass was excluded because of the overlaid account header.

The next keyboard test found that Review and the expiry transition both lost focus. The new heading receives focus before either decision. A reader who has moved elsewhere keeps focus there. Two failing component checks led to 88 passes and clean type checking. The large and small running-site renders below are the quote region alone. The title is visibly clear of the fixed navigation, the two actions are at least 44 pixels high, and the amounts are compared with the server response and locale formatting.

| Integrated browser build | Locale and viewport | Observed |
| --- | --- | --- |
| `mock-0b49692ac9cad71b` | [English, 1280](../screenshots/desktop_web/RC-20261214/locale/en-1280-estimate.png) | Focus at the terms heading. Tab through both actions and Keep returns to Review. |
| Same | [Simplified Chinese, 360](../screenshots/mobile_web/RC-20261214/locale/zh-Hans-360-estimate.png) and [Traditional Chinese, 390](../screenshots/mobile_web/RC-20261214/locale/zh-Hant-390-estimate.png) | Both controls remain on one line. Full fee, refund and times visible. |
| Same | [Spanish, 320 × 568](../screenshots/mobile_web/RC-20261214/locale/es-320-estimate.png) | Controls wrap without horizontal overflow. Header stays above the decision title. |
| Same | [French, 375](../screenshots/mobile_web/RC-20261214/locale/fr-375-estimate.png) | Fee and refund use decimal commas. Policy cutoff and quote expiry are both visible. |

At 05:51:00 EST, the 375 px French page held an open estimate with focus at the heading. At 05:56:01, with no clock manipulation or reload, [expiry returned keyboard focus to Review](../screenshots/mobile_web/RC-20261214/locale/fr-375-expired.png). No cancellation request had been sent. A new estimate had a different identifier. After one explicit confirmation the [settled amount](../screenshots/mobile_web/RC-20261214/locale/fr-375-settled.png) was USD 379.50. The ledger query matched the one booking and its cancelled supplier record, the original captured USD 454.50 and exactly one settled USD 379.50 refund to the original method. No uncaught page errors. The test stores only the decision and amount panels, with account controls masked if present.

## Delayed hotel inventory

**RC-Q16, Dec 15 05:52–05:58 EST.** Synthetic accounts only. The first isolated Next.js development copy could not import the shared session guard. The corrected [fixture launcher](../../../tests/reviewer/run-browser-loading.py) includes this dependency. A first pass found the loading status in the accessibility tree, but review of the narrow screenshot showed that the blank filter placeholder appeared first. An [in-viewport assertion](../../../tests/reviewer/browser-loading.mjs) failed at 390 × 850. Hid the decorative placeholder when the layout becomes a single column. No active filters or search fields were removed.

On `mock-4f48d657ac173bab` the 4-second mock provider delay now shows the status [under the search form at 390](../screenshots/mobile_web/RC-20261214/inventory/hotel-delay-390.png) and [beside the pending filter column at 1440](../screenshots/desktop_web/RC-20261214/inventory/hotel-delay-1440.png). Both pages then showed a stay count. The temporary development servers and disposable PostgreSQL stopped.

## Offline help with large text

**RC-W17, Dec 15 06:07 EST.** With [all six topics](../../../packages/i18n/booking-help.json) loaded on a guest Chromium page, disconnect the browser, increase text to 200% and set a 320 × 568 viewport. Expand each topic with Enter and collapse it with Space. Check a complete localized body, at least 44 px of button height, no horizontal overflow and no mutation requests. In the original run the French cancellation, refund and airline check-in answers exceeded the available width by 25, 42 and 41 px. The three issues were reproducible and reopened the support gate. The test covers disconnection after opening the page. It does not assume a cold browser can reach an offline web server.

**Dec 15, 06:16 EST.** Source `mock-f94e760a9ff79a32`. The revised help panel uses the full width for the answer and keeps the disclosure glyph clear of the edge when it rotates. The answer container and the whole document fit. The [expanded offline language check](../../../tests/browser/traveler-language.mjs) passed 30 of 30 answers. No write requests during expansion, no form or unverified telephone or email action. The language chooser worked after repeated viewport changes, including the small menu, and its first activation waited for its handlers. Screens capture the visible portion of the scrollable answer at 200% text in [French](../screenshots/mobile_web/RC-20261214/help/fr-offline-large.png), [Spanish](../screenshots/mobile_web/RC-20261214/help/es-offline-large.png), [Simplified Chinese](../screenshots/mobile_web/RC-20261214/help/zh-Hans-offline-large.png), [Traditional Chinese](../screenshots/mobile_web/RC-20261214/help/zh-Hant-offline-large.png) and [English](../screenshots/mobile_web/RC-20261214/help/en-offline-large.png).

## Contrast on the packaged demonstration

**07:17–07:20 EST, Dec 15.** The [recorded results](photo-contrast-1215038.json) use the verified 1215038 archive, build `mock-ca4043b7655eaa9e`. Guest pages used the package's built sites. Chromium checked the pixels behind the text in English, French, Spanish and both Chinese scripts across 320, 375, 390, 768, 1024 and 1440 px. In the group with a 3.0 threshold, the lowest observed ratio across 354 measurements was 4.14. In the group with a 4.5 threshold, the lowest among 354 measurements was 5.934. No measured item was clipped. This covers the specified photography and captions, not every page or assistive device. The six support answers and language picker also passed the separate offline and keyboard journey on this packaged site.

## Integrated contrast repeat

**Dec 15 07:21–07:29 EST, `mock-8d512c892a2677df`, local English guest, traveler and staff views.** The [supplement](browser-contrast-36.json) matched every scanner group by page, viewport, motion and element count. All 68 states loaded, 28 probes passed and 53 groups required a color contrast check. Under the 3.0 threshold rule 114 targets gave 687,991 samples and a minimum ratio of 3.413. Under the 4.5 threshold rule 589 targets gave 721,812 samples and a minimum ratio of 4.913. No incomplete geometry, unmatched targets or low samples. The observations matched the earlier reviewed data. This supports the specified targets only. Full assistive technology certification remains outside this run.

