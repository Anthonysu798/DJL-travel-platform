# Identity and local security review

**RC-20261214, internal test only.** Codex is the sole operator for local remediation and reruns. There is no human reviewer or production approval. The tested services run on loopback with generated fixture credentials. No production systems, live providers or external assessment targets are in this review.

## Local controls and evidence

| Area | Expected behavior | Observed on the indicated rehearsal |
| --- | --- | --- |
| Traveler session | Server status, role, audience, person version, grant validity, revocation and expiry determine access. A caller cannot select a customer through a link. | The server checks the session digest against the active identity. The idle cutoff is 15 minutes and the absolute cutoff is eight hours. Direct role and expiry fixtures exercised the rejection paths. Cold native restores verify the session before exposing private data. [Early sample run](BOARD.md#integration-log) and [device interruption](RECOVERY.md#device-interruption-and-cross-client-reconciliation). |
| Local credentials and authenticators | Synthetic identities only. Incorrect and replayed codes fail. A reset invalidates other sessions. | Android Shop 1214002 exercised registration and enrollment. At 00:53 Toronto on Dec 15, `second-factor-4` repeated the server flow on mock-efcdedee1afaa323 with a fresh address. Missing, malformed, incorrect and reused codes were refused. A valid code enabled the factor. A fresh challenge allowed password sign-in. Disabling it invalidated the earlier session. The one-time code vector passed. Codes and enrollment secrets are excluded from evidence. |
| Private account state | A second traveler must not inherit bookings, receipts, drafts, saved destinations, watches, notices or late callbacks. | The mobile account tests and device rerun used separate A/B identities. The [browser boundary](#browser-changeover) covered registration, explicit consent, saved destinations, history, fare tracking, repricing, purchase, receipt, help, logout and B denial. No external origins were requested. |
| Staff scope | Only a current, authorized staff session can access a queue or execute a scoped action. The maker cannot approve their own refund. | Isolated PostgreSQL checks covered the role matrix. On mock-710466d979c1c6ea the 52-step staff browser run with virtual passkeys passed, including multiple roles, reassignment, denial, grant review, audit read-only behavior and a two-tab exit. All 24 protected rows were unchanged. The run retired its 10 synthetic staff aliases. |
| Request limits | Enforce allowed hosts, exact browser origins for writes, path and method allowlists, request sizes and throttles. | The peer API defaults to loopback with explicit Android emulator support. Gateway and API checks cover query limits, malformed requests, 16 KiB ordinary bodies and the separate 256 KiB signed provider callback limit. The identity tests exercise throttling and retry hints. These local process limits do not verify production proxy or distributed enforcement. |
| Storage and confidentiality | Use isolated mobile secure storage, separate cookie audiences, no reusable secret in shared output and no private route data in telemetry. | The actual iOS and Android storage probes checked first-install cleanup and relaunch preservation. With 1215005 and the integration-4 fixture, a stream comparison detected none of six active synthetic secrets in 2,489 source and evidence files, 116 public JavaScript files, the manifest or 5,448 decompressed application entries. This is a check against known generated values. It cannot prove absence of every possible secret. |
| Provider restrictions | The test pair is fixed by configuration. A mobile or web caller cannot select another provider. | A mixed request returned HTTP 409 before the operation. Debug clients require the mock pair and local origins. Profile and production release guards, example-file and key separation tests are separate from any real merchant or provider approval. |

## Browser changeover

A held sign-out request exposed an account panel in the traveler site and an audit view in the staff console. During the first retry test the alert was visible but hidden from assistive technology by the dismissing account menu. These issues are tracked as RC-S08 and RC-S09. A shared browser helper now hides the old surface before sending the request. The two sites use different channel names. Only the status travels between tabs. A retry is explicit on connection failure.

- Traveler `web-tab-7b`, then `web-tab-keyboard-7b`, 01:11–01:13 Toronto, Dec 15. Build `mock-710466d979c1c6ea`, Chromium 390 × 844, no service worker. Two new synthetic email accounts and two tabs. While the DELETE was held, neither account menu nor main region was visible. Both tabs removed the old checkout draft. B saw no A booking or private collection. A separate interrupted logout left both tabs covered with an [accessible retry](../screenshots/mobile_web/RC-20261214/session/sign-out-retry.png). A single click and a separate Tab/Enter rerun both restored sign-in without a session cookie.
- Staff `staff-multitab-red`, integrated-4. The new check failed and the other 51 passed. The corrected `staff-tab-7b` passed 52/52. Both audit tabs hid protected content while DELETE was held and returned to the sign-in form after the response.
- The recovery screen protects the tabs while the browser is disconnected. An offline device cannot prove server-side revocation until communication succeeds or the server expires the session. The demo requires the local stack.

## Outstanding ownership and scope

| Dependency | Current handoff | What would close it |
| --- | --- | --- |
| Real Shop and federated identity | RC-L01, Shop lead and identity owner needed | Approved repository, revision, host flow, trusted issuer and exact customer mapping. Validate Google or Apple linking and logout with the owner. No buttons for unavailable providers. |
| Account lifecycle | Identity owner needed | Supply and verify separate email verification, password reset, lost-factor recovery, session management across devices and account deletion. Local sign-out and factor toggling only cover their own flows. |
| Keys and external audit | RC-S01, infrastructure and security owners needed | Managed production keys, access and rotation proof, protected off-host audit delivery, restore drill and monitoring. No claim of production readiness. |
| Daybreak | RC-S01, authorized security lead needed | Exact repository, revision, target environment, approved assessment scope and permission. No Daybreak scan was performed. Local tests and code review cannot substitute for that authorization. |
| Independent approval | RC-Q01, release sponsor needed | A named reviewer and backups must repeat the critical journeys and sign independently. This single-operator run is not that approval. |

[Current escalation schedule](BOARD.md#issue-board) · [Supplier and support exclusions](BOUNDARIES.md) · [Local controls](../../operations/security-local.md) · [Integration requirements](../../../SUPER_APP_INTEGRATION.md)

## Account lifecycle register

The release sponsor must name a person and backup for the open items. Local work remains with the sole operator until assigned. The [board](BOARD.md#issue-board) records the next dependency review. These entries stay separate from a successful mock login.

| ID | Capability | Current limit and owner | Next evidence needed |
| --- | --- | --- | --- |
| ID-01 | Verify email | Shop identity lead needed. Synthetic registration establishes no ownership of an inbox. | Approved issuer, verification channel, expiring link, resend and wrong-account tests. |
| ID-02 | Reset password | Shop identity lead needed. No working external reset channel was provided. | Verified recovery route, one-time use, throttling, session invalidation and denial tests. |
| ID-03 | Recover lost second factor | Identity and support leads needed. TOTP enrollment and authenticated disablement work locally. They do not provide lost-device recovery. | Authorized recovery policy, identity proof, secure notification, audit and previous-factor revocation. |
| ID-04 | Revoke sessions | Current-session logout and revocation following a factor change passed locally. Cross-device Shop logout and a customer device-management surface are unverified. | Shop identity owner must demonstrate revocation propagation, account switching and token rejection across both apps. |
| ID-05 | Delete an account | Identity and privacy owners needed. Clearing saved checkout details or history is separate from closing an account. | Approved request, identity confirmation, explicit retention rules, receipt preservation and deletion proof including restored backups. |
| ID-06 | Link Google or Apple | No approved identity exchange or account-linking contract. Actions stay hidden. | Host sign-in owner must demonstrate server validation, collision handling and user consent before enablement. |

## Privacy measurements

The discovery-enabled disposable run `db-suites-20261215T063413Z`, source `mock-38915420fca2738e`, exercised Chromium with browser history caching enabled. Scanned 83 built assets, three masked captures, 1,178 requests, 1,155 response headers and 932 response bodies, four process logs, audit and operational rows. Chromium did not make 63 response bodies available to the passive reader. No private fixture marker was found in an unexpected location among the inspected values.

A separate synthetic run on integration-7 recorded response metadata categories only and identified unavailable responses around navigations. The second pass `privacy-transfer-1` therefore inspected 979 text responses before browser delivery. Each request was sent once with automatic retries and redirect following disabled. Where Chromium released a response buffer later, its previously checked content still counted. No uninspected completed dynamic bodies remained in that run. Interception changes cache behavior. The unmodified-cache and pre-delivery passes are independent evidence, not interchangeable.

On the active-session clock test, the server authorized a fresh account at 14m40s and refused it immediately after logout. A separate account untouched for 15m05s returned HTTP 401 for both the current session and trips. The long-running check is isolated from clean-start and recovery rehearsals.

## Native return and app upgrades

**RC-S10.** The SE upgrade rehearsal showed that a previously suspended sample could still use its prior endpoint. Both QA apps must be closed for installation, with any pending attempt resolved first on its original service. The handoff instructions now say this explicitly. The app independently verifies the signed-in role, audience and same account after a hidden or paused interval and when a retained module is remounted. A transient outage covers the navigator and keeps the purchase key scoped to its owner. Selecting guest clears the active account, with best-effort revocation if reachable. Test data is synthetic. This safeguard protects the running Flutter view. Operating system snapshots and real device policy are separate review items.

- Widget regression on 320 × 568. Seven initial failures, then two additional failures on frame zero as an old receipt closed, and a failure when login finished in the background. After correction the 335-test run passed, including 45 frames each for expiry and offline guest continuation, rapid returns, remount, 200% text and authentication while hidden.
- At 02:17–02:20 EST on Dec 15, upgraded Shop and standalone from 1215009 to 1215011 on iOS 18, SE 3. Profile → synthetic A → Saved traveler details → Home. Stopped the isolated mock API only. [Reopening Shop](../screenshots/ios/RC-20261214/session/qa11-se-offline.png) displayed only the environment notice, Shop back control and verification options. No prior account nodes were accessible. Restoring the service and retrying verified A. A second tap was needed for the saved details read.
- RC-S10 follow-up. Before the second fix, both a profile and receipt test saw two reads while offline instead of the one original read. The updated Home, Profile, saved details and receipt foreground reads wait for the response. A second suspension, disposal or mismatched owner cancels them. No purchase or mutation is queued. 73 focused tests and a separate 27-test run including automatic masking after return passed. The mobile analyzer also passed.

## Browser return after revocation

**RC-S11.** On Dec 15 at 02:16 EST, Chromium window minimization and restoration emitted real blur and focus events while reporting the page visible. The traveler and staff sites on `mock-715ad756d7aeee34` both retained the previous account controls after a separate gateway sign-out (200) and current session denial (401). The second request shared the test context's cookie jar, without a logout broadcast to the page. No production accounts were used.

Both authenticated sites now cover the old surface on hide and verify the original audience, role and account on return. A separate timer covers an unattended page without polling the API to prolong its session. Server authorization still applies to every request. Offline retry never substitutes an account. Existing cross-tab sign-out takes priority.

At 02:33:48–51 EST, `mock-7221b803a3dfc034`, local ports 3133/3134, Chromium. Fresh synthetic traveler, ephemeral auditor using an isolated browser authenticator. Blocked the first foreground read, checked the main area and personal controls were hidden, used Tab and Enter to retry, and verified that exactly two session reads restored the same page. Minimized the window again, signed out through a separate gateway request, verified 401 and restored it. Both sites returned to their own sign-in. See [the repeatable browser test](../../../tests/browser/session-return.mjs) and [failure and race tests](../../../apps/web/src/lib/session-return.test.ts). This check exercises the real window focus callbacks. The hidden-document case is covered separately by the unit suite.

**Physical lifecycle on the simulator, 1215012, 02:36–02:43 EST.** Both upgraded apps were closed first. New source `mock-4ca1d374990117e5`, mobile `876e9ec0bdd2f90b`, host `dc98b5d6b3a571e1`. Same local API and mock pair as the previous pass. iPhone SE 3, iOS 18. Input used Apple Device Hub through Computer Use, with the simulator URL command for host entry.

| Scenario | Expected and observed |
| --- | --- |
| RC-M14 cold entry | Five launches, five first-link arrivals. [Profile](../screenshots/ios/RC-20261214/module/qa12-se-profile-cold.png), [Trips](../screenshots/ios/RC-20261214/module/qa12-se-trips-cold.png), [Explore](../screenshots/ios/RC-20261214/module/qa12-se-explore-cold.png), [Home](../screenshots/ios/RC-20261214/module/qa12-se-home-cold.png), then Profile after offline guest exit. |
| Warm and covered links | A nonempty account parameter left Home alone. Valid Profile selected that tab. A Trips request during sign-in left the form in place. Signed in as B. Returning to Shop left a [deferred Trips option](../screenshots/ios/RC-20261214/module/qa12-se-deferred.png). Explicitly opening it selected My Trips, then Back returned to [the same one-item basket](../screenshots/ios/RC-20261214/module/qa12-se-basket.png) without the consumed option. |
| Hidden private view | On B's Saved traveler details view, sent Shop to Home. Stopped only the mock API. The [offline cover](../screenshots/ios/RC-20261214/session/qa12-se-offline.png) contained no profile accessibility nodes. Restored API. One tap returned to [the original details page](../screenshots/ios/RC-20261214/session/qa12-se-recovered.png) with no remaining error or second retry. |
| Retained module while offline | Returned to the basket with B signed in. Stopped the mock API. Open Profile again. Only retry and guest actions accessible within Travel. Guest continuation cleared the profile. [Trips was signed out](../screenshots/ios/RC-20261214/session/qa12-se-guest-offline.png). Restored API and cold-launched the host. [Profile stayed signed out](../screenshots/ios/RC-20261214/session/qa12-se-guest-restored.png). No claim of instant remote revocation while disconnected. |


**Real-time and modal follow-up, Dec 15.** Both a traveler and the synthetic auditor remained unattended for 15 minutes without a heartbeat. The explicit Continue action required a new sign-in (02:49:15 and 03:04:25 Toronto, `browser-idle-13`). The [checkout-specific case](RECOVERY.md#reauthentication-after-an-interrupted-payment) later repeated this after a withheld response.

On the 390 px account dashboard an open native drawer left other controls inert. The first correction stopped implicit network retries on Tab. Dismissing only the marked navigation drawer before focusing the session cover made keyboard retry work. A separate visibility measurement exposed a reduced-motion transition delaying the underlying page's hidden state in 10 of 18 rapid lock cycles. Disabling transitions on protected content while covered reduced that result to zero across the same 18 cycles. All 18 keyboard retries passed. The built [traveler](../screenshots/mobile_web/RC-20261214/session/return-offline.png) and [staff](../screenshots/staff_web/RC-20261214/session/return-offline.png) screens on `mock-8c4e08e935cc30a1` both passed a further gateway revocation check at 03:29 EST.

## Removing the card SDK from the mock packages

RC-M15. On the dedicated iPhone 17 Pro Max simulator running iOS 26.5, 1215015 stalled while loading the sample. A scoped one-second sample showed the main thread waiting in a payment capability query called from the plugin's registration path, including the SDK telemetry initializer. This did not establish a network transfer. The session used synthetic data throughout. Early binaries are excluded.

The internal builder strips the payment plugin and its five exclusive dependencies in an isolated staging directory. Existing package pins are unchanged. The debug products select the mock-only payment interface, require the server's local profile and refuse a missing or different provider. The ordinary supplier entry point and lockfiles remain separate. Mock-only iOS has six local pods. The package guard checks for native frameworks, Android classes and Dart plugin imports. The revised guard rejected all four 1215015 packages.

On 1215018, [Shop opened My Trips](../screenshots/ios/RC-20261214/module/qa18-large-arrival.png) and [standalone showed the first-run tour](../screenshots/ios/RC-20261214/module/qa18-large-standalone.png) on that simulator. On 1215019, source `mock-8a88274be251899c`, all four hashes and signing checks passed. No SDK path, checked Android class or iOS registration marker was found. The extracted source and six synthetic runtime secrets were checked against 2,514 files, 116 public scripts, 3,688 decompressed package entries and the manifest. No matching runtime value appeared in the tested outputs.

- iOS 18, SE 3. Both 1215015 installations were closed and updated. [Cold Shop Home](../screenshots/ios/RC-20261214/module/qa19-se-shop-home.png) and [standalone onboarding](../screenshots/ios/RC-20261214/module/qa19-se-standalone.png) showed the mock label.
- Fresh read-only Android API 36, ARM64. [Standalone first launch](../screenshots/android/RC-20261214/install/qa19-and-first.png) reported 10.115 seconds. The first Profile link exceeded Android's wait window, then visibly reached [the guest profile](../screenshots/android/RC-20261214/install/qa19-and-shop-guest.png). A cold repeat into [Trips](../screenshots/android/RC-20261214/install/qa19-and-shop-cold2.png) returned OK in 3.706 seconds. These timings measure a debug emulator on a busy Mac.

## Evidence privacy review

The Dec 15 04:16 Toronto inspection covered 141 captures. Paths resolved with zero broken evidence links. The two email-pattern matches are default examples in empty [desktop](../screenshots/desktop_web/RC-20261214/contrast/account.png) and [compact](../screenshots/mobile_web/RC-20261214/contrast/create.png) form fields. Both were visually checked. No booking credentials or real contact data are included. The compact finance captures show [English](../screenshots/staff_web/RC-20261214/environment/finance-en-320.png), [Spanish](../screenshots/staff_web/RC-20261214/environment/finance-es-320.png) and [French](../screenshots/staff_web/RC-20261214/environment/finance-fr-320.png) with account and search fields masked.

Historical comparisons. The [SE baseline flight control](../screenshots/ios/RC-20261214/initial/base-flights.png) truncated the city name and lacked the persistent mock notice. Compare the [later Home shell](../screenshots/ios/RC-20261214/module/qa19-se-shop-home.png) and [Android guest checkout](../screenshots/android/RC-20261214/install/qa5-and-guard.png). The [first internal payment selection](../screenshots/ios/RC-20261214/module/qa1-shop-ios-payment.png) and [200% text receipt actions](../screenshots/android/RC-20261214/large-text/qa3-and-200-help-action.png) record earlier rehearsals only.

## Follow-up on the integrated privacy check

**RC-Q17, Dec 15 05:59–06:03 EST.** Integration 30, `mock-0b49692ac9cad71b`. The additional response check stopped at an ambiguous menu action. The header is hidden on the authenticated dashboard. Targeting the dashboard's own menu removed the ambiguity. The [browser test](../../../tests/browser/privacy.mjs) reports the phase and a source line on failure without the page content. No account, token, contact field or private URL was added to the log.

The first corrected pass inspected 988 text responses before delivery. The repeated run with the normal Chromium cache checked 1,180 requests, 1,163 response headers and 940 bodies. Chromium had already released 66 bodies. A separate transfer pass inspected 981 text responses before delivery and reported zero uninspected completed dynamic bodies. Each mode also checked 83 web assets, three masked screenshots, process logs, browser storage, telemetry and operational records. Consent, input rejection, withdrawal, charge refusal and retry, supplier recovery, Back, logout and the second account's denial passed. These checks detect synthetic markers on the tested paths. They do not constitute a general security assessment.


**Evidence review, 06:50 EST.** Checked 181 referenced PNGs from this run. All local links resolved, no unused captures or embedded text or EXIF blocks. Four OCR hits required visual review. Two belonged to empty email-field hints. The other two were compact calendar dates in the Simplified Chinese and Traditional Chinese estimates, with no personal identifier. Images with application references or account details remain excluded unless redacted. This is a review of the selected evidence only.

## Sample Shop on idle return

**Dec 15 07:13–07:29 EST, 1215038, iPhone SE 3 iOS 18, synthetic A.** Entered Profile in the installed Shop through its QA link. Signed in using the mock traveler button. My Trips showed the two original entries, one confirmed hotel and one held flight. At 07:14 used Home to suspend the application with that view open. No force quit, reinstall, simulated clock or token substitution. The read-only owner aggregate showed a single session, at 930 seconds of idle time before return. Reopening Shop from its icon produced [the empty sign-in form and session-ended notice](../screenshots/ios/RC-20261214/session/qa38-se-idle-return.png). The accessibility tree contained neither previous trip or held status. At 980 seconds the stored session remained past the idle limit. Its last activity had not been refreshed. Historical session rows in the isolated database are separate from access to the account.


## Foreground inactivity

**RC-S12, Dec 15 07:37–07:59 EST, iPhone SE 3 iOS 18, 1215038.** Synthetic A left the settled March receipt open. At 07:56 the only two A sessions retained in the packaged database were older than the service idle limit. At 07:57 [the refund amount remained visible](../screenshots/ios/RC-20261214/session/qa38-se-foreground-idle.png) and in the accessibility tree with a 07:37 last-update label. The authorization service correctly refused the same account when the operator went Home and reopened Shop. This case concerned information already on the screen.

The [view guard](../../../apps/mobile/lib/app/session_reentry.dart) now covers private navigation after 15 minutes without touch, scroll or keyboard input. Idle never sends a keep-alive. The receipt stops scheduling authenticated polling across the cover. Only a successful return check for that same account can resume its reads. **Continue** verifies the session. **Continue as guest** retains the original purchase journal under its owner. A timeout keeps the protected view offscreen. On a mismatch the old routes close behind the cover. Unmasked saved details are hidden again.

**08:02–08:10 EST.** [Four new cases](../../../apps/mobile/test/features/resume_privacy_test.dart) failed before the change. The first repeat passed all 20 session-return tests and 484 tests across account, checkout, purchase conflict, trips and session state. Five additional 320 × 568 cases at 200% type initially found no live-region flag on the prompt. With that added, English, French, Spanish and both Chinese scripts all exposed the localized heading and both reachable buttons at least 44 logical pixels high. These are accessibility-tree checks. They do not certify every assistive device.

The [separate browser check](../../../tests/browser/session-return.mjs) used a fresh traveler and a temporary auditor with the local passkey fixture on integrated-36. The deliberately failed first return hid the account, Tab offered retry without sending a second request and Enter succeeded. Each view then sat untouched for 15 minutes 8 seconds. The traveler required sign-in at 07:49:06 EST and the auditor at 08:04:17 EST.


These [traveler](../screenshots/mobile_web/RC-20261214/session/rc36-idle.png) and [staff](../screenshots/staff_web/RC-20261214/session/rc36-idle.png) captures show the privacy covers before choosing **Continue** on integrated-36. Neither view exposed its underlying private screen.


## Unattended receipt on build 1215041 (RC-S12)

Repeated on the [installed 1215041 Shop package](BOARD.md) on iPhone SE 3 (iOS 18) by the replacement operator. This is not independent review.

Synthetic A's ticketed receipt was left open and untouched from 16:19:45 to 16:35:52 EST. The API log shows no requests from the device during that time. Afterwards [the screen](../screenshots/ios/RC-20261214/e2e-41/05-se-shop-idle-cover.png) showed only "Resume this session?" with **Continue** and **Continue as guest**. No booking reference, payment or refund was visible.

**Continue** called the server. The server rejected the session, which had been idle for more than 15 minutes, and the app showed [Your session ended. Sign in again.](../screenshots/ios/RC-20261214/e2e-41/06-se-shop-continue-signin.png) Closing the sheet landed on public Explore.

The standalone app behaved the same way over an open checkout from 17:23:55 to 17:39:18 ([cover](../screenshots/ios/RC-20261214/e2e-41/08-se-standalone-B-cover-after-expiry.png)).

An earlier run from 16:01 was interrupted by user input at 16:15 and is not counted. The accessibility tree under the cover was not dumped separately in this run. The 1215041 Flutter suite covers that through `resume_privacy_test.dart`.
