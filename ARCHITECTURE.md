# DJL Travel architecture

Travel is one relocatable product. Keep its Flutter app, two websites, service, data and tests together under `products/travel` in a larger repository. Move them as a unit before consolidating tooling.

```mermaid
flowchart TD
    Standalone[Flutter standalone] --> Module[Travel Flutter module]
    Host[Sample Shop host] --> Module
    Module --> API[Travel HTTP API]
    Browser[Traveler browser] --> Web[Next.js traveler gateway]
    Web --> API
    Staff[Next.js staff gateway] --> API
    CLI[Catalog publisher] --> DB[(Travel PostgreSQL)]
    CLI --> Images[Local WebP or object storage]
    API --> Images
    API --> DB
    API --> Providers[Travel and payment adapters]
    Worker[Travel worker] --> DB
    Worker --> Providers
    Worker -. optional delivery adapter .-> Inbox[Future platform inbox]
```

Flutter calls the API directly. Next.js also renders pages, enforces browser origin and cookie policy and translates requests for that API. Staff has its own gateway and session audience. The API owns prices, inventory, payments, booking transitions, favorites and inbox access. Clients own layout, animation, formatting, navigation, transient forms and cache.

The new discovery path uses a published catalog for destinations, photographs, routes, suggested plans, weekends and rolling defaults. Live offers have a separate endpoint. The catalog cannot supply a fare. A server process coalesces identical fare requests for up to two minutes, bounded by supplier expiry. A new quote remains authoritative at checkout.

The platform preview enables this path explicitly. Older builds retain their bundled layouts and fixtures for rollback. The airport directory still ships as a synchronized snapshot. Branding, the waterfront illustration, icons and UI translations remain app assets. Supplier capability and test-mode labels still apply.

## Implementation guides

- [Host integration](SUPER_APP_INTEGRATION.md)
- [API and adapter contracts](PLATFORM_CONTRACTS.md)
- [Data ownership](DATABASE_OWNERSHIP.md)
- [Relocation and local commands](MONOREPO_MIGRATION.md)
- [Rollback](MIGRATION_ROLLBACK.md)
- [Verification and remaining gates](docs/qa/platform-integration.md)
