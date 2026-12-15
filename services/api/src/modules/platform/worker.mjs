import { randomUUID } from 'node:crypto';
import { transaction } from '../transaction.mjs';
import { catalogPageOf } from '../catalog/page.mjs';
import { catalogQuery } from '../../validation/requests.mjs';
import { decryptSearch } from './searches.mjs';

const hour = 3600_000;

// Retain the last valid observation on an empty or failed check. Rebase on
// a currency change, never comparing or converting unlike units.
export function observation(offers, previous, now) {
  const amounts = offers.filter(item => Number.isSafeInteger(item.totalMinor) && item.totalMinor > 0 &&
    typeof item.currency === 'string' && /^[A-Z]{3}$/.test(item.currency));
  const unit = amounts.find(item => item.currency === previous.currency)?.currency ?? amounts[0]?.currency;
  if (!unit) return null;
  const lowest = amounts.reduce((best, item) => item.currency === unit ? Math.min(best, item.totalMinor) : best, Infinity);
  const direction = lowest < Number(previous.observed_minor) ? 'dropped' : 'raised';
  const changed = unit === previous.currency && previous.observed_minor != null &&
    BigInt(Math.abs(lowest - Number(previous.observed_minor))) * 100n >= BigInt(previous.observed_minor) * 5n;
  return { currency: unit, totalMinor: lowest,
    direction, notify: changed && (!previous.notified_at || +now - +previous.notified_at >= 24 * hour) };
}

// One atomic claim, then no database locks or connections while calling the
// selected travel port. A worker that crashes leaves a reclaimable lease.
// A deleted watch or a superseded claim cannot publish a late response.
export async function checkFareWatch({ database, providers, security, now }) {
  const lease = randomUUID();
  const { rows: [row] } = await database.query(`WITH due AS (
    SELECT w.id FROM platform_fare_watches w JOIN sec_people p ON p.alias=w.owner_id
    WHERE p.active AND p.audience='traveler' AND w.next_check<=$1 AND w.expires_at>$1
    ORDER BY w.next_check,w.id LIMIT 1 FOR UPDATE OF w SKIP LOCKED
  ) UPDATE platform_fare_watches w SET lease=$2,next_check=$1::timestamptz+interval '2 minutes'
    FROM due WHERE w.id=due.id RETURNING w.*`, [now, lease]);
  if (!row) return false;
  let observed;
  try {
    const input = decryptSearch(security, row.owner_id, 'fareWatch', row);
    const query = catalogQuery('flight', { ...input, guests: String(input.guests), sort: 'price', limit: '50' }, now);
    const found = await providers.travel.search('flight', query, { now, signal: AbortSignal.timeout(8000) });
    observed = observation(catalogPageOf('flight', found, query, { now }).items, row, now);
  } catch {
    // Never invent a price or include supplier payloads in worker errors.
    await database.query(`UPDATE platform_fare_watches SET lease=NULL,next_check=$3
      WHERE id=$1 AND lease=$2`, [row.id, lease, new Date(+now + 6 * hour)]);
    throw new Error('FARE_CHECK_UNAVAILABLE');
  }
  await transaction(database, async c => {
    const { rowCount } = await c.query(`UPDATE platform_fare_watches SET lease=NULL,
      next_check=$3::timestamptz+interval '6 hours',
      observed_minor=coalesce($4,observed_minor),currency=coalesce($5,currency),
      notified_at=CASE WHEN $6 THEN $3 ELSE notified_at END WHERE id=$1 AND lease=$2`,
    [row.id, lease, now, observed?.totalMinor, observed?.currency, observed?.notify ?? false]);
    if (rowCount && observed?.notify) {
      await c.query(`INSERT INTO traveler_notifications(owner_id,event_key,kind,target_id,state,amount_minor,currency,created_at)
        VALUES ($1,$2,'fare',$3,$7,$4,$5,$6) ON CONFLICT DO NOTHING`,
      [row.owner_id, 'fare:' + row.id + ':' + now.toISOString(), row.id, observed.totalMinor, observed.currency, now, observed.direction]);
    }
  });
  return true;
}

export async function expirePlatformRows(database, now) {
  for (const table of ['platform_guests', 'platform_history', 'platform_fare_watches']) {
    await database.query(`DELETE FROM ${table} WHERE id IN (SELECT id FROM ${table}
      WHERE expires_at<=$1 ORDER BY expires_at LIMIT 500 FOR UPDATE SKIP LOCKED)`, [now]);
  }
}
