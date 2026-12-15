// Liveness and readiness. Liveness does no I/O. Readiness checks the database, the migration
// head and the configured providers, each with a short timeout. Responses carry only status,
// build and component codes: never hostnames, URLs, error text or secrets.
import { readdirSync } from 'node:fs';

const MIGRATIONS = new URL('../../db/migrations/', import.meta.url);
const startedAt = Date.now();

/** Name of the newest migration file shipped with this build, or undefined if none. */
export function expectedMigrationHead(directory = MIGRATIONS) {
  try {
    return readdirSync(directory).filter(name => /^\d+.*\.sql$/.test(name)).sort().at(-1);
  } catch {
    return undefined;
  }
}

export function liveness({ build } = {}) {
  return { ok: true, status: 'live', ...(build ? { build } : {}), checks: { process: 'ok' },
    uptimeSeconds: Math.floor((Date.now() - startedAt) / 1000) };
}

function withTimeout(promise, timeoutMs) {
  let timer;
  return Promise.race([
    promise.finally(() => clearTimeout(timer)),
    new Promise((_, reject) => { timer = setTimeout(() => reject(new Error('timeout')), timeoutMs); timer.unref?.(); }),
  ]);
}

async function databaseChecks(db, timeoutMs, expectedHead) {
  if (!db || typeof db.query !== 'function') return { database: 'unavailable', migrations: 'unknown' };
  try {
    const { rows } = await withTimeout(db.query('SELECT name FROM api_migrations ORDER BY name DESC LIMIT 1'), timeoutMs);
    const head = rows?.[0]?.name;
    if (!expectedHead) return { database: 'ok', migrations: 'unknown' };
    if (head === expectedHead) return { database: 'ok', migrations: 'ok' };
    // A database ahead of this build is the normal state during a rollout (the migration job runs first)
    // and after a code-only rollback; expand/contract migrations keep the older code compatible, so it
    // must stay in rotation. Names share a zero-padded numeric prefix, so they order as strings.
    return { database: 'ok', migrations: typeof head === 'string' && head > expectedHead ? 'ahead' : 'pending' };
  } catch {
    return { database: 'unavailable', migrations: 'unknown' };
  }
}

async function providerCheck(adapter, timeoutMs) {
  if (!adapter || typeof adapter.health !== 'function') return 'unknown';
  try {
    const result = await withTimeout(Promise.resolve(adapter.health()), timeoutMs);
    return result?.ok === true ? 'ok' : 'unavailable';
  } catch {
    return 'unavailable';
  }
}

const CHECK_NAME = /^[a-z][a-z0-9_]{0,31}$/;

/**
 * @param {{db?: {query: Function}, config?: {build?: string, environment?: string},
 *   providers?: Record<string, {health?: Function}>, advisory?: Record<string, {health?: Function}>,
 *   timeoutMs?: number, expectedHead?: string}} input
 *   `providers` block readiness (reported as provider_<name>). `advisory` components are reported as
 *   advisory_<name> but never block: a third-party supplier outage must not take every API instance out
 *   of rotation, because the API keeps serving and parks uncertain work for reconciliation.
 * @returns {Promise<{ok: boolean, status: 'ready'|'not_ready', build?: string, checks: Record<string, string>}>}
 */
export async function readiness({ db, config, providers = {}, advisory = {}, timeoutMs = 1_500, expectedHead = expectedMigrationHead() } = {}) {
  const checks = { config: config && typeof config === 'object' && config.environment ? 'ok' : 'invalid' };
  const [database, ...results] = await Promise.all([
    databaseChecks(db, timeoutMs, expectedHead),
    ...Object.values(providers).map(adapter => providerCheck(adapter, timeoutMs)),
    ...Object.values(advisory).map(adapter => providerCheck(adapter, timeoutMs)),
  ]);
  Object.assign(checks, database);
  Object.keys(providers).forEach((name, index) => {
    if (CHECK_NAME.test(name)) checks['provider_' + name] = results[index];
  });
  // Unknown migration state (no shipped migrations) and a database ahead of this build do not block;
  // pending or unavailable does.
  const ok = Object.values(checks).every(value => value === 'ok' || value === 'unknown' || value === 'ahead');
  const offset = Object.keys(providers).length;
  Object.keys(advisory).forEach((name, index) => {
    if (CHECK_NAME.test(name)) checks['advisory_' + name] = results[offset + index];
  });
  return { ok, status: ok ? 'ready' : 'not_ready', ...(config?.build ? { build: config.build } : {}), checks };
}
