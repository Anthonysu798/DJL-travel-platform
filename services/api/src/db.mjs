import { readFileSync } from 'node:fs';
import pg from 'pg';
import { resolveEnvironment } from './config.mjs';
import { databaseSettings } from './config/database.mjs';
import { ConfigError, problemCollector } from './config/problems.mjs';

/**
 * Pool settings from the environment. With no DJL_DB_* variables, local mode yields exactly the
 * node-postgres defaults the synthetic stack has always used.
 * @returns {import('./config/database.mjs').DatabaseSettings}
 */
export function settingsFromEnvironment(environment = process.env) {
  const collector = problemCollector();
  const settings = databaseSettings(environment, resolveEnvironment(environment), collector);
  if (collector.size) throw new ConfigError('Database configuration is invalid.', collector.problems);
  return settings;
}

/**
 * Translate validated settings into node-postgres Pool options.
 * @param {string} connectionString
 * @param {import('./config/database.mjs').DatabaseSettings} settings
 * @param {{readFile?: (path:string) => string|Buffer}} [options]
 */
export function poolOptions(connectionString, settings, { readFile = path => readFileSync(path) } = {}) {
  const options = {
    connectionString,
    connectionTimeoutMillis: settings.connectionTimeoutMs ?? 5_000,
    max: settings.poolMax,
    idleTimeoutMillis: settings.idleTimeoutMs,
  };
  if (settings.statementTimeoutMs) options.statement_timeout = settings.statementTimeoutMs;
  if (settings.idleInTransactionTimeoutMs) options.idle_in_transaction_session_timeout = settings.idleInTransactionTimeoutMs;
  if (settings.applicationName) options.application_name = settings.applicationName;
  const mode = settings.ssl?.mode ?? 'disable';
  if (mode !== 'disable') {
    let ca;
    if (settings.ssl.caFile) {
      try {
        ca = readFile(settings.ssl.caFile).toString();
      } catch {
        throw new ConfigError('Database configuration is invalid.', [{ variable: 'DJL_DB_SSL_CA_FILE', issue: 'file is not readable' }]);
      }
    }
    // verify-full: certificate chain and host name verified, optionally against a private CA.
    options.ssl = { rejectUnauthorized: true, ...(ca ? { ca } : {}) };
  }
  return options;
}

export function openDatabase(connectionString = process.env.DATABASE_URL, settings = settingsFromEnvironment()) {
  if (!connectionString) throw new Error('DATABASE_URL must point to the local synthetic PostgreSQL database');
  return new pg.Pool(poolOptions(connectionString, settings));
}

export async function transaction(database, run) {
  const connection = await database.connect();
  try {
    await connection.query('BEGIN');
    const result = await run(connection);
    await connection.query('COMMIT');
    return result;
  } catch (error) {
    await connection.query('ROLLBACK');
    throw error;
  } finally {
    connection.release();
  }
}
