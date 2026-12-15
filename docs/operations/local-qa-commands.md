# Local QA commands

The commands QA uses on a developer machine, in the order a wave runs them. `docs/qa/testing-strategy.md` owns the method and records each wave's results; this page is the short reference. Everything here uses synthetic data only. No command prints credentials, session material or booking references.

## Everyday runs

```sh
python3 infra/local/test-all.py                 # every suite that needs no running service (includes the runner's own self-test)
python3 infra/local/test-all.py --browser --staff --strict   # + browser, staff and car journeys on the running stack
python3 infra/local/test-all.py --self-test     # only the runner's own unit tests (also row runner-self-test)
python3 infra/local/test-all.py --list          # the plan, with the reason for every skipped row
```

Rows marked `needs-disposable-stack` never run here. Their skip reason names the command that runs them: `infra/local/db-suites.py` or `infra/local/clean-check.py`.

## Repeat session and payment checks on an extracted internal build

Use a disposable test extraction with its own database. Complete [the local installation](internal-demo.md) first. These tests create synthetic accounts, passkeys and reservations. They need an installed Chrome or Chromium and the locked dependencies in `tests/browser`. Run from the extracted `travel` directory. The launcher verifies process ownership and profile before the script loads its private settings. No credentials are passed on the command line.

```sh
npm --prefix tests/browser ci --offline --ignore-scripts --no-audit --no-fund
python3 -B - <<'PY'
import json, os, runpy, subprocess, sys
from pathlib import Path
sys.path.insert(0, "infra/local")
import demo
spec = json.loads(Path(demo.RECORD).read_text())
env = demo.environment(spec, os.environ, offline=True)
subprocess.run([sys.executable, "-B", "infra/local/demo.py", "check"], env=env, check=True)
os.environ.clear()
os.environ.update(env)
settings = runpy.run_path("infra/local/stack.py")["env"]()
settings["DJL_CLEAN_UI"] = "1"
for case in (
    ["tests/browser/session-return.mjs", "--repeat"],
    ["tests/browser/checkout-reentry.mjs"],
    ["tests/browser/cancellation-language.mjs"],
    ["tests/browser/identity-boundary.mjs"],
    ["tests/browser/a11y.mjs", "--staff", "--contrast"],
):
    subprocess.run(["node", *case], env=settings, check=True)
PY
```

The cancellation case creates one disposable test account and one synthetic overnight flight. It reviews the same booking in five languages, checks keyboard focus, keeps the reservation four times and confirms one cancellation. The final check compares the order, original capture and settled refund. Add `"--real-expiry"` to this case to wait for the five-minute quote to expire and require a new decision.

For elapsed-time evidence add `["tests/browser/session-return.mjs", "--real-idle"]` and `["tests/browser/checkout-reentry.mjs", "--real-idle"]` to the cases. They take about 30 and 15 minutes respectively. The optional `["tests/security/session-runtime.mjs", "--real-clock"]` needs eight hours of uninterrupted local API and database availability. Never change the machine clock to accelerate these checks. The browser contrast supplement reports line-box measurements for manual review. Keep all diagnostic captures private until reviewed.

## Database suites and browser-privacy: `db-suites.py`

```sh
python3 infra/local/db-suites.py               # db, migrate, the three database suites, build, start, browser-privacy, stop
python3 infra/local/db-suites.py --no-privacy  # database steps only
python3 infra/local/db-suites.py --list        # the plan; runs nothing
```

The command copies the checkout to a temporary folder. It uses clean-check's ignore list, clones the web and staff `node_modules` (their standalone builds must not follow a link out of the copy) and links the API's and the browser suites' read-only. The copy gets its own `artifacts/local`, its own PostgreSQL cluster, and its own API, web and staff apps, all on free ports. Then it runs `tests/integration/run-backend-local.py` (row `api-integration-db`), `tests/security/run-local.py` (`security-db`), `tests/reviewer/run-local.py` (`reviewer-db`) and `node tests/browser/privacy.mjs` with `DJL_PRIVACY_ISOLATED=1` (`browser-privacy`). The copy is always stopped and then removed. Pass `--keep-copy` to keep it.

Output goes to `artifacts/local/evidence/db-suites-<UTC>/`: `summary.json`, one log per step under `logs/`, and the privacy screenshots under `privacy/`. Logs are scrubbed of the copy's synthetic credentials.

It never touches the live stack or the 55439 database:

- `DATABASE_URL`, `PG*`, `API_ORIGIN` and `DJL_STAFF_ORIGIN` are removed from its environment.
- Before the first step and before privacy, it checks that the copy's own stack settings point at the copy's ports.
- It compares the live ports and the live web and staff `BUILD_ID`s before and after the run. A change fails the run.

The exit status is 0 only when every step passed.

SIGTERM, SIGHUP and SIGALRM end the run the way Ctrl-C does: the running step is stopped and reported as `interrupted`, the copy's PostgreSQL and apps are stopped, `summary.json` is written (failed, with the signal named) and the copy is removed. So a time limit such as `perl -e 'alarm 900; exec @ARGV' python3 infra/local/db-suites.py` or a cancelled CI job leaves nothing running. A second signal during that cleanup is recorded and does not cut it short. Only SIGKILL skips the cleanup, and then no `summary.json` is written: find the copy as `djl-db-suites-*` under `$TMPDIR`, run `python3 infra/local/stack.py stop` inside its `source/` folder (it stops only that copy's own cluster and apps, by its own pid files and data folder), then remove the folder.

## Clean check: `clean-check.py`

```sh
python3 infra/local/clean-check.py             # disposable copy: install, generate, check, build, start, smoke, staff journeys
```

This command publishes a staff evidence batch under `docs/qa/screenshots/staff_web/clean-stack-<UTC>` by design, so run it once per wave. It also runs `staff.mjs` (including the refund recovery in `staff-refund-recovery.mjs`) and `flight-and-retry.mjs`.

## Delayed, failing or conflicting API answers: `qa-delay-proxy.py`

This proxy is for client journeys only, such as native apps or a copied web build. Point the client's API origin at the proxy. The proxy forwards everything to the API unchanged except the requests a rule matches.

```sh
python3 infra/local/qa-delay-proxy.py --port 4399 --rules /path/to/rules.json   # must exist at start; read again when it changes
python3 infra/local/qa-delay-proxy.py --port 4399 --method GET --path /v1/hotels --query refundable=true --status 429 --retry-after 5 --times 1
python3 infra/local/qa-delay-proxy.py --port 4399 --rewrite QUOTE_USED --no-forward --times 1
python3 infra/local/qa-delay-proxy.py --port 4399 --host 0.0.0.0 ...           # all interfaces, only when a device on the LAN needs it
```

A rule matches on `method`, on `path` (exact, or a prefix when it ends with `*`) and on exact `query` values. It then applies one or more of these actions:

| Key | Effect |
|---|---|
| `holdRequestMs` | holds the request first; a client that gives up during the hold is never forwarded |
| `holdResponseMs` | the API acts at once; its answer is held |
| `status` (400-599) with optional `retryAfter` (429 and 503) | answers in the API's error envelope; nothing is forwarded |
| `drop` | closes the connection with no answer, like a lost connection; nothing is forwarded |
| `rewrite` (`IDEMPOTENCY_CONFLICT` or `QUOTE_USED`) | applies to POST `/v1/bookings` only. It answers 409 with the API's message. By default the purchase is forwarded first; `"forward": false` keeps it from the API |
| `times` | limits the rule's uses (see below) |

The first matching rule with uses left applies. How the proxy answers and counts (PM decision 57):

- Every answer carries exactly one `Server` and one `Date` header: the API's own when it sent them, otherwise the proxy's.
- A use is spent only by a request the proxy forwards or answers: an injected `status`, a `rewrite`, or a `drop`, whose closed connection counts as its answer. A client that gives up during a `holdRequestMs` hold, or while `holdResponseMs` holds an answer the proxy made itself (an injected `status`, or a `rewrite` with `"forward": false`), spends nothing. A request that was forwarded has spent its use, even when its client gives up while `holdResponseMs` holds the API's answer.
- While a matched request is held, its use is reserved, so requests that arrive meanwhile never take more than `times` uses between them.
- Every write to the rules file loads the rules afresh and restarts their use counts, even when the content is identical.
- An invalid write is logged and changes nothing: the previous rules stay, with their use counts. Deleting the file clears the rules.

Example `rules.json`:

```json
{"rules": [
  {"method": "GET", "path": "/v1/cars", "query": {"refundable": "true"}, "status": 429, "retryAfter": 5, "times": 1},
  {"method": "GET", "path": "/v1/hotels", "query": {"refundable": "true"}, "holdResponseMs": 8000}
]}
```

The proxy binds 127.0.0.1 unless `--host 0.0.0.0` is given. It forwards only to a loopback API (`API_ORIGIN` when that is loopback, else `http://127.0.0.1:4300`). It refuses the shared stack's ports. `--print-config` shows the resolved settings and binds nothing. The log has the time, method, path (ids replaced by `[id]`), the action and the status. It never records a query, header, cookie, token or body. Unit tests: `tests/browser/lib/qa-delay-proxy.test.mjs` (row `qa-platform-unit`).

## qa staff runs: `qa-staff.py`

```sh
python3 infra/local/qa-staff.py dry-run          # checks the configuration and the database; writes nothing
python3 infra/local/qa-staff.py provision        # qa_<run>_* aliases, a confirmed hotel and a held flight risk_hold
python3 infra/local/qa-staff.py cars [RUN]       # adds a held car risk_hold and a confirmed car to the run
python3 infra/local/qa-staff.py status [RUN]
python3 infra/local/qa-staff.py teardown [RUN]
python3 infra/local/qa-staff.py list
```

`staff-live.mjs`, `staff-cars.mjs` and `a11y.mjs --staff` tear down the run they used at the end; `staff-live.mjs` and `staff-cars.mjs` keep it active when started with `--keep`, and `a11y.mjs` tears down only a run it provisioned itself. Teardown first declines the run's own held `risk_hold` bookings, the flight (PM decision 52) and the car (PM decision 65), unless a risk analyst already released or declined them. It uses the bookings service's risk decision, with an audit row (action and reason `fixture_qa_cleanup`). Then it deactivates the run's aliases, which revokes their sessions. `qa-staff.py teardown` and `staff-live.mjs` print the declines per kind, for example `Declined 2 held risk_hold booking(s) of the run (flight: 1, car: 1).`; `staff-cars.mjs` and `a11y.mjs --staff` tear down without that line. A hold it could not decline is reported as a failure after the aliases are deactivated, and the hold sweep below declines it later. Teardown never touches another run, a seeded traveler or a seeded fixture.

## Evidence index: `evidence-index.py`

```sh
python3 infra/local/evidence-index.py --print                      # prints the index; writes nothing
python3 infra/local/evidence-index.py --output /path/to/index.md   # writes the index to that file instead
python3 infra/local/evidence-index.py                              # rewrites docs/qa/README.md
```

It indexes the captured images under `docs/qa` and counts the tracker's tasks per release gate from `PRD.json`. `--prd` and `--qa-dir` choose another tracker or evidence folder. Use `--print` or `--output` for a check that must leave `docs/qa` unchanged.

## Manual rows

```sh
python3 tests/reviewer/run-browser-loading.py  # delayed API (catalog reads on the live database) + next dev in a temp copy, free ports
node tests/browser/cars-deadline.mjs           # waits for a real free-cancellation deadline 4-34 minutes away
```

## After everything: the hold sweep

```sh
python3 infra/local/stack.py qa-cleanup-holds --dry-run
python3 infra/local/stack.py qa-cleanup-holds --min-age-minutes 30   # never 0
```

The sweep declines held bookings that earlier QA runs left behind, at least `--min-age-minutes` old (default 30). A running suite owns its fresh holds and cleans them itself. Four kinds are swept, each checked again under a row lock and declined through the bookings service's risk decision with an audit row (action and reason `fixture_qa_cleanup`):

| Kind in the report | Whose holds |
|---|---|
| `car risk_hold` | car QA runs (`cars.mjs`): an active, self-registered traveler with no hotel or flight booking |
| `car high_velocity` | the same car QA runs: a car the API held for velocity (purchase audit reason `high_velocity`) |
| `qa staff flight risk_hold` | torn-down qa staff runs: `qa_<6 hex>_traveler` in its own organisation `qa_<run>`, now inactive (PM decision 52) |
| `qa staff car risk_hold` | the same torn-down qa staff runs (PM decision 65) |

It never declines seeded fixtures, seeded travelers (`traveler_A`, `traveler_B`), a traveler outside these rows, or a qa staff run that is still active or was kept with `--keep`. The API stores no email, so the first two rows cannot tell a car QA run's traveler from any other self-registered traveler who has only booked cars: that account's old held car `risk_hold` or velocity hold is declined too. For a manual car journey whose hold must stay, use a seeded traveler or an account that also has a hotel or flight booking. A qa staff run's hotel, and its cars and flights off the `risk_hold` fixture, are never swept either. The report line has counts only: what was checked, the declines per kind, and why the rest was left alone. For example: `... 5 declined; 9 left alone; 0 failed (declined: car risk_hold: 1, car high_velocity: 1, qa staff flight risk_hold: 1, qa staff car risk_hold: 2) (left alone: qa staff run still active: 3, ...)`. A second run finds nothing new to decline.
