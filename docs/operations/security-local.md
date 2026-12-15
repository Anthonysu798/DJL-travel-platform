# Staff access and data protection

## Enroll a local staff passkey

1. Run `python3 infra/local/stack.py start` from the project root.
2. In your terminal, run `python3 infra/local/staff-recovery.py support` or substitute another active staff alias. Open the [local staff console](http://localhost:3001/staff) and select **Register or recover a passkey**.
3. Enter the alias and the code in the staff console. Complete the browser's device or security-key verification. Clear the terminal display and discard the code after use.
4. Sign in with the registered passkey. Use **Verify passkey** in the staff action panel before a sensitive action. Use separate browser profiles for separate staff personas.

The operator in control of the local stack issues codes. Recovery requires proof independent of the existing staff session, consumes a version-bound one-use code, and invalidates previously open sessions and outstanding challenges. Two admins must grant an unassigned user a staff role before enrollment. A suspended or revoked alias cannot obtain a code. Browser proof is bound to the exact configured staff origin, the `localhost` relying party, the requested ceremony and a fresh challenge. A step-up challenge also binds to the bearer session that requested it. The server checks user presence and verification, the credential's signature and the sign counter where available. Local settings use `DJL_STAFF_ORIGIN=http://localhost:PORT`.

The local enrollment flow trusts a separate stack operator and accepts passkey attestation format `none`. Production still requires its own managed staff identity and recovery procedures, authenticator requirements, external review, TLS configuration and hosting approval. Desktop browser tests use isolated Chrome profiles with a virtual CTAP2 authenticator. Physical security keys and biometric provider prompts require a separate verification run.

## Evidence and operators

Run the API-focused checks on an isolated database.

```sh
python3 tests/security/run-local.py
python3 tests/integration/run-backend-local.py
```

The security suite checks the PRD matrix, staff audience, credential origin and scope, signed challenge expiry and replay, recovery revocation, idle and absolute timeout, maker-checker separation, scoped counts, reassignment, allowed and denied audit history, record binding, encryption key outage, and concurrent risk decisions. The booking suite independently exercises provider retry, original-tender refund and backup restore. The default HTTP smoke uses a traveler fixture. The disposable clean-start run uses `--fresh-staff-fixtures` to provision isolated test credentials and exercise staff actions over HTTP.

Business audit uses the append-only `sec_audit` table. Sensitive staff mutations and reads use the same transaction as the audit append. A denial rolls back the attempted action and commits a scoped outcome. The API exposes auditor-filtered views containing pseudonymous staff actor, role, opaque record, fixed reason and minimum approval metadata. Operations and security events exclude request bodies, raw provider responses, arbitrary free text and private profile and booking fields.

The local suite injects an audit table write failure and checks that a change and a contact reveal are blocked. When writes resume, subsequent action and audit succeed. External delivery to immutable storage and external alert routing require a deployment-specific check.

## Data, keys and rotating retained fields

| Class | Local use and retention | Key owner |
|---|---|---|
| Traveler account name and email | Opt-in profile. The local retention worker expires it after 365 days and tracks disposal in the journal. | Application wrapping-key operator |
| Booking contact and passenger name | Receipt and case servicing. The retention worker clears identity fields after the synthetic servicing window, preserving the financial ledger. | Application wrapping-key operator |
| Staff note | Short-lived case handling. The encrypted note expires after 30 days unless the traveler has an active legal hold. | Application wrapping-key operator |
| Staff passkey public key | Verify the current synthetic staff identity. Recovery replaces it and invalidates older sessions. No private key, PIN or biometric is stored by the API. | Local identity operator |
| Passkey challenges, sessions and lookup counters | Short-lived security state. The local retention worker removes expired records. | Local identity operator |
| Payment and supplier mock data | Use synthetic tokens, provider status and opaque operation IDs for reconciliation. | Synthetic service operator |
| Backup | Use the encrypted isolated restore check and apply the erasure journal before reopening reads. | Backup custodian |

Fields use AES-256-GCM with a fresh data key and authenticated record and field context. Each record has a versioned wrapping key envelope. The local stack keeps wrapping and purpose keys under ignored, private runtime state. No live passenger documents or card data belong in the local environment.

For a rotation rehearsal in a disposable synthetic environment, keep access to the previous wrapping key and the separate identity, idempotency and webhook keys. Supply the next wrapping key via `DJL_MOCK_KEY_V2`, set `DJL_KEY_VERSION=v2`, and run `node services/api/src/security/rotate-fields.mjs` with the same isolated configuration as the API. Pause writers before rotating. The command updates old envelopes transactionally, retains their context and uses new data keys. Verify authorized reads and isolated restoration before retiring the old key. Keep old backup wrapping keys until the last authorized backup that uses them expires or is replaced. Production needs independently verified KMS permissions, key audits, protected volume and log storage, and jurisdiction-specific retention controls.

The verifier follows the server's supported WebAuthn registration and authentication API. [SimpleWebAuthn server documentation](https://simplewebauthn.dev/docs/packages/server/)

The ledger stores the approved staff request revision separately from the booking revision. A change to either the approved terms or the live request revision invalidates an unposted staff refund. Before posting, the worker also rechecks requester assignment and checker grants. A processor refund already posted is looked up and reconciled without sending it again. The security regression includes a version-only change at the same amount. Earlier locally queued records can recover their reviewed revision only from a matching durable approval audit event.
