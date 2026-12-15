import { deliverNext } from './modules/platform/bridge.mjs';
import { rankDestinations } from './modules/discovery/feed.mjs';
// Background worker process: the webhook inbox, order outbox, audit delivery and operations monitor
// loops without the HTTP server. Run it with `npm --prefix services/api run worker` (compose profile
// split-worker) and set DJL_RUN_WORKERS=false on the API so the loops run in one place only; running
// both is safe (jobs are claimed with FOR UPDATE SKIP LOCKED) but wasteful.
//
// SIGTERM or SIGINT drains: no new tick starts, the tick in flight finishes, the database pool closes
// and the process exits 0. A drain that exceeds the shutdown timeout exits 1. A second signal while
// draining forces exit 1.
import { pathToFileURL } from 'node:url';
import { loadConfigOrExit } from './config/boot.mjs';
import { openDatabase } from './db.mjs';
import { installKeyProvider } from './integrations/keys/boot.mjs';
import { legacyLogAdapter } from './observability/legacy-log.mjs';
import { createLogger } from './observability/logger.mjs';
import * as security from './security/index.mjs';
import { providerModes } from './config/providers.mjs';
import { checkFareWatch, expirePlatformRows } from './modules/platform/worker.mjs';
import { domainProviders } from './modules/providers.mjs';
import { auditSinkFor, deliverAuditBatch } from './workers/audit-delivery.mjs';
import { processInbox } from './workers/inbox.mjs';
import { orderWorker } from './workers/orders.mjs';
import { assertRestoreReady, noteAuditHeartbeat, operationMonitor } from './workers/operations.mjs';

export const loopIntervals = Object.freeze({ work: 350, operations: 15_000, heartbeat: 15_000 });
export const shutdownTimeoutMs = 10_000;
const BATCH = 4;

/**
 * Runs `task` every `intervalMs`, measured from the end of the previous run, so a run never overlaps
 * itself. stop() prevents further runs and resolves once the run in flight (if any) has finished.
 * @param {{name: string, intervalMs: number, task: () => Promise<unknown>, onResult?: (result: 'ok'|'error', error?: unknown) => void,
 *   timers?: {setTimeout: typeof setTimeout, clearTimeout: typeof clearTimeout}}} options
 */
export function createLoop({ name, intervalMs, task, onResult = () => {}, timers = { setTimeout, clearTimeout } }) {
  let stopped = true;
  let timer;
  let current = null;
  const schedule = () => { timer = timers.setTimeout(run, intervalMs); };
  async function run() {
    timer = undefined;
    if (stopped) return;
    current = (async () => {
      try {
        await task();
        onResult('ok');
      } catch (error) {
        onResult('error', error);
      }
    })();
    await current;
    current = null;
    if (!stopped) schedule();
  }
  return {
    name,
    start() {
      if (!stopped) return;
      stopped = false;
      schedule();
    },
    async stop() {
      stopped = true;
      if (timer !== undefined) timers.clearTimeout(timer);
      timer = undefined;
      await current;
    },
    get busy() { return current !== null; },
  };
}

/**
 * The loop definitions. Each tick of `work` drains up to four inbox events and four outbox jobs, delivers
 * an audit batch and refreshes the audit heartbeat every 15 seconds; `operations` raises alert signals.
 * @returns {Array<{name: string, intervalMs: number, failureCode: string, task: () => Promise<void>}>}
 */
export function backgroundTasks(database, config, { logger = console, deliverNotification = undefined } = {}) {
  const orders = orderWorker(database, security, { logger, config });
  // Mock mode keeps the synthetic drift check; sandbox and live check drift through the selected adapters' lookups.
  const modes = providerModes(config);
  const providers = domainProviders(config, database);
  const monitor = operationMonitor(database, logger, { providers, modes });
  const auditSink = auditSinkFor(config, database);
  let nextHeartbeat = 0;
  const platformEnabled = config.platformEnabled ?? (process.env.DJL_PLATFORM_ENABLED === '1');
  return [
    {
      name: 'work', intervalMs: loopIntervals.work, failureCode: 'WORKER_UNAVAILABLE',
      async task() {
        for (let index = 0; index < BATCH && await processInbox(database, config.now()); index++);
        for (let index = 0; index < BATCH && await orders.runOnce(config.now()); index++);
        await deliverAuditBatch(database, auditSink);
        const now = config.now();
        if (now.getTime() >= nextHeartbeat) {
          await noteAuditHeartbeat(database, now, auditSink);
          nextHeartbeat = now.getTime() + loopIntervals.heartbeat;
        }
      },
    },
    ...(platformEnabled && config.environment === 'production' ? [
      { name: 'discovery-rank', intervalMs: 3600_000, failureCode: 'DISCOVERY_RANK_UNAVAILABLE',
        task: () => rankDestinations(database,config.now()) },
    ] : []),
    ...(platformEnabled && deliverNotification ? [
      { name: 'travel-handoff', intervalMs: 5000, failureCode: 'TRAVEL_HANDOFF_UNAVAILABLE',
        async task() { await deliverNext(database,deliverNotification); } },
    ] : []),
    ...(platformEnabled ? [
      { name: 'fare-watches', intervalMs: 5_000, failureCode: 'FARE_CHECK_UNAVAILABLE',
        task: () => checkFareWatch({ database, providers, security, now: config.now() }) },
      { name: 'platform-expiry', intervalMs: 3600_000, failureCode: 'PLATFORM_EXPIRY_UNAVAILABLE',
        task: () => expirePlatformRows(database, config.now()) },
    ] : []),
    { name: 'operations', intervalMs: loopIntervals.operations, failureCode: 'OPERATIONS_MONITOR_UNAVAILABLE', task: () => monitor(config.now()) },
  ];
}

/**
 * Starts the loops. Failures are logged by code only; with `instruments`, ticks are counted by result.
 * @param {{log: ReturnType<typeof createLogger>, instruments?: {workerTicks: {inc: Function}},
 *   tasks?: ReturnType<typeof backgroundTasks>, timers?: object}} options
 * @returns {{loops: ReturnType<typeof createLoop>[], stop: () => Promise<void>}}
 */
export function startBackgroundWork(database, config, { log, instruments, tasks, timers } = {}) {
  const definitions = tasks ?? backgroundTasks(database, config, { logger: legacyLogAdapter(log) });
  const loops = definitions.map(({ name, intervalMs, task, failureCode }) => createLoop({
    name, intervalMs, task, timers,
    onResult(result, error) {
      try {
        instruments?.workerTicks.inc({ worker: name, result });
      } catch {
        // Metrics never stop a worker.
      }
      if (result === 'error') log.error(failureCode, { worker: name, error });
    },
  }));
  for (const loop of loops) loop.start();
  return {
    loops,
    async stop() {
      await Promise.all(loops.map(loop => loop.stop()));
    },
  };
}

/**
 * Graceful shutdown on SIGTERM/SIGINT: runs `steps` in order, then exits 0. A step failure or a drain
 * longer than `timeoutMs` exits 1; a second signal while draining exits 1 at once.
 * `exit(code)` should end the process; the default sets process.exitCode and lets open handles close,
 * with an unref'd fallback so a lingering handle cannot keep the process alive.
 * @param {{signals?: {on: Function, off: Function}, steps: Array<() => unknown>, log: ReturnType<typeof createLogger>,
 *   timeoutMs?: number, exit?: (code: number) => void, names?: string[]}} options
 */
export function onShutdown({ signals = process, steps, log, timeoutMs = shutdownTimeoutMs, exit = defaultExit, names = ['SIGTERM', 'SIGINT'] }) {
  let draining = null;
  let finished = false;
  const finish = code => {
    if (finished) return;
    finished = true;
    exit(code);
  };
  function handler(signal) {
    if (draining) {
      log.warn('SHUTDOWN_FORCED', { reason: typeof signal === 'string' ? signal : 'signal' });
      finish(1);
      return draining;
    }
    log.info('SHUTDOWN_STARTED', { reason: typeof signal === 'string' ? signal : 'signal' });
    const timer = setTimeout(() => {
      log.error('SHUTDOWN_TIMEOUT', { limit: timeoutMs });
      finish(1);
    }, timeoutMs);
    timer.unref?.();
    draining = (async () => {
      try {
        for (const step of steps) await step();
        clearTimeout(timer);
        log.info('SHUTDOWN_COMPLETE');
        finish(0);
      } catch (error) {
        clearTimeout(timer);
        log.error('SHUTDOWN_FAILED', { error });
        finish(1);
      }
    })();
    return draining;
  }
  for (const name of names) signals.on(name, handler);
  return {
    trigger: handler,
    dispose() { for (const name of names) signals.off(name, handler); },
  };
}

function defaultExit(code) {
  process.exitCode = code;
  setTimeout(() => process.exit(code), 2_000).unref();
}

/**
 * The worker entry point. Configuration refusal exits 1 before anything opens; a production key provider
 * problem or an unreconciled restore exits 1 after closing the pool.
 */
export async function runWorker({ env = process.env, signals = process, exit = defaultExit } = {}) {
  const config = loadConfigOrExit({ env, service: 'worker' });
  const log = createLogger({ service: 'worker', build: config.build, level: config.logLevel });
  const database = openDatabase(config.databaseUrl, config.database);
  database.on('error', () => log.error('DATABASE_CONNECTION_LOST'));
  try {
    await installKeyProvider({ config, useKeyProvider: security.useKeyProvider, env });
    await assertRestoreReady(database, config.databaseUrl);
  } catch (error) {
    log.error(error?.code === 'KEY_PROVIDER_UNCONFIGURED' ? 'KEY_PROVIDER_UNCONFIGURED' : 'RESTORE_NOT_READY');
    await database.end();
    exit(1);
    return undefined;
  }
  const work = startBackgroundWork(database, config, { log });
  log.info('WORKER_STARTED', { count: work.loops.length, environment: config.environment });
  return onShutdown({ signals, log, exit, steps: [() => work.stop(), () => database.end()] });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await runWorker();
