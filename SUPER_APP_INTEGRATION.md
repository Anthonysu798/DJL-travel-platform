# Embedding DJL Travel in a Flutter host

## What the sample proves

[Shop QA](apps/travel_host/lib/main.dart) is a local integration example. It owns the outer navigator, route allowlist and in-memory basket. It imports [Travel's public library](apps/mobile/lib/djl_travel.dart) and mounts a single Travel navigator below the existing MaterialApp. Travel owns the synthetic accounts, offers, quotes, consent, attempts, reservations and receipts. Its storage uses the sample namespace `shop_qa`.

The debug sample passes `internalMock: true` with a loopback API, mock payments, an environment banner and discovery. It verifies the server profile before use and pins subsequent requests. This option rejects a host identity callback, a host payment adapter, disabled labeling, a supplier build and non-debug builds. The sample cannot demonstrate Shop SSO, the Shop payment SDK or a production merge. The real host source and approved integration agreement are missing. Keep PLAT-08 and LIVE blocked.

### Run the sample locally

From a fresh internal source copy, use the installation guide supplied with the candidate. The sample package is a Flutter dependency harness. The local builder stages temporary native runners with separate QA identifiers. The Shop wrapper registers its own app delegate and the sample URL scheme. No native runner or signing configuration is copied into the real Shop repository.

Run the dependency and host checks from the source root with the pinned SDK and populated package cache.

```sh
(cd apps/mobile && flutter pub get --offline --enforce-lockfile)
(cd apps/travel_host && flutter pub get --offline --enforce-lockfile && flutter analyze --no-pub && flutter test --no-pub)
```

Use Shop's basket row to add one item. Open Travel, search, then return to Shop. The same item should remain. A cold or warm QA link such as `djltravelqa://shop/travel/trips` may select a public tab. Only the sample app owns this scheme. Confirm Back returns to Shop. Test a second link during checkout. The active payment must stay on screen and the latest valid deferred destination must be available when the traveler returns.

The [iOS sample scene listener](apps/travel_host/runner/ShopAppDelegate.swift) accepts a single matching QA URL and forwards only the fixed public tab. It holds one destination while Dart starts. The sample disables automatic iOS route delivery to prevent a duplicate. Android uses Flutter route delivery. The real host must keep control of its own schemes, authentication callbacks and payment links.

With a signed-in traveler, send the app to the background and resume. Returning to a retained module also checks the current Travel session. Simulate a disconnected local API and reconnect for a same-account retry. Verify the prior screen remains inaccessible until the server confirms the original identity. Guest continuation retains a journal for the verified owner. Only read operations wait for an automatic refresh. The host still needs to propagate its own account changes immediately.

## Real integration work remaining

1. **Confirm the host.** Record the Shop repository, exact revision, framework, target platforms, integration owner and rollback owner. For a non-Flutter host, agree on the native embedding, engine and lifecycle design first. No native bridge has been validated here.
2. **Mount the dependency.** For Flutter, retain the relative paths under `products/travel/apps/mobile`, `products/travel/packages/contracts/generated/dart` and `products/travel/packages/i18n`. Add a path dependency on `djl_travel`. Import only `package:djl_travel/djl_travel.dart`. Keep one host MaterialApp. The host supplies package-aware assets, app links, permissions, platform signing and plugin registration. Exercise reduced motion, locale, large text and Back on both targets.
3. **Bind identity.** Supply one `DjlTravelModule` per profile and environment, an approved HTTPS API origin and a distinct short opaque storage namespace. Exclude email, account identifiers and credentials from the namespace. Use the host's server-side token exchange and stable customer mapping. Pass the resulting short-lived Travel bearer through `identity`. The Travel API must validate issuer, audience, role, expiry and revocation. The module checks the current traveler with GET /v1/session before publishing credentials. A null result starts as guest. Omitting identity selects Travel-managed authentication. Decide explicitly how guest sign-in routes into Shop before enabling real accounts. Google and Apple remain unavailable until the host and server can securely link both.
4. **Separate routing.** Mount `DjlTravelView` inside a host route. Send only `/travel`, `/travel/home`, `/travel/explore`, `/travel/trips` or `/travel/profile`. Drop foreign hosts, queries, fragments, arbitrary arguments and private receipt identifiers. Parse first. Keep a validated destination for later if `open` returns false while a sheet or checkout is active. `TravelEvent` contains the selected tab only. A locale notifier and incoming URI stream can be supplied by the host.
5. **Keep payment ownership clear.** For an authorized environment the host initializes its approved payment SDK once and supplies `CardPayments`. Without a collector, embedded payment is unavailable outside the dedicated mock path. Never expose provider credentials to the module. Agree on tenant routing, payment callbacks, supplier limitations, step-up, retry, capture, reconciliation and refund ownership. Reprice and obtain consent before booking. Recover the same attempt after an uncertain result. Never reset a ledger to clear a pending purchase.
6. **End each session.** Revoke the Shop identity at its issuer, await Travel sign-out, unmount and dispose the old module before creating the next. The host disposes the adapters it owns. Verify that a second account cannot see the previous traveler's trips, pending attempts, favorites, notices, history or entered details. Test delayed completions and an expired session separately.
7. **Before enabling the integration**, rerun the [release plan](docs/operations/24-hour-release-plan.md) against the exact host revision. Supply named owners and backups, the approved security target, independent review, verified airline handoff, approved support contacts and the applicable [go-live gates](docs/operations/go-live-checklist.md). Remove the QA scheme and synthetic identities from any distribution build. Obtain separate approval before any deployment.
