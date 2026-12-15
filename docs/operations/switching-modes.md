# Switching modes

How to move the travel and payment providers between mock, sandbox and live. Switching is configuration only: environment variables, secret files and one check. No code changes. Variable rules and the catalog format are in [../integrations/provider-configuration.md](../integrations/provider-configuration.md).

## The three modes

| Mode | Where it runs | Set | Credentials |
|---|---|---|---|
| mock | the local stack | `DJL_TRAVEL_MODE=mock`, `DJL_PAYMENT_MODE=mock` (or leave them unset) | none. Mock mode never reaches the network |
| sandbox | the local stack (`DJL_ENVIRONMENT=local`) | `DJL_TRAVEL_MODE=duffel` and/or `DJL_PAYMENT_MODE=stripe` | the provider's test credentials only |
| live | production (`DJL_ENVIRONMENT=production`) | the same ids | the provider's live credentials only |

Travel and payments switch independently. Each provider's variables are listed in its `LIVE_PROVIDERS` entry (`services/api/src/config/providers.mjs`) and in provider-configuration.md. A provider is selectable only once its adapter is registered in the build.

The check refuses a live credential in sandbox and a test credential in live, by the provider's documented key prefixes (Duffel `duffel_test_` and `duffel_live_`, Stripe `sk_test_` or `rk_test_` and `sk_live_` or `rk_live_` for the secret key and `pk_test_` and `pk_live_` for the publishable key, as each adapter's catalog entry declares them). Every refusal names the variable, never the value.

| Provider | Variable | Sandbox value | Live value |
|---|---|---|---|
| Duffel | `DJL_DUFFEL_BASE_URL` | `https://api.duffel.com` | `https://api.duffel.com` |
| Duffel | `DJL_DUFFEL_ACCESS_TOKEN` (secret) | `duffel_test_...` | `duffel_live_...` |
| Duffel | `DJL_DUFFEL_WEBHOOK_SECRET` (secret, optional) | the test webhook's secret | the live webhook's secret |
| Duffel | `DJL_DUFFEL_STAYS` (optional) | `on` once Duffel has granted Stays access to the test account, else `off` (hotels hidden) | `on` once Stays is live on the account |
| Stripe | `DJL_STRIPE_SECRET_KEY` (secret) | `sk_test_...` or `rk_test_...` | `sk_live_...` or `rk_live_...` |
| Stripe | `DJL_STRIPE_WEBHOOK_SECRET` (secret) | `whsec_...` of the test endpoint | `whsec_...` of the live endpoint |
| Stripe | `DJL_STRIPE_PUBLISHABLE_KEY` (not a secret) | `pk_test_...` | `pk_live_...` |
| Web app (build) | `DJL_WEB_STRIPE` | `1` with `DJL_PAYMENT_MODE=stripe`; unset in mock mode | `1` |

## Where secrets go

- Local sandbox: one file per credential under `artifacts/local/provider-secrets/` (ignored by git, folder mode 700, files mode 600), referenced with `NAME_FILE=/absolute/path`. Never put a credential in a shell profile, `.env` file, ticket or chat.
- Production: the orchestrator's secret store, mounted as files and referenced with `NAME_FILE`. Setting both `NAME` and `NAME_FILE` is refused.

## Run the local website with Duffel and Stripe

The local profile reads `artifacts/local/provider-secrets/sandbox.env` as data. Keep this directory private (0700) and its files owner-only (0600). Set the variables below using absolute file paths, include `DJL_ENVIRONMENT=local` and `DJL_DUFFEL_STAYS=off`, and omit the shell `export` keyword. The file names for the three secrets are `duffel-access-token`, `stripe-secret-key` and `stripe-webhook-secret`. Only test keys are accepted. The web build receives profile flags. The API passes Stripe's public key to checkout.

Run from the project root in a clean shell when switching from the mock stack. Stop only this checkout’s services. Rebuild whenever the provider profile changes.

```sh
python3 -B infra/local/stack.py config-check --sandbox --probe
python3 -B infra/local/stack.py stop
python3 -B infra/local/stack.py build --sandbox
DJL_LOCAL_WEB_MODE=built python3 -B infra/local/stack.py start --sandbox
```

For development, omit the build and use `python3 -B infra/local/stack.py start --sandbox`. For a routine API restart use `python3 -B infra/local/stack.py restart-api --sandbox`. The sandbox uses `djl_mock_sandbox` on the same local cluster, with migrations but no synthetic booking seed. Existing mock bookings remain in `djl_mock`. Never use `reset-local` to change profiles because that removes the cluster including both databases.

Open the traveler site at `http://127.0.0.1:3000`. Verify the test banner and use a test traveler. Pick a flight and check the final price. Use only synthetic passenger details and Stripe test cards. Confirm ticket issuance and capture in My trips. A booking response of 202 means processing has started. Treat a missing payment or supplier response as pending. Do not resubmit under a new key.

The home page requests one-way economy offers 35 days ahead. It shares anonymous fare summaries for two minutes. The customer’s search, offer lookup, final quote and purchase go through the supplier. The worker reads the stored Stripe intent by reference to avoid relying on immediately searchable metadata.

[Flight test mode](https://duffel.com/docs/api/overview/test-mode) does not guarantee realistic fares. Enable Stays only after Duffel grants access and rebuild. [Duffel Test Drive](https://duffel.com/docs/guides/testing-your-cars-integration-with-duffel-test-drive) is a separate fictional location for rate comparison. Airport searches never substitute its rates. Eligible pay-at-counter rates support reservations and unconditional free cancellation. Prepaid and guarantee rates are comparison only. [Stripe testing](https://docs.stripe.com/testing) uses simulated funds. No public webhook endpoint is configured by these commands.

To return to mock mode, stop the stack, run `python3 -B infra/local/stack.py build` and `DJL_LOCAL_WEB_MODE=built python3 -B infra/local/stack.py start` in a shell without provider variables.

## Test a pay-at-counter rental

Use the same test profile on the server and client. Sign in with a synthetic traveler, open Cars or Car rates and choose **Try Duffel Test Drive**. Select **Successful Postpaid Booking** and **Check final price**. Use a synthetic driver whose birthday matches the age at pickup. Review the final quote, select the consent checkbox and reserve. Open My trips to verify the reservation and cancel a free-cancellation rate. The app lists these under **My car reservations**.

Migration 037 stores the accepted quote, a single-use reservation claim and an encrypted driver name. The quote expires with its rate handle. A lost supplier response leaves the operation pending. Opening the list looks up the operation by supplier ID or the booking metadata. Do not submit a second reservation to resolve a missing response. Review persistent pending operations in the Duffel test dashboard. Never log a credential, contact data, driver data or booking reference.

The developer Android build uses `--dart-define=DJL_PROVIDER_SANDBOX=true`. With this flag the app uses the flight and rental screens while Stays access is blocked. See the [mobile runbook](../../apps/mobile/README.md). A release build cannot enable this debug flag.

## Configure sandbox variables manually

1. Get the test credentials from the provider dashboard yourself: the Duffel test access token (and, if you create a test webhook, the secret Duffel shows once); the Stripe test publishable key (`pk_test_`), the test secret or restricted key and the signing secret (`whsec_`) of a test-mode webhook endpoint, all from the same Stripe account. Stripe's signing secret is required even before webhooks can reach the local API: create the test endpoint in the Dashboard with the URL you will use later.
2. Save each one to its own file:

   ```sh
   mkdir -m 700 -p artifacts/local/provider-secrets
   (umask 177; pbpaste > artifacts/local/provider-secrets/duffel-access-token)   # repeat per credential
   ```

3. Export the selection and the file paths in the shell that starts the stack (names as listed in provider-configuration.md), for example:

   ```sh
   export DJL_TRAVEL_MODE=duffel
   export DJL_DUFFEL_BASE_URL=https://api.duffel.com
   export DJL_DUFFEL_ACCESS_TOKEN_FILE="$PWD/artifacts/local/provider-secrets/duffel-access-token"
   export DJL_PAYMENT_MODE=stripe
   export DJL_STRIPE_SECRET_KEY_FILE="$PWD/artifacts/local/provider-secrets/stripe-secret-key"
   export DJL_STRIPE_WEBHOOK_SECRET_FILE="$PWD/artifacts/local/provider-secrets/stripe-webhook-secret"
   export DJL_STRIPE_PUBLISHABLE_KEY=pk_test_...   # not a secret; the clients receive it from GET /v1/payment-config
   ```

4. Run the check in the same shell. It uses the environment the stack starts the API with, and must exit 0 with `"travel":"sandbox"` (or `"payments":"sandbox"`) under `modes`:

   ```sh
   python3 infra/local/stack.py config-check            # no network
   python3 infra/local/stack.py config-check --probe    # optional: one read-only health call per sandbox provider
   ```

5. Restart the API: `python3 infra/local/stack.py restart-api`. `curl -s http://127.0.0.1:4300/v1/payment-config` then answers `{"provider":"stripe","publishableKey":"pk_test_..."}`.
6. Clients, for Stripe card entry (the API decides the mode; nothing is built into the apps):
   - Web: rebuild and restart the web app with `DJL_WEB_STRIPE=1` in its environment, so its Content-Security-Policy lets Stripe.js and the 3-D Secure frames load. Checkout then shows Stripe's card form. Pay with Stripe's test cards (`4242 4242 4242 4242`; `4000 0027 6000 3184` asks for 3-D Secure every time).
   - Mobile: no setting. Install a build that contains flutter_stripe (after `flutter pub get` and, for iOS, `pod install` in `apps/mobile/ios`); checkout reads the mode when it opens and shows Stripe's card field. Use the same test cards.
   - In mock mode both checkouts keep the test payment choices; the web app may stay built without `DJL_WEB_STRIPE`.
7. Optional, for webhooks: register `https://<public tunnel>/internal/provider-webhooks/travel` or `/payment` with the provider's test environment. The local API listens on loopback only, so this needs a forwarding tool, which is a separate approval. Without webhooks the order worker still reconciles by lookup.
8. Optional: run the provider's contract tests, `DJL_CONTRACT_LIVE=travel:duffel node --test tests/contract/ports` (or `payments:stripe`), in the same shell.

Sandbox keeps the local key emulator, local identity and the synthetic audit sink. With Duffel, rates are returned by `GET /v1/car-rates`. A rateKey enables the pay-at-counter reservation flow. The synthetic prepaid rental flow remains disabled.

## Go back to mock

1. `unset DJL_TRAVEL_MODE DJL_PAYMENT_MODE` (or set them to `mock`). The credential variables and files may stay; mock mode ignores them. The web app may keep `DJL_WEB_STRIPE=1` (the checkout shows the mock choices whenever `GET /v1/payment-config` says mock) or be rebuilt without it to restore the stricter policy.
2. Run `python3 infra/local/stack.py config-check`. All four ports must show `mock`.
3. `python3 infra/local/stack.py restart-api`.

Bookings made in sandbox refer to the provider's test orders and payments. After switching back, the mock reconciliation reports them as drift. To start clean, run `python3 infra/local/stack.py reset-local`. It resets only the isolated synthetic environment.

## Go live

Live mode is production only. It cannot start today. Production also needs a key service, an identity provider and an audit sink (none chosen yet), and every assurance item in [go-live-checklist.md](go-live-checklist.md).

1. Put the live credentials in the production secret store and mount them as `NAME_FILE`.
2. Set `DJL_ENVIRONMENT=production`, `DJL_TRAVEL_MODE`, `DJL_PAYMENT_MODE` and every variable in [production-runbook.md](production-runbook.md), including `DJL_STRIPE_PUBLISHABLE_KEY` (`pk_live_`). Build the web app with `DJL_WEB_STRIPE=1`.
3. Run `node src/config/check.mjs` in the production image with the production environment. It must exit 0 with `"travel":"live"` and `"payments":"live"`. Then run `--probe` once.
4. Register `https://<api origin>/internal/provider-webhooks/travel` with Duffel (live mode; store the secret it returns once as `DJL_DUFFEL_WEBHOOK_SECRET`) and `/payment` with Stripe (a live-mode endpoint subscribed to `payment_intent.*`, `refund.created`, `refund.updated` and `refund.failed`; its `whsec_` secret is `DJL_STRIPE_WEBHOOK_SECRET`). Test and live endpoints have different secrets.
5. Deploy. Production never falls back to mock. To back out, roll back to the previous release or stop traffic. Setting `mock` in production is refused at boot.

## What the check refuses

| Output names | Meaning | Fix |
|---|---|---|
| `DJL_TRAVEL_MODE` or `DJL_PAYMENT_MODE` | the id is not registered in this build, or its adapter is missing | use `mock` or a listed provider id |
| `DJL_TRAVEL_MODE` or `DJL_PAYMENT_MODE`: "the adapter refused its settings" | a setting has the wrong form, for example `DJL_DUFFEL_BASE_URL` not https or a Stripe signing secret not starting `whsec_` | fix the value |
| a credential variable: "live credential is refused in sandbox mode" | a live key in the local stack | use the test key |
| a credential variable: "test credential is refused in live mode" | a test key in production | use the live key |
| a credential variable: "required by the travel provider" | the variable or its `_FILE` is missing | set it |
| `DJL_KEY_PROVIDER` or `DJL_IDENTITY_PROVIDER` | locally these stay synthetic; in production none is registered yet | expected until those providers are chosen |
