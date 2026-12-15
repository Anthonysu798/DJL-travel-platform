import { createHash, randomBytes } from 'node:crypto';
import { ServiceError, unavailable } from '../../errors.mjs';
import { createRateLimiter } from '../../security/rate-limit.mjs';
import { requestSource, tooManyRequests } from '../../security/throttle.mjs';

const guestLimit = createRateLimiter({ max: 30, windowMs: 60_000 });
const digest = token => createHash('sha256').update(token).digest();
const expiry = now => new Date(+now + 90 * 86400_000);
const denied = () => new ServiceError('SESSION_UNAVAILABLE', 401, 'This guest session is unavailable.');

export async function createGuest(database, request, config, now) {
  const decision = guestLimit.take(requestSource(request, config), now);
  if (!decision.allowed) throw tooManyRequests(decision.retryAfterSeconds);
  const token = randomBytes(32).toString('hex');
  const expiresAt = expiry(now);
  await database.query('INSERT INTO platform_guests(digest,expires_at) VALUES ($1,$2)', [digest(token), expiresAt]);
  return { token, expiresAt: expiresAt.toISOString() };
}

// Keep the guest locked until the whole mutation commits. A write racing a
// merge is either included in that merge or denied after its token is spent.
export async function lockGuest(c, request, now, mergeOwner) {
  const token = request.headers?.['x-djl-guest'];
  if (typeof token !== 'string' || !/^[0-9a-f]{64}$/.test(token)) throw denied();
  const { rows: [row] } = await c.query(
    'SELECT id,merged_into FROM platform_guests WHERE digest=$1 AND expires_at>$2 FOR UPDATE',
    [digest(token), now]);
  if (!row || (row.merged_into && row.merged_into !== mergeOwner)) throw denied();
  if (!mergeOwner) await c.query('UPDATE platform_guests SET expires_at=greatest(expires_at,$2) WHERE id=$1', [row.id, expiry(now)]);
  return row;
}

export async function favorites(c, { owner, guest, method, dest, now }) {
  if (method === 'POST' && !guest.merged_into) {
    await c.query(`INSERT INTO platform_favorites(owner_id,destination_id,created_at)
      SELECT $1,f.destination_id,f.created_at FROM platform_favorites f
      JOIN destinations d ON d.id=f.destination_id AND d.active WHERE f.guest_id=$2
      ON CONFLICT DO NOTHING`, [owner, guest.id]);
    await c.query('DELETE FROM platform_favorites WHERE guest_id=$1', [guest.id]);
    // Keep only a short-lived tombstone to make retries safe after response loss.
    await c.query(`UPDATE platform_guests SET merged_into=$1,expires_at=least(expires_at,$3::timestamptz+interval '1 day')
      WHERE id=$2`, [owner, guest.id, now]);
  }
  const keys = [owner ?? null, owner ? null : guest.id];
  const scope = '(owner_id=$1 OR guest_id=$2)';
  if (method === 'PUT') {
    const { rowCount } = await c.query('SELECT id FROM destinations WHERE id=$1 AND active FOR SHARE', [dest]);
    if (!rowCount) throw unavailable();
    await c.query(`INSERT INTO platform_favorites(owner_id,guest_id,destination_id,created_at)
      VALUES ($1,$2,$3,$4) ON CONFLICT DO NOTHING`, [...keys, dest, now]);
  } else if (method === 'DELETE') {
    await c.query(`DELETE FROM platform_favorites WHERE ${scope} AND destination_id=$3`, [...keys, dest]);
  }
  const { rows } = await c.query(`SELECT f.destination_id AS id FROM platform_favorites f
    JOIN destinations d ON d.id=f.destination_id AND d.active
    WHERE ${scope} ORDER BY f.created_at DESC,f.destination_id`, keys);
  return { items: rows.map(({ id }) => ({ domain: 'travel', type: 'destination', id })) };
}
