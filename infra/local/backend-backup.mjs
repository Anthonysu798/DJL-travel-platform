import { spawnSync } from 'node:child_process';
import { createCipheriv, createDecipheriv, randomBytes } from 'node:crypto';
import { readFile, stat, writeFile } from 'node:fs/promises';
import { mockConfig } from '../../services/api/src/config.mjs';
import { migrate } from '../../services/api/src/migrate.mjs';
import { openDatabase, transaction } from '../../services/api/src/db.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import { deliverAuditBatch } from '../../services/api/src/workers/audit-delivery.mjs';
import { processInbox } from '../../services/api/src/workers/inbox.mjs';
import { countMissingWrappingKeys, countReconciliationDrift, noteAuditHeartbeat, noteBackup, noteRestoreReady } from '../../services/api/src/workers/operations.mjs';
import { orderWorker } from '../../services/api/src/workers/orders.mjs';
import { applyErasureJournal } from '../../services/api/src/workers/retention.mjs';

const maxDumpBytes = 64 * 1024 * 1024;
const magic = Buffer.from('djl-local-backup-v2');
const targetPattern = /^\/djl_mock_restore_[a-z0-9_]{1,32}$/;

function checkedUrl(value) {
  return new URL(mockConfig({ ...process.env, DATABASE_URL: value }).databaseUrl);
}

function pgCommand(name, args, url, input) {
  const result = spawnSync(name, args, {
    env: {
      PATH: process.env.PATH, PGHOST: url.hostname, PGPORT: url.port, PGUSER: decodeURIComponent(url.username),
      PGPASSWORD: decodeURIComponent(url.password), PGDATABASE: url.pathname.slice(1), PGCONNECT_TIMEOUT: '4',
    },
    input, maxBuffer: maxDumpBytes, timeout: 60_000,
  });
  if (result.status !== 0) throw new Error(name + ' did not complete.');
  return result.stdout;
}

async function clusterContext(connection) {
  const { rows: [context] } = await connection.query(
    'SELECT system_identifier::text AS cluster, current_database() AS database, clock_timestamp() AS time FROM pg_control_system()');
  return context;
}

export async function backupSyntheticDatabase({ databaseUrl, file, key }) {
  const url = checkedUrl(databaseUrl);
  if (targetPattern.test(url.pathname)) throw new Error('Choose the original synthetic source database.');
  const database = openDatabase(databaseUrl);
  let dump;
  try {
    await database.query("SELECT 1 FROM mock_operation_markers LIMIT 1");
    const source = await clusterContext(database);
    dump = pgCommand('pg_dump', ['--format=custom', '--no-owner', '--no-privileges'], url);
    const description = Buffer.from(JSON.stringify(source));
    const size = Buffer.alloc(4);
    size.writeUInt32BE(description.length);
    const nonce = randomBytes(12);
    const cipher = createCipheriv('aes-256-gcm', key, nonce);
    cipher.setAAD(magic);
    const encrypted = Buffer.concat([
      magic, nonce, cipher.update(size), cipher.update(description), cipher.update(dump), cipher.final(), cipher.getAuthTag(),
    ]);
    await writeFile(file, encrypted, { mode: 0o600, flag: 'wx' });
    await noteBackup(database, source.time);
    return { bytes: encrypted.length, capturedAt: source.time.toISOString() };
  } finally {
    dump?.fill(0);
    await database.end();
  }
}

async function authenticatedBackup(file, key) {
  if ((await stat(file)).size > maxDumpBytes + 1024) throw new Error('Synthetic backup exceeds its size limit.');
  const data = await readFile(file);
  if (!data.subarray(0, magic.length).equals(magic) || data.length < magic.length + 32) {
    throw new Error('This file is not a supported synthetic backup.');
  }
  const payload = magic.length + 12;
  const decipher = createDecipheriv('aes-256-gcm', key, data.subarray(magic.length, payload));
  decipher.setAAD(magic);
  decipher.setAuthTag(data.subarray(-16));
  const clear = decipher.update(data.subarray(payload, -16));
  try {
    decipher.final();
    const metadataEnd = 4 + clear.readUInt32BE(0);
    if (metadataEnd > 1024 || metadataEnd >= clear.length) throw new Error('Invalid backup manifest.');
    return { clear, manifest: JSON.parse(clear.subarray(4, metadataEnd)), dump: clear.subarray(metadataEnd) };
  } catch (error) {
    clear.fill(0);
    throw error;
  }
}

const replayTables = [
  'sec_people', 'sec_passkeys', 'sec_legal_holds', 'sec_cases', 'sec_risk_assignments', 'sec_refund_requests',
  'sec_grant_requests', 'sec_erasure_journal', 'sec_audit', 'travel_inbox', 'travel_bookings',
  'mock_supplier_orders', 'mock_payment_intents', 'mock_payment_refunds', 'mock_provider_health', 'mock_booking_faults',
];

async function readReplay(source) {
  return transaction(source, async connection => {
    await connection.query('SET TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY');
    const replay = { snapshot: await clusterContext(connection) };
    for (const table of replayTables) {
      const projection = table === 'travel_bookings' ? 'id' : 'to_jsonb(t) AS value';
      const { rows } = await connection.query(`SELECT ${projection} FROM ${table} t`);
      replay[table] = rows.map(row => row.value ?? row.id);
    }
    return replay;
  });
}

// Use database-generated row projections and fixed statement names. Never load
// executable SQL or table names from the encrypted file or from an argument.
async function applyReplay(target, replay) {
  return transaction(target, async connection => {
    const copy = (table, sql) => connection.query(
      `WITH latest AS (SELECT * FROM jsonb_populate_recordset(NULL::${table},$1::jsonb)) ${sql}`,
      [JSON.stringify(replay[table])]);
    const bookingIds = new Set((await connection.query('SELECT id FROM travel_bookings')).rows.map(row => row.id));
    const missingBookings = replay.travel_bookings.filter(id => !bookingIds.has(id)).length;
    await connection.query('DELETE FROM sec_passkey_challenges; DELETE FROM sec_sessions; DELETE FROM sec_passkeys; DELETE FROM sec_legal_holds; DELETE FROM sec_risk_assignments');
    await copy('sec_people', `UPDATE sec_people SET active=false,version=version+1
      WHERE NOT EXISTS (SELECT 1 FROM latest WHERE latest.alias=sec_people.alias)`);
    await copy('sec_people', `INSERT INTO sec_people SELECT * FROM latest ON CONFLICT(alias) DO UPDATE SET
      person_id=EXCLUDED.person_id,audience=EXCLUDED.audience,role=EXCLUDED.role,org=EXCLUDED.org,team=EXCLUDED.team,
      active=EXCLUDED.active,grant_until=EXCLUDED.grant_until,version=EXCLUDED.version`);
    await copy('sec_passkeys', 'INSERT INTO sec_passkeys SELECT * FROM latest');
    await copy('sec_legal_holds', 'INSERT INTO sec_legal_holds SELECT * FROM latest');
    await copy('sec_cases', `UPDATE sec_cases c SET org=l.org,team=l.team,assignee=l.assignee,
      analyst=l.analyst,version=l.version,active=l.active FROM latest l WHERE c.id=l.id`);
    await copy('sec_risk_assignments', `INSERT INTO sec_risk_assignments SELECT l.* FROM latest l
      WHERE EXISTS (SELECT 1 FROM sec_cases c WHERE c.id=l.case_id)`);
    await copy('sec_grant_requests', `UPDATE sec_grant_requests r SET status=l.status,checker=l.checker,version=l.version
      FROM latest l WHERE l.id=r.id`);
    const missingApprovals = await copy('sec_refund_requests', `UPDATE sec_refund_requests r
      SET status='rejected',version=r.version+1 WHERE status IN ('pending','approved') AND NOT EXISTS
      (SELECT 1 FROM latest l WHERE l.id=r.id AND (l.booking_id,l.booking_version,l.amount_minor,l.currency,l.beneficiary)
       =(r.booking_id,r.booking_version,r.amount_minor,r.currency,r.beneficiary))`);
    await copy('sec_refund_requests', `UPDATE sec_refund_requests r
      SET status=l.status,checker=l.checker,checker_version=l.checker_version,version=l.version
      FROM latest l WHERE l.id=r.id AND (l.booking_id,l.booking_version,l.amount_minor,l.currency,l.beneficiary)
        =(r.booking_id,r.booking_version,r.amount_minor,r.currency,r.beneficiary)`);
    await applyErasureJournal(connection, replay.sec_erasure_journal);
    await copy('sec_erasure_journal', `INSERT INTO sec_erasure_journal(kind,object_id,generation,recorded_at)
      SELECT kind,object_id,generation,recorded_at FROM latest ON CONFLICT(kind,object_id,generation) DO NOTHING`);
    const audit = await copy('sec_audit', `INSERT INTO sec_audit OVERRIDING SYSTEM VALUE SELECT * FROM latest
      ON CONFLICT(id) DO NOTHING`);
    await connection.query(`SELECT setval(pg_get_serial_sequence('sec_audit','id'),max(id),true)
      FROM sec_audit HAVING count(*)>0`);

    const inbox = await copy('travel_inbox', `INSERT INTO travel_inbox(id,source,booking_id,kind,occurred_at,received_at)
      SELECT l.id,l.source,l.booking_id,l.kind,l.occurred_at,l.received_at FROM latest l
      WHERE EXISTS (SELECT 1 FROM travel_bookings b WHERE b.id=l.booking_id) ON CONFLICT(id) DO NOTHING`);
    await copy('mock_supplier_orders', `INSERT INTO mock_supplier_orders SELECT l.* FROM latest l
      WHERE EXISTS (SELECT 1 FROM travel_bookings b WHERE b.id=l.booking_id)
      ON CONFLICT(booking_id) DO UPDATE SET status=EXCLUDED.status`);
    await copy('mock_payment_intents', `INSERT INTO mock_payment_intents SELECT l.* FROM latest l
      WHERE EXISTS (SELECT 1 FROM travel_bookings b WHERE b.id=l.booking_id)
      ON CONFLICT(booking_id) DO UPDATE SET status=EXCLUDED.status,expires_at=EXCLUDED.expires_at`);
    await copy('mock_payment_refunds', `INSERT INTO mock_payment_refunds SELECT l.* FROM latest l
      WHERE EXISTS (SELECT 1 FROM travel_bookings b WHERE b.id=l.booking_id) ON CONFLICT(refund_id) DO NOTHING`);
    await copy('mock_provider_health', `UPDATE mock_provider_health p SET available=l.available FROM latest l WHERE p.provider=l.provider`);
    await copy('mock_booking_faults', `INSERT INTO mock_booking_faults SELECT l.* FROM latest l
      WHERE EXISTS (SELECT 1 FROM travel_bookings b WHERE b.id=l.booking_id)
      ON CONFLICT(booking_id) DO UPDATE SET refund_outage=EXCLUDED.refund_outage`);

    return {
      missingBookings, unappliedApprovals: missingApprovals.rowCount, replayedAudit: audit.rowCount,
      replayedInbox: inbox.rowCount, erasureEntries: replay.sec_erasure_journal.length,
    };
  });
}

export async function restoreSyntheticDatabase({ sourceUrl, targetUrl, file, key, now = new Date() }) {
  const sourceLocation = checkedUrl(sourceUrl);
  const targetLocation = checkedUrl(targetUrl);
  if (!targetPattern.test(targetLocation.pathname) || targetPattern.test(sourceLocation.pathname) ||
      targetLocation.host !== sourceLocation.host || targetLocation.username !== sourceLocation.username) {
    throw new Error('Restore requires a distinct empty target in the same isolated cluster.');
  }
  const source = openDatabase(sourceUrl);
  const started = performance.now();
  let target;
  let clear;
  try {
    const original = await clusterContext(source);
    const backup = await authenticatedBackup(file, key);
    clear = backup.clear;
    if (backup.manifest.cluster !== original.cluster || backup.manifest.database !== original.database) {
      throw new Error('Use the authoritative synthetic source associated with this backup.');
    }
    target = openDatabase(targetUrl);
    const { rowCount: existing } = await target.query(`SELECT 1 FROM pg_class c
      JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' LIMIT 1`);
    if (existing) throw new Error('Restore target must be empty.');
    pgCommand('pg_restore', [
      '--exit-on-error', '--single-transaction', '--no-owner', '--no-privileges', '--dbname', targetLocation.pathname.slice(1),
    ], targetLocation, backup.dump);
    clear.fill(0);
    // Bring a snapshot from an earlier mock build to the current schema while
    // the dedicated restore target is still closed to application traffic.
    await migrate(target);
    const replay = await readReplay(source);
    const counts = await applyReplay(target, replay);
    while (await processInbox(target, now)) {}
    const worker = orderWorker(target, security, { config: mockConfig({ ...process.env, DATABASE_URL: targetUrl }) });
    for (let processed = 0; processed < 1000 && await worker.runOnce(now); processed++) {}
    while (await deliverAuditBatch(target)) {}
    if (!await noteAuditHeartbeat(target, now)) throw new Error('Restore audit sink is unavailable.');
    const drift = await countReconciliationDrift(target);
    await noteBackup(target, new Date(backup.manifest.time));
    const unavailableKeys = await countMissingWrappingKeys(target);
    const ready = drift === 0 && counts.missingBookings === 0 && counts.unappliedApprovals === 0 && unavailableKeys === 0;
    if (ready) await noteRestoreReady(target, replay.snapshot.time);
    return {
      ready, recoveryMs: Math.round(performance.now() - started),
      snapshotToReplayMs: Math.max(0, replay.snapshot.time.getTime() - new Date(backup.manifest.time).getTime()),
      ...counts, reconciliationDrift: drift, unavailableKeys,
    };
  } finally {
    clear?.fill(0);
    await target?.end();
    await source.end();
  }
}
