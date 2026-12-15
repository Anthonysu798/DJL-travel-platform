import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';
import { loadConfigOrExit } from './config/boot.mjs';
import { openDatabase } from './db.mjs';
import { createRequestHandler } from './http/handler.mjs';
import { composeRoutes } from './http/router.mjs';
import { installKeyProvider, keyProviderHealth } from './integrations/keys/boot.mjs';
import { paymentsProvider, travelProvider } from './integrations/registry.mjs';
import { bookingsService } from './modules/bookings/service.mjs';
import { servicingService } from './modules/servicing/service.mjs';
import { createLogger } from './observability/logger.mjs';
import { apiInstruments, createMetrics } from './observability/metrics.mjs';
import { startMetricsServer } from './observability/metrics-server.mjs';
import { apiRoutes } from './routes/index.mjs';
import * as security from './security/index.mjs';
import { acceptProviderWebhook, acceptWebhook } from './workers/inbox.mjs';
import { assertRestoreReady } from './workers/operations.mjs';
import { onShutdown, startBackgroundWork } from './worker.mjs';

export const defaultListenHost = '127.0.0.1';
export const serverLimits = Object.freeze({ requestTimeout: 15_000, headersTimeout: 10_000, maxHeaderSize: 8_192 });

/**
 * Composition root: wires domain services, routes and the HTTP boundary. Behaviour lives in the modules.
 * @param {import('pg').Pool} database
 * @param {object} config result of loadConfig()
 * @param {{error: (line: string) => void}} [logger] legacy sink for 5xx codes when no structured `log` is given
 * @param {{log?: ReturnType<typeof createLogger>, instruments?: ReturnType<typeof apiInstruments>,
 *   health?: {providers?: object, advisory?: object, expectedHead?: string, timeoutMs?: number}}} [options]
 */
export function bookingApi(database, config, logger = console, { log, instruments, health } = {}) {
  const bookings = bookingsService(database, security, config);
  const servicing = servicingService(database, security, bookings, { now: config.now });
  const services = { ...bookings, resolveRisk: bookings.resolveRisk, enqueueApprovedRefund: servicing.enqueueApprovedRefund };
  // Routes log safe codes only (for example a trip view that omitted supplier terms); without the structured logger the
  // legacy sink gets one JSON line per code.
  const routeLog = log ?? { warn: (code, fields) => logger?.warn?.(JSON.stringify({ code, ...fields })) };
  const route = composeRoutes(apiRoutes({ database, config, security, bookings, servicing, services, inbox: { acceptWebhook, acceptProviderWebhook }, health, log: routeLog }));
  return createServer(serverLimits, createRequestHandler({ route, config, log, legacyLogger: logger, instruments }));
}

/**
 * Readiness components. The provider registry (every port resolves to an adapter for this configuration)
 * and the key provider block readiness; live supplier and processor health is advisory only.
 * @param {{config: object, database: import('pg').Pool, keyProvider: {status: Function},
 *   resolve?: {travelProvider: typeof travelProvider, paymentsProvider: typeof paymentsProvider}}} input
 */
export function readinessComponents({ config, database, keyProvider, resolve = { travelProvider, paymentsProvider } }) {
  let adapters = null;
  try {
    adapters = { travel: resolve.travelProvider(config, { db: database }), payments: resolve.paymentsProvider(config, { db: database }) };
  } catch {
    adapters = null;
  }
  return {
    registryOk: adapters !== null,
    providers: { registry: { health: () => ({ ok: adapters !== null }) }, keys: keyProviderHealth(keyProvider) },
    advisory: adapters ?? {},
  };
}

export function listenHostFor(config) {
  return typeof config.listenHost === 'string' && config.listenHost ? config.listenHost : defaultListenHost;
}

const closeServer = server => new Promise(resolve => {
  if (!server?.listening) return resolve();
  server.close(() => resolve());
  server.closeIdleConnections?.();
});

/**
 * The API entry point. Refuses to start (exit 1) on invalid configuration, an unreconciled restore, a
 * production key provider problem or an unresolved production provider registry. SIGTERM/SIGINT drain:
 * stop accepting connections and background ticks, finish in-flight work, close the pool, exit 0.
 */
export async function main({ env = process.env, signals = process, exit } = {}) {
  const config = loadConfigOrExit({ env });
  // Settings on the validated object include non-enumerable provider credentials.
  Object.assign(config, { platformEnabled: env.DJL_PLATFORM_ENABLED === '1',
    discoveryEnabled: (env.DJL_DISCOVERY_ENABLED ?? env.DJL_PLATFORM_ENABLED) === '1',
    mediaRoot: env.DJL_MEDIA_ROOT, mediaOrigin: env.DJL_MEDIA_ORIGIN });
  const log = createLogger({ service: 'api', build: config.build, level: config.logLevel });
  const metrics = createMetrics();
  const instruments = apiInstruments(metrics);
  const database = openDatabase(config.databaseUrl, config.database);
  database.on('error', () => log.error('DATABASE_CONNECTION_LOST'));
  const refuse = async code => {
    log.error(code, { environment: config.environment });
    await database.end().catch(() => {});
    if (exit) exit(1);
    else process.exit(1);
  };

  try {
    await assertRestoreReady(database, config.databaseUrl);
  } catch {
    return refuse('RESTORE_NOT_READY');
  }
  let keyProvider;
  try {
    ({ provider: keyProvider } = await installKeyProvider({ config, useKeyProvider: security.useKeyProvider, env }));
  } catch {
    return refuse('KEY_PROVIDER_UNCONFIGURED');
  }
  const health = readinessComponents({ config, database, keyProvider });
  if (!health.registryOk && config.environment === 'production') return refuse('PROVIDER_UNCONFIGURED');

  let metricsServer = null;
  if (config.metricsPort) {
    try {
      metricsServer = await startMetricsServer({ metrics, port: config.metricsPort });
      log.info('METRICS_LISTENING', { port: config.metricsPort });
    } catch {
      return refuse('METRICS_UNAVAILABLE');
    }
  }

  const server = bookingApi(database, config, undefined, { log, instruments, health: { providers: health.providers, advisory: health.advisory } });
  const work = config.runWorkers === false ? null : startBackgroundWork(database, config, { log, instruments });
  server.once('error', async error => {
    await work?.stop();
    await closeServer(metricsServer);
    refuse(error?.code === 'EADDRINUSE' ? 'API_PORT_IN_USE' : 'API_LISTEN_FAILED');
  });
  onShutdown({
    signals, log, ...(exit ? { exit } : {}),
    steps: [
      () => Promise.all([closeServer(server), work?.stop()]),
      () => closeServer(metricsServer),
      () => database.end(),
    ],
  });
  server.listen(config.port, listenHostFor(config), () => {
    log.info('API_LISTENING', { port: server.address().port, environment: config.environment,
      worker: work ? 'in-process' : 'external' });
  });
  return { server, config, log };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();
