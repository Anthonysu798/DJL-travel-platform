// Database pool and TLS settings. Local defaults equal node-postgres defaults (no behaviour
// change for the synthetic stack); production adds a statement timeout and requires verified TLS.
import { isAbsolute } from 'node:path';
import { parseEnum, parseInteger } from './schema.mjs';

// Unverified TLS (libpq 'require') is deliberately not offered: TLS here always verifies the server.
export const SSL_MODES = Object.freeze(['disable', 'verify-full']);

/**
 * @typedef {{poolMax:number, idleTimeoutMs:number, connectionTimeoutMs:number, statementTimeoutMs:number,
 *   idleInTransactionTimeoutMs:number, applicationName?:string, ssl:{mode:'disable'|'verify-full', caFile?:string}}} DatabaseSettings
 */

/**
 * @param {Record<string, string|undefined>} env
 * @param {'local'|'production'} environment
 * @param {{missing:Function, invalid:Function}} collector
 * @returns {DatabaseSettings}
 */
export function databaseSettings(env, environment, collector) {
  const production = environment === 'production';
  const mode = parseEnum(env, 'DJL_DB_SSL_MODE', SSL_MODES, production ? 'verify-full' : 'disable', collector);
  if (production && mode !== 'verify-full') collector.invalid('DJL_DB_SSL_MODE', 'production requires verify-full');
  const caFile = env.DJL_DB_SSL_CA_FILE || undefined;
  if (caFile !== undefined && !isAbsolute(caFile)) collector.invalid('DJL_DB_SSL_CA_FILE', 'must be an absolute path');
  if (caFile !== undefined && mode === 'disable') collector.invalid('DJL_DB_SSL_CA_FILE', 'requires DJL_DB_SSL_MODE=verify-full');
  return {
    poolMax: parseInteger(env, 'DJL_DB_POOL_MAX', { min: 1, max: 100, fallback: 10 }, collector),
    idleTimeoutMs: parseInteger(env, 'DJL_DB_IDLE_TIMEOUT_MS', { min: 1000, max: 600_000, fallback: 10_000 }, collector),
    connectionTimeoutMs: 5_000,
    statementTimeoutMs: parseInteger(env, 'DJL_DB_STATEMENT_TIMEOUT_MS', { min: 0, max: 600_000, fallback: production ? 30_000 : 0 }, collector),
    idleInTransactionTimeoutMs: production ? 60_000 : 0,
    ...(production ? { applicationName: 'djl-api' } : {}),
    ssl: { mode, ...(caFile && isAbsolute(caFile) ? { caFile } : {}) },
  };
}

/** Reject URL-level TLS parameters in production: node-postgres lets them override pool options. */
export function checkProductionDatabaseUrl(value, collector) {
  let url;
  try {
    url = new URL(value);
  } catch {
    collector.invalid('DATABASE_URL', 'must be a postgres:// or postgresql:// URL');
    return;
  }
  if (!['postgres:', 'postgresql:'].includes(url.protocol)) collector.invalid('DATABASE_URL', 'must be a postgres:// or postgresql:// URL');
  if (/^\/djl_mock(?:_|$)/.test(url.pathname)) collector.invalid('DATABASE_URL', 'production cannot use a synthetic djl_mock database');
  if (['sslmode', 'ssl', 'sslcert', 'sslkey', 'sslrootcert', 'uselibpqcompat'].some(name => url.searchParams.has(name))) {
    collector.invalid('DATABASE_URL', 'set TLS with DJL_DB_SSL_MODE and DJL_DB_SSL_CA_FILE, not URL parameters');
  }
  if (!url.hostname) collector.invalid('DATABASE_URL', 'must include a host');
}
