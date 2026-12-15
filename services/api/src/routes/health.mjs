import { expectedMigrationHead, liveness, readiness } from '../observability/health.mjs';

// Probes. Responses carry status, build and component codes only: never hosts, URLs, error text or secrets.
//   GET /health, /healthz  the process is up and its schema is reachable (kept for existing callers)
//   GET /livez             the process is running; no I/O
//   GET /readyz            ready for traffic: database at (or ahead of) the migration head this build ships, configuration,
//                          and every blocking component in deps.health.providers (key provider, provider
//                          registry); deps.health.advisory components (supplier health) are reported only.
// The expected migration head is read once, when the routes are built, so it describes the running code.
export function healthRoutes({ database, config, health = {} }) {
  const expectedHead = Object.hasOwn(health, 'expectedHead') ? health.expectedHead : expectedMigrationHead();
  return async function healthRoute({ method, path }) {
    if (method !== 'GET') return null;
    if (path === '/health' || path === '/healthz') {
      await database.query('SELECT 1 FROM api_migrations LIMIT 1');
      return { status: 200, body: { status: 'ok', mode: config?.environment === 'production' ? 'production' : 'synthetic' } };
    }
    if (path === '/livez') {
      const { ok: _ok, ...body } = liveness({ build: config?.build });
      return { status: 200, body };
    }
    if (path === '/readyz') {
      const result = await readiness({
        db: database, config, providers: health.providers ?? {}, advisory: health.advisory ?? {}, expectedHead, timeoutMs: health.timeoutMs,
      });
      return { status: result.ok ? 200 : 503, body: { status: result.status, ...(result.build ? { build: result.build } : {}), checks: result.checks } };
    }
    return null;
  };
}
