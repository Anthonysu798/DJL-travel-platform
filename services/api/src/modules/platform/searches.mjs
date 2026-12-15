import { randomUUID } from 'node:crypto';
import { ServiceError, unavailable } from '../../errors.mjs';
import { assertTravelWindow } from '../../validation/dates.mjs';
import { invalid, recordId, requiredString, strictFields } from '../../validation/schema.mjs';

function check(condition, field) {
  if (!condition) throw invalid('INVALID_REQUEST', 'Check the search details.', field);
}

function windowDates(start, end, now) {
  assertTravelWindow({ start, end, now });
  if (end !== undefined) check(end > start, 'endDate');
}

function party(value) {
  check(Number.isInteger(value) && value >= 1 && value <= 9, 'guests');
  return value;
}

export function historyInput(body, now) {
  strictFields(body, ['vertical', 'place', 'start', 'end', 'party', 'startTime', 'endTime']);
  const { vertical, start, end, startTime, endTime } = body;
  check(['hotel', 'flight', 'car'].includes(vertical), 'vertical');
  const place = requiredString(body.place, { field: 'place', min: 1, max: 100 });
  windowDates(start, end, now);
  for (const time of [startTime, endTime]) {
    if (time !== undefined) check(vertical === 'car' && typeof time === 'string' && /^([01]\d|2[0-3]):[0-5]\d$/.test(time), 'startTime');
  }
  if (body.party !== undefined) party(body.party);
  return { vertical, place, start, end, party: body.party, startTime, endTime };
}

export function watchInput(body, now) {
  strictFields(body, ['origin', 'destination', 'startDate', 'endDate', 'guests', 'cabin']);
  const { origin, destination, startDate, endDate, guests, cabin } = body;
  for (const airport of [origin, destination]) check(typeof airport === 'string' && /^[A-Z]{3}$/.test(airport), 'origin');
  check(origin !== destination, 'destination');
  check(['economy', 'premium_economy', 'business'].includes(cabin), 'cabin');
  windowDates(startDate, endDate, now);
  party(guests);
  return { origin, destination, startDate, endDate, guests, cabin };
}

export async function preferences(c, { owner, method, body, now }) {
  if (method === 'PUT') {
    check(typeof body.syncHistory === 'boolean', 'syncHistory');
    if (body.syncHistory) {
      await c.query('INSERT INTO platform_history_consent(owner_id,consented_at) VALUES($1,$2) ON CONFLICT DO NOTHING', [owner, now]);
    } else {
      await c.query('DELETE FROM platform_history_consent WHERE owner_id=$1', [owner]);
    }
  }
  const { rowCount } = await c.query('SELECT 1 FROM platform_history_consent WHERE owner_id=$1', [owner]);
  return { syncHistory: rowCount === 1 };
}

export function decryptSearch(security, owner, field, { id, fields }) {
  return JSON.parse(security.decryptField({ recordId: owner + ':' + id, field, envelope: fields }));
}

// Bounded, encrypted lists. The route locks the traveler for edits, including
// consent revocation. Compare the few stored records in memory instead of
// leaving dictionary-searchable hashes of routes or destinations on disk.
export async function searches(c, { history, owner, method, id, body, now, security }) {
  const table = history ? 'platform_history' : 'platform_fare_watches';
  const field = history ? 'history' : 'fareWatch';
  const order = history ? 'position DESC' : 'created_at DESC,id DESC';
  if (method === 'DELETE') {
    if (id) {
      const { rowCount } = await c.query(`DELETE FROM ${table} WHERE owner_id=$1 AND id=$2`, [owner, recordId(id)]);
      if (!rowCount) throw unavailable();
    } else if (history) await c.query('DELETE FROM platform_history WHERE owner_id=$1', [owner]);
  }
  const { rows } = await c.query(`SELECT id,fields FROM ${table} WHERE owner_id=$1 AND expires_at>$2 ORDER BY ${order}`, [owner, now]);
  const items = rows.map(row => ({ id: row.id, ...decryptSearch(security, owner, field, row) }));
  if (method !== 'POST') return { items };

  const input = body;
  if (history && !(await preferences(c, { owner })).syncHistory) {
    throw new ServiceError('ACTION_DENIED', 403, 'Turn on search history sync before saving a search.');
  }
  const same = items.findIndex(({ id, ...stored }) =>
    JSON.stringify(stored).toLowerCase() === JSON.stringify(input).toLowerCase());
  if (!history && same >= 0) return { items };
  if (!history && items.length >= 20) throw new ServiceError('INVALID_REQUEST', 400, 'Remove a fare watch before adding another.');
  if (history && (same >= 0 || items.length >= 5)) {
    const [old] = items.splice(same < 0 ? items.length - 1 : same, 1);
    await c.query('DELETE FROM platform_history WHERE owner_id=$1 AND id=$2', [owner, old.id]);
  }
  const key = randomUUID();
  const fields = security.encryptField({ recordId: owner + ':' + key, field, value: JSON.stringify(input) });
  // The local calendar day has passed everywhere by the following noon UTC.
  const expires = history ? new Date(Math.min(+now+90*86400000,Date.parse(input.start)+36*3600_000))
    : new Date(Date.parse(input.startDate));
  if (history) {
    await c.query('INSERT INTO platform_history(id,owner_id,fields,expires_at) VALUES ($1,$2,$3,$4)', [key, owner, fields, expires]);
  } else {
    await c.query(`INSERT INTO platform_fare_watches(id,owner_id,fields,expires_at,created_at,next_check)
      VALUES ($1,$2,$3,$4,$5,$5)`, [key, owner, fields, expires, now]);
  }
  return { items: [{ id: key, ...input }, ...items] };
}
