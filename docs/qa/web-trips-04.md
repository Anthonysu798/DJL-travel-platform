# My trips guest gallery

Build Mru3vC0xG9kbg_-TAonwU ran locally on December 13, 2026 with the Toronto system clock, synthetic travelers and the Duffel sandbox. This was a traveler web implementation self-check. Narrow layouts were checked in Chromium, separate from native mobile clients.

| Check | Expected and observed |
|---|---|
| Artwork and navigation | All four panoramas and the support image decoded. Selecting the four images updated the airline search to YUL–CDG, YYZ–YVR, YVR–HND and YYZ–LHR respectively. In the in-app browser, switching from Paris to Tokyo and back updated the pictured city and link together. |
| Sign-in and account creation | Both actions reached their corresponding account pages with the return path set to My trips. A signed-in synthetic traveler returned to the booking library. |
| Input | The four thumbnails and arrows worked with reduced motion. Arrow keys wrapped from London to Paris and moved focus. Component tests checked horizontal swipes and vertical scroll rejection. Help opened on tap and Enter. |
| Layout | Rechecked the help image after removing its outline and fixing the width. No overflows at 16 widths from 320 to 1440 in English, French, Spanish, Simplified Chinese and Traditional Chinese. |
| Regression | Trip lists, cancelled rentals and receipts worked for Traveler A and Traveler B in English, French and Simplified Chinese. English scoped axe checks returned no issues. No payment or cancellation submitted. |

The production build, TypeScript, 677 traveler web tests, token verification and navigation test passed. See the [design brief](../design/trip-journal.md).

[Desktop](screenshots/traveler_web/web-trips-04/welcome.png) · [Phone](screenshots/traveler_web/web-trips-04/welcome-phone.png) · [Tokyo](screenshots/traveler_web/web-trips-04/tokyo.png) · [French at 320px](screenshots/traveler_web/web-trips-04/fr-320.png)
