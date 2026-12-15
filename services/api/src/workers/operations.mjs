import { lookupPostedRefund } from '../modules/providers.mjs';

const marker = `INSERT INTO mock_operation_markers(kind,observed_at) VALUES($1,$2)
  ON CONFLICT(kind) DO UPDATE SET observed_at=EXCLUDED.observed_at`;

export async function noteBackup(database, now) {
  await database.query(marker, ['backup_completed', now]);
}

export async function noteRestoreReady(database, now) {
  await database.query(marker, ['restore_ready', now]);
}

export async function assertRestoreReady(database, databaseUrl) {
  if (!new URL(databaseUrl).pathname.startsWith('/djl_mock_restore_')) return;
  const table = await database.query("SELECT to_regclass('mock_operation_markers') AS name");
  if (table.rows[0].name) {
    const ready = await database.query("SELECT 1 FROM mock_operation_markers WHERE kind='restore_ready'");
    if (ready.rowCount) return;
  }
  throw new Error('Complete isolated restore reconciliation before opening the restored views.');
}

/**
 * Records the audit heartbeat while the audit sink is available. Without a sink (or with the synthetic one) the
 * synthetic sink state decides, as before; another sink answers available() itself (the unconfigured production
 * sink never does, so the heartbeat stays missing).
 */
export async function noteAuditHeartbeat(database, now, sink) {
  if (sink && sink.id !== 'mock') {
    if (!await sink.available()) return false;
    await database.query(marker, ['audit_heartbeat', now]);
    return true;
  }
  const result = await database.query(`INSERT INTO mock_operation_markers(kind,observed_at)
    SELECT 'audit_heartbeat',$1 FROM mock_audit_sink_state WHERE singleton AND available
    ON CONFLICT(kind) DO UPDATE SET observed_at=EXCLUDED.observed_at`, [now]);
  return result.rowCount === 1;
}

// Count drift only once an order or refund claims a settled state, or after an
// upstream effect lacks any pending reconciliation job. Pending work is
// tracked separately with its own age threshold.
//
// Mock mode (both ports synthetic, or no providers given): the synthetic ledgers are read directly, exactly as
// before. Any other mode asks the selected adapters instead (lookupDrift below): the mock_* tables say nothing about
// a sandbox or live provider.
export async function countReconciliationDrift(database, { providers, modes } = {}) {
  if (providers && !allMock(modes)) return (await lookupDrift(database, providers)).mismatches;
  return syntheticDrift(database);
}

const allMock = modes => (modes?.travel ?? 'mock') === 'mock' && (modes?.payments ?? 'mock') === 'mock';

async function syntheticDrift(database) {
  const { rows: [counts] } = await database.query(`
    SELECT (
      (SELECT count(*) FROM travel_bookings b
       LEFT JOIN mock_supplier_orders s ON s.booking_id=b.id
       LEFT JOIN mock_payment_intents p ON p.booking_id=b.id
       WHERE ((b.status IN ('confirmed','ticketed')) AND
          (s.status IS DISTINCT FROM 'accepted' OR p.status IS DISTINCT FROM 'captured'))
       OR (b.status='cancelled' AND s.status IS DISTINCT FROM 'cancelled')
       OR (b.payment_state IN ('captured','refunded') AND
          (p.status IS DISTINCT FROM 'captured' OR p.amount_minor IS DISTINCT FROM b.total_minor OR p.currency IS DISTINCT FROM b.currency))
       OR (s.status='accepted' AND b.supplier_state NOT IN ('accepted','cancelled') AND NOT EXISTS
          (SELECT 1 FROM travel_outbox o WHERE o.booking_id=b.id AND o.kind='fulfill' AND o.status IN ('pending','review'))))
      + (SELECT count(*) FROM travel_refunds r FULL JOIN mock_payment_refunds p ON p.refund_id=r.id
         WHERE (r.status='settled' AND
            (p.booking_id IS DISTINCT FROM r.booking_id OR p.amount_minor IS DISTINCT FROM r.amount_minor OR p.currency IS DISTINCT FROM r.currency))
         OR (p.refund_id IS NOT NULL AND (r.id IS NULL OR r.status='rejected'))
         OR (p.refund_id IS NOT NULL AND r.status IN ('pending','review') AND NOT EXISTS
            (SELECT 1 FROM travel_outbox o WHERE o.refund_id=r.id AND o.status IN ('pending','review'))))
      + (SELECT count(*) FROM mock_supplier_orders p WHERE NOT EXISTS (SELECT 1 FROM travel_bookings b WHERE b.id=p.booking_id))
      + (SELECT count(*) FROM mock_payment_intents p WHERE p.status='captured'
         AND NOT EXISTS (SELECT 1 FROM travel_bookings b WHERE b.id=p.booking_id))
    )::int AS mismatches`);
  return counts.mismatches;
}

// How many of the most recent bookings and refunds one lookup pass checks with the providers. Each booking costs one
// supplier and one payment lookup, so the pass is bounded and runs at most every lookupIntervalMs (operationMonitor).
export const LOOKUP_DRIFT_SAMPLE = 20;

const lookupOrNull = async run => {
  try {
    return { value: await run() };
  } catch {
    return { failed: true };
  }
};

/**
 * Drift from provider lookups (sandbox and live modes): the same rules as the synthetic SQL, applied to the latest
 * bookings and refunds and to what travel.lookup, payments.lookup and payments.lookupRefund report for them by DJL
 * reference. A lookup that fails is not drift; it is counted in `unavailable` and the booking is checked next pass.
 * Provider records DJL has no row for (orphans) cannot be found by DJL reference; finding them needs the provider's
 * own reports (settlement reconciliation, docs/operations/go-live-checklist.md).
 * @param {import('pg').Pool} database
 * @param {{travel: import('../integrations/ports.mjs').TravelSupplier, payments: import('../integrations/ports.mjs').PaymentProvider}} providers
 * @returns {Promise<{mismatches: number, unavailable: number, checked: number}>}
 */
export async function lookupDrift(database, providers, { sample = LOOKUP_DRIFT_SAMPLE } = {}) {
  const { rows: bookings } = await database.query(`
    SELECT b.id,b.status,b.supplier_state,b.payment_state,b.total_minor,b.currency,
      EXISTS (SELECT 1 FROM travel_outbox o WHERE o.booking_id=b.id AND o.kind='fulfill' AND o.status IN ('pending','review')) AS fulfill_open
    FROM travel_bookings b ORDER BY b.created_at DESC,b.id DESC LIMIT $1`, [sample]);
  const { rows: refunds } = await database.query(`
    SELECT r.id,r.booking_id,r.status,r.amount_minor,r.currency,
      EXISTS (SELECT 1 FROM travel_outbox o WHERE o.refund_id=r.id AND o.status IN ('pending','review')) AS job_open
    FROM travel_refunds r ORDER BY r.created_at DESC,r.id DESC LIMIT $1`, [sample]);
  let mismatches = 0;
  let unavailable = 0;
  for (const booking of bookings) {
    const order = await lookupOrNull(() => providers.travel.lookup({ bookingId: booking.id }));
    const intent = await lookupOrNull(() => providers.payments.lookup({ bookingId: booking.id }));
    if (order.failed || intent.failed) {
      unavailable += 1;
      continue;
    }
    const s = order.value ?? null;
    const p = intent.value ?? null;
    const settled = ['confirmed', 'ticketed'].includes(booking.status);
    if ((settled && (s?.status !== 'accepted' || p?.status !== 'captured')) ||
        (booking.status === 'cancelled' && s?.status !== 'cancelled') ||
        (['captured', 'refunded'].includes(booking.payment_state) &&
          (p?.status !== 'captured' || p.amountMinor !== booking.total_minor || p.currency !== booking.currency)) ||
        (s?.status === 'accepted' && !['accepted', 'cancelled'].includes(booking.supplier_state) && !booking.fulfill_open)) {
      mismatches += 1;
    }
  }
  if (typeof providers.payments.lookupRefund === 'function') {
    for (const refund of refunds) {
      const result = await lookupOrNull(() => lookupPostedRefund(providers.payments, refund.id, refund.booking_id));
      if (result.failed) {
        unavailable += 1;
        continue;
      }
      const p = result.value ?? null;
      if ((refund.status === 'settled' &&
            (p?.bookingId !== refund.booking_id || p.amountMinor !== refund.amount_minor || p.currency !== refund.currency)) ||
          (p && refund.status === 'rejected') ||
          (p && ['pending', 'review'].includes(refund.status) && !refund.job_open)) {
        mismatches += 1;
      }
    }
  }
  return { mismatches, unavailable, checked: bookings.length + refunds.length };
}

export async function countMissingWrappingKeys(database, environment = process.env) {
  const result = await database.query(`
    SELECT fields->'name'->>'version' AS version FROM sec_accounts WHERE fields ? 'name'
    UNION SELECT fields->'email'->>'version' FROM sec_accounts WHERE fields ? 'email'
    UNION SELECT traveler_fields->'passengerName'->>'version' FROM travel_bookings WHERE traveler_fields ? 'passengerName'
    UNION SELECT traveler_fields->'contactEmail'->>'version' FROM travel_bookings WHERE traveler_fields ? 'contactEmail'
    UNION SELECT traveler_fields->'paymentMethodRef'->>'version' FROM travel_bookings WHERE traveler_fields ? 'paymentMethodRef'
    UNION SELECT traveler_fields->'supplierTravelers'->>'version' FROM travel_bookings WHERE traveler_fields ? 'supplierTravelers'
    UNION SELECT envelope->>'version' FROM sec_notes`);
  const active = environment.DJL_KEY_VERSION ?? 'v1';
  const versions = new Set([active, ...result.rows.map(row => row.version)]);
  return [...versions].filter(version => {
    if (typeof version !== 'string' || !/^v[1-9][0-9]*$/.test(version)) return true;
    const key = version === 'v1' ? environment.DJL_MOCK_KEY : environment['DJL_MOCK_KEY_' + version.toUpperCase()];
    return typeof key !== 'string' || !/^[a-f0-9]{64}$/i.test(key);
  }).length;
}

/**
 * @param {{drift?: () => Promise<number>}} [options] drift: how reconciliation drift is counted (default: the
 *   synthetic ledgers, countReconciliationDrift(database)); operationMonitor passes the provider lookup pass in
 *   sandbox and live modes.
 */
export async function operationSignals(database, now = new Date(), environment = process.env, { drift: countDrift } = {}) {
  const { rows: [counts] } = await database.query(
    `SELECT
       (SELECT count(*)::int FROM travel_bookings WHERE status IN ('pending','cancellation_pending')
          AND created_at <= $1::timestamptz - interval '2 minutes' AND
          (status='pending' OR EXISTS (SELECT 1 FROM travel_booking_history h WHERE h.booking_id=travel_bookings.id
            AND h.event_code='CANCELLATION_ACCEPTED' AND h.created_at <= $1::timestamptz - interval '2 minutes'))) AS aging_orders,
       (SELECT count(*)::int FROM travel_refunds WHERE status IN ('pending','review')
          AND created_at <= $1::timestamptz - interval '2 minutes') AS aging_refunds,
       (SELECT count(*)::int FROM travel_bookings b JOIN travel_quotes q ON q.id=b.quote_id
          WHERE b.status='held' AND q.expires_at <= $1::timestamptz + interval '5 minutes') AS expiring_holds,
       (SELECT count(*)::int FROM travel_outbox WHERE status='review') AS retries_exhausted,
       (SELECT count(*)::int FROM sec_audit WHERE outcome='deny'
          AND recorded_at BETWEEN $1::timestamptz - interval '1 minute' AND $1) AS recent_denials,
       (SELECT observed_at FROM mock_operation_markers WHERE kind='audit_heartbeat') AS audit_heartbeat,
       (SELECT observed_at FROM mock_operation_markers WHERE kind='backup_completed') AS backup_completed`, [now]);
  const fresh = (value, milliseconds) => value && (now.getTime() - value.getTime() <= milliseconds);
  const drift = countDrift ? await countDrift() : await countReconciliationDrift(database);
  const keys = await countMissingWrappingKeys(database, environment);
  return [
    ['ORDERS_AGING', counts.aging_orders],
    ['REFUNDS_AGING', counts.aging_refunds],
    ['HOLDS_NEAR_EXPIRY', counts.expiring_holds],
    ['RECONCILIATION_DRIFT', drift],
    ['OPERATIONS_NEED_REVIEW', counts.retries_exhausted],
    ['AUDIT_HEARTBEAT_MISSING', fresh(counts.audit_heartbeat, 60_000) ? 0 : 1],
    ['DENIED_ACCESS_SPIKE', counts.recent_denials >= 8 ? counts.recent_denials : 0],
    ['WRAPPING_KEY_UNAVAILABLE', keys],
    ['BACKUP_LAGGING', fresh(counts.backup_completed, 24 * 60 * 60_000) ? 0 : 1],
  ].filter(([, count]) => count > 0).map(([code, count]) => ({ code, count }));
}

/**
 * @param {{providers?: {travel: object, payments: object}, modes?: Record<string, string>, lookupIntervalMs?: number}} [options]
 *   providers and modes (config/providers.mjs providerModes): in sandbox or live mode, drift comes from provider
 *   lookups, refreshed at most every lookupIntervalMs (default five minutes) so the monitor's 15-second loop does not
 *   spend the provider's rate limit; the last count is reported in between. Mock mode reads the synthetic ledgers
 *   on every tick, as before.
 */
export function operationMonitor(database, logger = console, { providers, modes, lookupIntervalMs = 5 * 60_000 } = {}) {
  const last = new Map();
  let lookups = null;
  const drift = providers && !allMock(modes) ? async now => {
    if (!lookups || now.getTime() - lookups.at >= lookupIntervalMs) {
      lookups = { at: now.getTime(), count: (await lookupDrift(database, providers)).mismatches };
    }
    return lookups.count;
  } : null;
  return async now => {
    const active = await operationSignals(database, now, process.env, drift ? { drift: () => drift(now) } : {});
    const activeCodes = new Set(active.map(signal => signal.code));
    for (const code of last.keys()) if (!activeCodes.has(code)) last.delete(code);
    for (const signal of active) {
      if (!last.has(signal.code) || now.getTime() - last.get(signal.code) >= 5 * 60_000) {
        logger.warn(JSON.stringify(signal));
        last.set(signal.code, now.getTime());
      }
    }
  };
}
