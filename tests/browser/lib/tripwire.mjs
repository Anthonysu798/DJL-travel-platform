// Detect any change to rows the QA platform must never touch: every non-qa alias, its passkey,
// and every case, refund request and seeded booking outside qa_<run> organisations.
// Rows created after the first snapshot are ignored (other people may use the stack meanwhile);
// rows that disappeared or changed are reported by key only, never by value.
import { createHash } from 'node:crypto';

const notQaAlias = "alias !~ '^qa_[0-9a-f]{6}_'";
const notQaOrg = "org !~ '^qa_[0-9a-f]{6}$'";

export const protectedQueries = Object.freeze({
  person: `SELECT alias AS key, json_build_array(version, active, role, org, team, grant_until, audience) AS value
    FROM sec_people WHERE ${notQaAlias}`,
  passkey: `SELECT alias AS key, json_build_array(md5(credential_id), sign_count, credential_format) AS value
    FROM sec_passkeys WHERE ${notQaAlias}`,
  case: `SELECT id AS key, json_build_array(assignee, analyst, version, active) AS value FROM sec_cases WHERE ${notQaOrg}`,
  refund_request: `SELECT r.id::text AS key, json_build_array(r.status, r.version, r.checker) AS value
    FROM sec_refund_requests r JOIN sec_cases c ON c.id=r.case_id WHERE c.${notQaOrg}`,
  fixture_booking: `SELECT f.name AS key, json_build_array(b.status, b.version, b.payment_state) AS value
    FROM local_demo_fixtures f JOIN travel_bookings b ON b.id=f.booking_id`,
});

const fingerprint = value => createHash('sha256').update(JSON.stringify(value)).digest('hex');

export async function snapshotProtected(db) {
  const snapshot = new Map();
  for (const [kind, sql] of Object.entries(protectedQueries)) {
    let rows;
    try { ({ rows } = await db.query(sql)); }
    catch (error) {
      if (error.code === '42P01' && kind === 'fixture_booking') continue; // fixtures not seeded on this database
      throw error;
    }
    for (const row of rows) snapshot.set(kind + ':' + row.key, fingerprint(row.value));
  }
  return snapshot;
}

export function compareSnapshots(before, after) {
  const changed = [];
  for (const [key, value] of before) {
    if (!after.has(key)) changed.push({ key, change: 'missing' });
    else if (after.get(key) !== value) changed.push({ key, change: 'modified' });
  }
  return changed;
}

// Keys name synthetic fixture aliases or opaque ids; mask ids so a report never carries them.
export function describeChanges(changes) {
  return changes.map(({ key, change }) => {
    const [kind, ...rest] = key.split(':');
    const id = rest.join(':');
    const safe = /^[0-9a-f-]{20,}$/i.test(id) ? id.slice(0, 4) + '…' : id;
    return `${kind}:${safe} ${change}`;
  });
}
