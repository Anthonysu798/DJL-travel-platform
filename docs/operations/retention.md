# Synthetic data retention

Run `python3 infra/local/stack.py retention` against the checkout-owned database. The worker returns counts only. Each erasure and its restore journal entry commit in one transaction. A current scoped hold on an owner preserves that owner's retained booking, profile and note data. Local operators can exercise holds in a disposable database with the restore drill.

| Data class | Purpose and default mock period | Owner |
| --- | --- | --- |
| Encrypted booking name and contact | Fulfillment and servicing, through the last travel day plus 31 UTC days | Booking service |
| Encrypted saved profile | Explicit traveler opt-in, erased on withdrawal, renewed on an explicit save, expires after 365 days | Traveler identity |
| Encrypted staff case note | Assigned-case servicing, 30 days after creation | Staff operations |
| Session digests and passkey challenges | Active session and authentication, expired sessions and challenges removed on sweep | Identity |
| Throttle counters | Bound repeated staff lookups, expire after one day | Security |
| Synthetic financial records, redacted audit history and erasure journal | Retain through the local test lifecycle to reconcile amounts, replay deletes and investigate operator decisions | Finance and security |

Each stored profile version has its own random generation. A replacement or erasure records the older generation so restoring it cannot revive superseded consent. Encryption-key rotation preserves the generation. Accounting totals and booking history survive removal of personal fields. The restore drill replays journal entries and inbox metadata before enabling reads. It separately verifies a hold and subsequent expiry.

No real passenger documents, PANs or CVCs belong in this environment. The mock durations are test settings. Local database files, journals, OS volume encryption, replica isolation, backup key custody and jurisdiction-specific production retention require an independent deployment review.

The redacted audit entry and its delivery queue entry commit together. The local archive simulator accepts each event ID once in a separate transaction. If the archive is unavailable, the queue retains the event. The restore drill interrupts the sink, restores it, replays an acknowledgement loss, checks counts and attempts an archive rewrite. The simulator shares the database host. Off-host immutable storage, independent custodians and physical replica separation are deployment gates.
