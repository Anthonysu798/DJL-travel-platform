# WEB-NAV-01 traveler navigation

Verified on December 13, 2026 with the local production web build 9glfKKfwVEV911fGqZ0Ta, Chromium, the system clock and the sandbox API. The search fixture was Toronto Pearson to London Heathrow on January 17, 2027, one adult in economy. Guest and synthetic Traveler B sessions were used. No booking was submitted.

## Checks

- Scroll past the first 48 pixels and return to the top. The white header becomes an inset dark bar and returns to white. The main content retains its document position. Tested with motion enabled and reduced.
- Open the mobile menu using touch-sized controls and keyboard. Tab remained inside it. Escape restored trigger focus. Clicking the backdrop preserved page scroll. Links navigated and closed the menu. Resizing to desktop dismissed it. The menu remained scrollable in a short landscape viewport.
- English, French, Spanish, Simplified Chinese and Traditional Chinese passed navigation checks from 320 to 1920 CSS pixels. Checked active state, spacing and page overflow. The French signed-in My trips page also rendered without the prior server and browser mismatch on rental timestamps.
- Signed-in profile links and sign-out worked, as did the language picker and switching between product routes. The account dashboard retains its dedicated sidebar.
- Scoped axe WCAG A and AA checks reported no violations on the default and floating headers or open mobile menu. Text contrast between the primary, secondary and background tokens ranged from 8.13 to 15.71 to 1. The production build, TypeScript, shared palette checks and all 665 web tests passed.

Run the responsive keyboard regression against the local app with `node tests/browser/traveler-navigation.mjs`. Use DJL_CHROME to specify a local Chromium executable if needed.

[Desktop](screenshots/traveler_web/web-nav-01/en-top.png) · [Floating desktop](screenshots/traveler_web/web-nav-01/en-floating.png) · [Phone](screenshots/traveler_web/web-nav-01/phone.png) · [Floating phone](screenshots/traveler_web/web-nav-01/en-mobile-float.png) · [Guest menu](screenshots/traveler_web/web-nav-01/sheet.png) · [Signed-in menu](screenshots/traveler_web/web-nav-01/en-member.png)
