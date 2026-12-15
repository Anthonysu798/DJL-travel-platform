# Platform contracts

[OpenAPI 1.3.0](packages/contracts/openapi.json) drives the generated TypeScript and Dart bindings. [Example payloads](packages/contracts/platform-examples/v1.3.json) have a schema test. Change the source builders and run `tooling/djl-travel generate`. Do not edit generated clients by hand.

| Standalone resource | Behavior |
| --- | --- |
| GET /v1/discovery/home | Published revision, defaults, suggested plans, ranked destinations, drives and flight routes |
| GET /v1/discovery/flight-deals | Current supplier offers, independent of the public catalog |
| GET /v1/destinations/popular and /v1/discovery/collections/{id} | Ranked and curated lists |
| GET /v1/media/{key} | Binary WebP with a content-based key and cache validator. Outside the JSON client |
| POST /v1/guest-sessions | Issue opaque guest access. The web gateway returns expiry only |
| GET /v1/favorites, PUT or DELETE /v1/favorites/travel/destination/{id} | Read or set saved state for the authenticated subject |
| POST /v1/favorites/merge | Both credentials and explicit consent. A repeated request by the same owner is safe during the retry window |
| GET or PUT /v1/preferences | Account search-history opt-in |
| /v1/search-history and /v1/fare-watches | Owner-only lists, addition and removal |
| /v1/notifications | Cursor pages, unread count, mark read, read all and dismiss |

The HTTP adapter accepts selected host aliases under /api/v1/travel for product operations and /api/v1 for favorites, notifications, guest sessions, preferences and media. The canonical /v1 paths remain available. See [handler allowlist](services/api/src/http/handler.mjs). A host gateway must still configure routing and audience validation.

Never pass the browser an account or guest token from the gateway. Native guest access uses X-DJL-Guest on favorites and inbox requests. Signed-in calls use a bearer. A rejected bearer cannot fall through to a guest.

[The server bridge](services/api/src/modules/platform/bridge.mjs) accepts a trusted verifier that validates both identities and consent. It returns a platform customer UUID and a Travel alias to the linker. The linker checks active traveler membership and prevents reassignment. Never implement the verifier by echoing request fields or matching email.

Inject deliverNotification into backgroundTasks when a trusted host consumer exists. Version 1 carries domain, customerId, eventId and kind. Deduplicate by eventId before acknowledging. The consumer must reauthorize reads. Only post-link events qualify. The built-in inbox works independently. No push, email or external delivery is configured.
