# Rollout and recovery

1. Snapshot the Travel database, media and key versions. Rehearse restoration in isolation. Deploy additive migrations and the API before enabling new clients.
2. Publish the initial catalog, verify a photo, confirm authorization denials, then canary clients. Check for stale fares, empty cards, inbox errors and queued saves. Confirm that old clients can still book and reconcile.
3. To recover catalog content, run `tooling/preview-platform history --sandbox`, then `tooling/preview-platform rollback REVISION --sandbox` using the last verified revision. Confirm the revision returned by GET /v1/discovery/home. Keep old images available. Startup bootstraps only an empty database.
4. To revert client behavior, restore the previous web build and Flutter build or disable enableDiscovery in the host. Keep the new endpoints running while installed clients depend on them. Disabling the backend first would strand those clients.
5. Disable the optional host consumer independently if delivery fails. Preserve the outbox. Restore service configuration only after clients have drained. Keep existing commerce and reconciliation workers active. Never reset a database as a release rollback or replay a checkout to repair a notification.

Use `tooling/preview-platform stop` to stop only the managed preview. Recovery of accounts, keys and payments in the actual host remains a release gate.
