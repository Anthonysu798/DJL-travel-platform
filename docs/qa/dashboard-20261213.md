# Dashboard review on December 13, 2026

Both Next.js production builds ran locally on macOS against the sandbox API on port 4300. Traveler build td0tX5A5CzXbp88gtBM5O used 127.0.0.1 port 3000. Staff build lE8EoZmbzgVoB5SfYFKsz used localhost port 3001. The checks used the system clock in Toronto and synthetic profiles. No live payments or supplier reservations were made.

| Case | Steps and expected result | Observed result |
| --- | --- | --- |
| V11-WEB-QA.1 | Run the registry guard and itinerary tests. Unknown products retain their generic name and refunds stay separated by currency. | Passed. Confirmed dates, cancelled rentals and uncertain outcomes also passed. |
| V11-WEB-QA.2 | Load home and flights in Chromium at 1440 pixels. Tab to every destination. Check layout shift below 0.1. | Passed. Five of five destinations and zero observed layout shift on each route. |
| V11-WEB-QA.3 | In the in-app browser, sign in as test Traveler B and switch between details, bookings and overview. In Chromium, reload the details link, check opt-in validation, search, clear, filter and open a rental. As Traveler A, select a date and sign out. | Passed for the dashboards. All five cancelled rentals appear and zero count as upcoming. Two ticketed trips appear on January 17. No profile changes saved. All 658 web tests passed. Full mock checkout journeys remain separate. |
| V11-STAFF-UI.1 | Run the shared palette checker, verify dashboard text and field contrast, review both builds. | Passed. All 18 additional color pairs passed including field outlines at 3.50 to 1. |
| V11-STAFF-UI.2 | Run the staff test suite including protected selectors and chart filtering. | Passed all 437 tests. |
| V11-STAFF-UI.3 | Use Chromium virtual WebAuthn to enroll and sign in as isolated QA admin, auditor, support, manager, risk analyst and finance staff. Open allowed queues. Request a restricted queue as each role. | Each allowed queue opened. Six of six denied screens showed Workspace unavailable. The chart selected and cleared, the exact lookup returned the expected empty state and a staff record opened. Empty support, manager, risk and finance queues were exercised. All temporary QA logins were retired. No privileged changes, funding or refund actions tested. |

No horizontal page overflow was observed at tested widths of 320, 390, 800, 1160, 1440 and 1480 pixels for the traveler app and 390, 800 and 1480 for staff. Automated axe checks with WCAG 2.0 and 2.1 A and AA tags reported no violations on the tested overview, details, bookings, staff login, admin and auditor overview and staff access queue views. This is a focused browser review. Native clients and full mock release certification are outside this run.

[Account](screenshots/traveler_web/dashboard-20261213/overviewB.png) · [Calendar](screenshots/traveler_web/dashboard-20261213/calendar.png) · [Bookings](screenshots/traveler_web/dashboard-20261213/bookings.png) · [Details](screenshots/traveler_web/dashboard-20261213/details.png) · [Narrow account](screenshots/traveler_web/dashboard-20261213/smallA.png)

[Staff login](screenshots/staff_web/dashboard-20261213/login.png) · [Staff workspace](screenshots/staff_web/dashboard-20261213/admin_a.png) · [Narrow staff workspace](screenshots/staff_web/dashboard-20261213/admin_a-small.png)
