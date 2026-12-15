import { loadConfig } from './config.mjs';
import { openDatabase } from './db.mjs';
import { requireId } from './modules/bookings/store.mjs';
import * as security from './security/index.mjs';
import { orderWorker } from './workers/orders.mjs';

let database;
try {
  const operation = requireId(process.argv[2]);
  // The local environment only (mock or sandbox providers): redrive records a synthetic recovery audit entry.
  const config = loadConfig();
  if (config.environment !== 'local') throw new Error('Redrive runs in the local environment only.');
  database = openDatabase(config.databaseUrl);
  const worker = orderWorker(database, security, { config });
  console.log(JSON.stringify(await worker.redrive(operation, config.now())));
} catch (error) {
  console.error(JSON.stringify({ code: error.status === 404 ? 'OPERATION_UNAVAILABLE' : 'REDRIVE_FAILED' }));
  process.exitCode = 1;
} finally {
  await database?.end();
}
