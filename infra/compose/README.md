# Containerised synthetic stack

`compose.yaml` runs PostgreSQL, a one-shot migrate and seed job, the API, the traveler web app and the staff app from the repository's Dockerfiles. It uses synthetic data and mock providers only, and leaves the `infra/local/stack.py` flow untouched.

## Start

```sh
cp infra/compose/.env.example infra/compose/.env       # git-ignored
# fill each value with fresh random hex, for example: openssl rand -hex 32
docker compose -f infra/compose/compose.yaml --env-file infra/compose/.env up --build --wait
```

Traveler site: http://localhost:3000. Staff site: http://localhost:3001/staff. Change the host ports with `DJL_COMPOSE_WEB_PORT` and `DJL_COMPOSE_STAFF_PORT`.

## Design

- All services share the `postgres` service's network namespace. The API, the database and the gateways talk over loopback, so the synthetic guards (a loopback `djl_mock` database, the loopback Host allowlist, `localhost` passkeys) apply unchanged.
- Only the two gateways are published, and only on the host's loopback interface. The API (4300) and the database are not reachable from the host.
- Compose refuses to start until every secret in `.env` is set. Nothing secret is committed.
- API, worker and gateways run read-only, with all capabilities dropped and `no-new-privileges`.
- The API runs the background loops in-process by default. To run them in the separate `worker` service instead (`node src/worker.mjs`, no HTTP listener, SIGTERM drains the tick in flight), start the `split-worker` profile and switch the API's loops off:

  ```sh
  DJL_COMPOSE_API_WORKERS=false docker compose -f infra/compose/compose.yaml --env-file infra/compose/.env --profile split-worker up --build --wait
  ```

- Health: the API image checks `GET /readyz` (database at the migration head, key provider, provider registry); web and staff check `GET /healthz`, which succeeds only when the gateway reaches the API readiness endpoint. `up --wait` therefore returns once the whole chain is ready.
- Smoke test against the containers: the API port is not published, so run the smoke from inside the shared namespace, for example `docker compose -f infra/compose/compose.yaml exec api node -e "fetch('http://127.0.0.1:4300/readyz').then(r=>r.text()).then(console.log)"`, or publish 4300 temporarily for `DJL_LOCAL_API_PORT=<port> python3 infra/local/smoke.py`.

## Stop and reset

```sh
docker compose -f infra/compose/compose.yaml down          # keep data
docker compose -f infra/compose/compose.yaml down -v       # also delete the synthetic database volume
```
