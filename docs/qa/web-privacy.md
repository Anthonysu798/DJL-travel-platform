# Traveler web privacy and accessibility

## Run setup

The [browser check](../../tests/browser/privacy.mjs) uses a fresh Chromium profile at 390 × 844 CSS pixels, America/Toronto, with reduced motion enabled. Checkout and the account form use a 150% root font size during the relevant checks. Chrome's back-forward cache stays enabled for the run. The Next.js production build and PostgreSQL run on disposable loopback ports with a fresh synthetic database and the service clock at the time of the run.

Use the repository's clean-start commands in a disposable checkout with non-default `DJL_LOCAL_DB_PORT`, `DJL_LOCAL_API_PORT`, `DJL_LOCAL_WEB_PORT`, and `DJL_LOCAL_STAFF_PORT`. Build and start the checkout with `DJL_LOCAL_WEB_MODE=built`, install the locked browser test dependencies, then run `DJL_PRIVACY_ISOLATED=1 node tests/browser/privacy.mjs`. Output defaults to ignored `artifacts/local/web-privacy`. `DJL_QA_OUTPUT` can point to a dedicated evidence directory. The script uses generated private values held in memory and prints only assertions and aggregate counts.

## Checks

- **LOG.1** Traveler A opts in with a synthetic name and email, confirms persistence on reload, and submits those values in a checkout sent to validation and mock fulfillment. The correct origin can change consent and a wrong-origin mutation is rejected without changing it. Screen evidence covers generic client error recovery and a denied receipt. The checkout exercises a browser-side formatting exception with a fixed synthetic message while the private profile is loaded, a real mock supplier rejection, and a retried supplier timeout. It scans the URL and Referer on browser requests, inspected response bodies and headers, browser console and error events, local and session storage, Cache Storage and IndexedDB, public built assets, service and database logs, scoped audit and operational rows, and the sanitized evidence. Account and receipt data may appear on the authorized responses with `no-store`.
- **CU10** The keyboard reaches skip navigation and quote heading. Reduced motion leaves the discovery image still. Backend validation and the mock decline show actionable errors. The decline retains appropriate traveler fields, resets the mock payment selection, and requires acceptance again. Reload and approved retry show captured payment. Ledger assertions count the separate success and reconciled booking without an extra capture on the decline.
- **CU11** A Belize City search uses February 6–8, 2027 and three guests. The Harbour House row shows the separately payable fee. The hotel results retain the exact dates and occupancy after viewing the room and using Back. The test checks that the original result link regains focus.
- **Identity isolation** Consent withdrawal removes saved fields from the account on reload. The owner can still retrieve their booking record. After sign-out, Back and reload require sign-in, a DOM observer sees no previous private values, and Traveler B sees an empty profile and a generic denial for Traveler A's receipt.

## Boundaries

This run covers the simulated web client and local services. The client crash uses a controlled fixed-message render failure. It does not establish sanitization for arbitrary third-party exceptions containing private data, independent assistive technology behavior, or native mobile behavior. The test records how many in-flight or prefetched browser response bodies Chromium made unavailable. It installs no external trace or metrics export pipeline and makes no claims about one. Existing reviewer evidence covers other fixtures and platforms.

## Result and evidence

Passed on 4 December 2026 at 07:48 UTC, integrated snapshot `mock-b7eb907ecc274b20` with traveler web `301f2ae4ba548660`, API `826cee9bf66bfe38`, and contract `ee002f3c8c450387`. These fingerprints identify that run. The later keyboard-focus retest is recorded in the screen inventory. The ledger showed one terminal supplier failure and one reconciled fulfillment. Across the set of tested purchases it recorded two confirmed bookings and two captures. No private marker appeared in the checked URLs, browser diagnostics, private storage, 36 public build assets, four process logs, audit and operational rows, or the shared screenshots. Chromium recorded 802 requests and 797 response headers. It yielded 760 inspected response bodies, with 32 unavailable for inspection. The private account and receipt responses inspected carried `no-store`.

Before the fix, Back retained the dates and guests but moved focus away from the selected result. The same test now restores focus to the Harbour House room link. The decline message previously sat outside the visible payment viewport at 150% text. The current build places it beside payment controls, moves focus to it, and keeps the entire message visible.

- [Decline at 150% text with fields masked](screenshots/mobile_web/web-privacy/declined-large-text.png)
- [Generic client render error with retry](screenshots/mobile_web/web-privacy/recovered-error-boundary.png)
- [Traveler B denied access to Traveler A's receipt](screenshots/mobile_web/web-privacy/foreign-receipt-denied.png)

Retested after the search result focus correction on `mock-e261d8803d6a4103` with web `3bc63656bc3607af`, API `6041c0ca3a0d2ba7`, and contract `ee002f3c8c450387`. All Chromium privacy assertions passed again, including empty tab storage after identity change. Chromium recorded 790 requests and 763 response headers, yielded 707 inspected response bodies and made 51 bodies unavailable for inspection. The 36 public assets, process logs, database audit and operational rows, and shared screenshot checks passed.
