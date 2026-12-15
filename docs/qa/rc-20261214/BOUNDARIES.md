# RC-20261214 | Scope and handoff register

**Decision for integration work** — Follow the plan's fallback track. Build both a standalone Travel app and a Flutter sample host from the same source. A real Shop merge, customer accounts, provider operations and a public launch are outside this candidate. Reopen the agreement when the corresponding authorized owners supply the inputs. No credentials belong in this document.

## Account and release boundaries

- Keep the Travel API as the only issuer for this rehearsal. The local database seeds Traveler A and Traveler B. Use new synthetic email accounts on the reserved domains for registration and TOTP. Do not use actual passwords, addresses or card numbers. The host owns its basket. Travel owns the separate test checkout. Neither the Shop UI nor a URI may choose the authenticated traveler.
- A real host needs a verified short-lived Travel token, a separate opaque namespace per profile, revocation on logout and an unmount before account change. The current-session call must identify a valid traveler. The actual issuer, audience exchange, stable mapping, gateway, callbacks, session and signing agreements remain outstanding. Do not expose Google, Apple or customer linking until those have been verified. The test profiles do not count as a Shop identity.
- No external security assessment was run. There is no approved Daybreak repository, environment and revision. The local review covers the checked-in gateway and client code, tests and isolated local services only. Independent assessment, independent QA and operational approval are distinct missing gates.
- Requested owners and inputs below are recorded on the local [board](BOARD.md). The checkout and connected project indexes contained no confirmed Shop source or authorized integration agreement. No external message was sent.

## Runtime capability matrix

The two client operating modes below are separate. The release recipe selects the first row exclusively. Each product remains subject to the server adapter, authentication, a fresh price and traveler acceptance. Neither a build switch nor a result cached on the device may grant a capability.

| Runtime | Accounts and discovery | Flights and payment | Hotels | Rental path |
| --- | --- | --- | --- | --- |
| Internal loopback, mock + mock | Synthetic accounts, local email, guest discovery and per-account saves. No external identity or live notifications. | Synthetic fare catalog and explicit test payment choices only | Synthetic local offers, terms and receipt | Synthetic catalog, separate from supplier reservations |
| Local Duffel + test Stripe, outside distribution | Separate sandbox, no mock substitutions | Adapter and test card flow require authorized keys and owner approval. Network operation unverified here. | Off unless the adapter advertises hotels and client agrees. Access and real voucher remain unverified. | Separate pay-at-counter flow only when the local adapter exposes it. No prepaid or guaranteed supplier rate. |
| Mixed profiles, unknown settings, production | Internal clients refuse mismatches | No test checkout | No internal access | No internal access |

**Contract** — OpenAPI 1.3.1, SHA-256 `d5f6d442edfbb69b855c64fb4e0b4af96e26c85c0964519c0d2847ca27f2692b`. Adds GET /v1/capabilities and the optional X-DJL-Require-Profile request restriction. Its purpose is to reject an environment change before an operation, including retries. Existing unpinned callers retain the original contract. The generated Dart and TypeScript clients and [synthetic response](../../../packages/contracts/examples/capabilities.json) accompany the source. The header confers no permissions. Missing payment configuration must not select a payment provider. Local tests for mode mismatch, adapter flags, schema, routes, limits and the mobile guide passed 66/66 on the first integration revision. Verified operations in the final build will be recorded separately.

## Support inventory and required handoffs

| Capability | Owner required | Available evidence or closure condition |
| --- | --- | --- |
| Receipt, pending state, cancellation and refund help | Travel product and support content | The checked-in help covers receipt lookup, pending payments, cancellation fees, delayed refunds, airline check-in and rental returns in five interface languages. [The native answers work offline](RECOVERY.md#device-interruption-and-cross-client-reconciliation). Self-service only. External content sign-off is open. |
| Airline handoff | Airline integration owner | Owner-visible reference on issuance only. No verified airline link catalog or window. Keep check-in action disabled. |
| Assistant, agent queue, transcript and phone | Support operations | No approved FAQ service, API, staffed hours, number or test ticket acknowledgement. Hide these channels. Public use requires real staffed escalation, direct access, consent and server-issued acknowledgement. |
| Shop app, tenant, routes and release signing | Shop engineering and release sponsor | Need confirmed source and base revision, framework, gateway, route registration, native integration owners and signing policy. Use the sample pending agreement. |
| Production identity and account lifecycle | Shop identity owner | Need issuer, token exchange, revocation, linking, verification, reset, lost-factor recovery and deletion. Local sign-out and TOTP are separate tests. |
| Payment, supplier and callbacks | Payments and travel integration owners | Need merchant, permitted operations, sandbox tenants, signed endpoint ownership, external reconciliation and refund proof. Local drills cannot clear these gates. |
| Keys, audit and Daybreak | Security lead and infrastructure owners | Need production key service, rotation plan, audited remote sink, approved scan target and external assessment. Production remains blocked. |
| Independent verification | Release sponsor | Need named independent reviewer and backup for every workstream. A separate environment rerun by this operator never constitutes independent approval. |

No person has been named by the external teams. Codex owns local remediation and records each missing human assignment with the sponsor. No approval or ownership is inferred from an app name.
