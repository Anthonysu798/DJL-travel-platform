# Travel platform integration evidence

Local run platform-20261214, contract 1.3.0, OpenAPI SHA-256 prefix 54ce217ab303. The checkout has no Git metadata. This is an engineering review of the working files on macOS, December 14, 2026, Toronto local time. The catalog and owner tests use a disposable PostgreSQL database, synthetic traveler A and B and a staff fixture, with the request clock set to January 2, 2027 at 12:00 UTC. The separate interactive preview uses the system clock and test provider configuration.

| Gate | Steps and expected result | Observed |
| --- | --- | --- |
| PLAT-01 | Mount Travel from Shop, change locale and routes, return to basket, dispose and verify isolated storage | Both host tests passed. Standalone module tests covered invalid identities, invalid links and late exchanges |
| PLAT-02 | Regenerate in check mode, validate examples and compare published routes to handlers. Check old paths and schema names | All 37 previous path entries and 63 schema names remain. The parallel authenticator change adds optional code to the password request. No old-client binary compatibility claim |
| PLAT-03 | Publish twice, resolve each image, run ranking, change date offsets, bootstrap and roll back | 12 public catalog entries with WebP photos. Changed date observed, bootstrap preserved it and rollback restored the original. Invalid rollback and traversal refused |
| PLAT-04 | Attempt cross-owner access, repeat guest merge, expire sessions, revoke history, retry outbox, check lifecycle notifications and watch cadence | Five PostgreSQL tests passed including publication. Separate selected API, schema, access and worker run passed 93 checks including those five. Full API suite passed 704, skipped two adapter timestamp checks and the optional live provider test |
| PLAT-05 | Check Flutter navigation, home scrolling, inbox, saved-state retry and localized strings. Start iPhone 17 Pro on the sandbox preview | Analysis clean. 25 passed in default profile, two conditional skips. All four supplier-profile tests passed with sandbox enabled. [Simulator Home](screenshots/ios/PLAT-05/home.png) showed recent routes with photographs and the inbox badge after restart |
| PLAT-06 | Typecheck the traveler web, test allowlists, cookie privacy, translation and discovery. Fetch the same revision and original photo through both clients | 90 selected gateway, Home and journey checks and four i18n checks passed. The smoke probe passed. A fresh guest saved twice, got one notification, marked it read and removed the favorite. No authorization data appeared in the guest creation body |
| PLAT-07 | Run the nested relocation probe and the product checks | Both Flutter bundles, sample host tests, API import, example validation, web and staff type checks and optimized Next.js builds passed under Sample Shop/products/travel. Shared color roles were normalized during this run. The final source passed token checks, Flutter analysis and targeted Flutter and host tests. Product tracker, contract bindings, airport parity and design-token verification passed. Existing V11-CAR-WEB and V11-CAR-STAFF returned to in-progress because their parent reviews are open |
| PLAT-08 | Verify real Shop account exchange, gateway, payments, host and links | Blocked. No real Shop checkout or identity adapter was available |

## Repeat the checks

```sh
tooling/djl-travel check
npm --prefix services/api test
npm --prefix services/api run test:platform
node --test tests/security/unit/policy-parity.test.mjs
python3 tooling/verify-portability.py --web
# With the local platform preview running
python3 tooling/check-platform-preview.py
(cd apps/web && npm run typecheck && npm test -- src/lib/gateway.test.ts src/lib/gateway-parity.test.ts src/features/home/duffel-home.test.ts src/app/backend src/features/journey src/i18n)
(cd apps/mobile && flutter analyze && flutter test test/core/{language_test,travel_host_test}.dart test/features/{platform_discovery_test,home_interactions_test,reference_home_test,supplier_search_test,home_inbox_test}.dart)
(cd apps/mobile && flutter test --dart-define=DJL_PROVIDER_SANDBOX=true test/features/supplier_search_test.dart)
(cd apps/travel_host && flutter test)
```

## Open gates

No production changes. The running iOS check covers Home. The browser opened the website and the gateway journey was exercised over HTTP. Full visual booking journeys on web, iOS and Android, signed-in cross-device testing, a real host build, hosted CI, S3 delivery and production supplier access remain unverified. The test account did not provide Stays inventory. No charge or booking was submitted.
