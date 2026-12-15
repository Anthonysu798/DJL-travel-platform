// Process-level settings shared by the local and production profiles: which identity flows are on,
// whether this API process also runs the background loops, and where metrics are exposed.
// Defaults keep the local stack exactly as before (password sign-in on, loops in-process, no
// metrics listener). Production defaults are the conservative choice: password sign-in off unless
// DJL_PASSWORD_AUTH=1 is set on purpose.
import { parseBoolean, parseInteger } from './schema.mjs';

/**
 * @typedef {{identity: {passwordAuth: boolean}, runWorkers: boolean, metricsPort: number|null}} RuntimeSettings
 */

/**
 * @param {Record<string, string|undefined>} env
 * @param {'local'|'production'} environment
 * @param {{missing:Function, invalid:Function}} collector
 * @param {{port?: number}} [context] the API port, so the metrics port cannot collide with it
 * @returns {RuntimeSettings}
 */
export function runtimeSettings(env, environment, collector, { port } = {}) {
  const passwordAuth = parseBoolean(env, 'DJL_PASSWORD_AUTH', environment !== 'production', collector);
  const runWorkers = parseBoolean(env, 'DJL_RUN_WORKERS', true, collector);
  const metricsPort = parseInteger(env, 'DJL_METRICS_PORT', { min: 1024, max: 65535, fallback: null }, collector);
  if (metricsPort !== null && metricsPort !== undefined && metricsPort === port) {
    collector.invalid('DJL_METRICS_PORT', 'must differ from PORT');
  }
  return { identity: { passwordAuth }, runWorkers, metricsPort: metricsPort ?? null };
}
