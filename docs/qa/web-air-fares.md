# WEB-AIR-FARES review

The traveler flight result combines the carrier symbol and cabin with an itinerary, a price column and an expandable fare policy. The price column moves below the itinerary when the results column is narrow. Fares use distinct icons, words and solid backgrounds. The airline's original terms and the local cancellation deadline are available under Fare details. Per-leg flight numbers, airport names and supplied baggage information stay with the selected offer. This builds on [the existing flight results research](../design/traveler-web-journey.md) and [airline symbols](../design/licenses/airline-symbols.md).

The API supplies the deadline and fee. The card formats the fee and labels it as a pre-departure fee only when its deadline matches departure. A refundable fare with a missing amount keeps the supplied terms visible. The disclosure reads the clock again when opened. The result list follows the existing no-timer behavior. The airline and checkout pages continue to use their existing policy components.

## December 13, 2026 verification

Build WV6AVBXSj580lEjKN_K0r ran on the local traveler server with the system clock, Chromium, a guest profile and Duffel test inventory. The fixture was Toronto Pearson to London Heathrow on January 17, 2027. Round trips in French and Spanish used January 27 for the return. No payment or booking was submitted.

The test compared the visible refund status and fee, opened Fare details with Enter, checked for the baggage and flight information, closed it and followed View flight. In English five of twenty results were refundable. The inspected British Airways offer showed USD 40.00 before departure in both collapsed and expanded views and a 12:23 Toronto cutoff. Availability and fares change between searches. All five language runs passed layout checks across sixteen widths from 320 to 1580 pixels. No page or card overflow, browser errors or scoped axe violations on the tested English cards were reported. Badge contrast on the solid backgrounds was 11.86 to 1 and 8.13 to 1.

The production build, TypeScript, design-token checker and 673 web tests passed, including five new fare disclosure tests.

[Comparison](screenshots/traveler_web/web-air-fares/en-desktop.png) · [Fare details](screenshots/traveler_web/web-air-fares/en-open.png) · [Phone](screenshots/traveler_web/web-air-fares/en-phone.png) · [Phone details](screenshots/traveler_web/web-air-fares/en-open-mobile.png) · [Round trip](screenshots/traveler_web/web-air-fares/fr-desktop.png) · [Chinese](screenshots/traveler_web/web-air-fares/zh-CN-phone.png)
