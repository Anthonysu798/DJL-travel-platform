import { createHmac, timingSafeEqual } from 'node:crypto';
import { transaction } from '../db.mjs';
import { ServiceError } from '../errors.mjs';
import { requireId } from '../modules/bookings/store.mjs';
import { reconcileTarget } from './decisions.mjs';
import { PROVIDER_EVENT_MAX_AGE_MS, SYNTHETIC_WINDOW_MS, WEBHOOK_EVENTS as events, checkEventEnvelope, providerEventEnvelope } from './webhook-events.mjs';

export { PROVIDER_EVENT_MAX_AGE_MS };

// The synthetic callback signature ('djl-mock-webhook-v1'). Local tooling signs fixtures with it.
export function webhookSignature(secret, source, raw) {
  return createHmac('sha256', secret).update('djl-mock-webhook-v1:' + source + ':').update(raw).digest('hex');
}

function syntheticSignatureValid(secret, source, raw, signature) {
  if (!secret || typeof signature !== 'string' || !/^[a-f0-9]{64}$/.test(signature)) return false;
  return timingSafeEqual(Buffer.from(signature, 'hex'), Buffer.from(webhookSignature(secret, source, raw), 'hex'));
}

/**
 * Accept one signed provider callback into the inbox (idempotent by event id).
 * Authenticity: `verify(raw)` is the provider's own check (port verifyWebhook, wired by routes/webhooks.mjs).
 * Without it, local tooling may pass the synthetic `secret` and `signature` instead.
 * @param {import('pg').Pool} database
 * @param {{raw: Buffer|string, source: 'travel'|'payment', body: object, now: Date,
 *   verify?: (raw: Buffer|string) => boolean, secret?: Buffer, signature?: string, maxAgeMs?: number}} input
 *   maxAgeMs: how old the event may be (default five minutes, the synthetic envelope's window). A provider route whose
 *   adapter enforces its own replay window on the signed delivery time passes a longer one, because a provider
 *   redelivers an event with its original creation time. An event from the future is refused either way.
 */
export async function acceptWebhook(database, { raw, signature, secret, source, body, now, verify, maxAgeMs = SYNTHETIC_WINDOW_MS }) {
  if (!events.has(source)) throw new ServiceError('INVALID_SIGNATURE', 401);
  const authentic = typeof verify === 'function' ? verify(raw) === true : syntheticSignatureValid(secret, source, raw, signature);
  if (!authentic) throw new ServiceError('INVALID_SIGNATURE', 401);
  const occurredAt = checkEventEnvelope(body, source, now, maxAgeMs);
  requireId(body.bookingId);
  return transaction(database, async connection => {
    const { rowCount } = await connection.query(
      `INSERT INTO travel_inbox(id,source,booking_id,kind,occurred_at,received_at)
       VALUES($1,$2,$3,$4,$5,$6) ON CONFLICT(id) DO NOTHING`,
      [body.id, source, body.bookingId, body.kind, occurredAt, now]);
    if (!rowCount) {
      const { rows: [prior] } = await connection.query('SELECT * FROM travel_inbox WHERE id=$1', [body.id]);
      if (prior.source !== source || prior.booking_id !== body.bookingId || prior.kind !== body.kind ||
          prior.occurred_at.getTime() !== occurredAt.getTime()) {
        throw new ServiceError('EVENT_CONFLICT', 409);
      }
    }
    return { accepted: true, duplicate: !rowCount };
  });
}

/**
 * Accept one provider callback in the provider's own format (POST /internal/provider-webhooks/{source}).
 * `verify(raw)` is the adapter's verifyWebhook and runs before anything is read from the body; `parse(raw)` is its
 * parseWebhook, which returns the inbox envelope ({id, bookingId, kind, occurredAt}) or null for an event DJL does
 * not act on (acknowledged and dropped, so the provider stops redelivering it).
 * @param {import('pg').Pool} database
 * @param {{raw: Buffer|string, source: 'travel'|'payment', now: Date, verify: (raw: Buffer|string) => boolean,
 *   parse: (raw: Buffer|string) => object|null}} input
 */
export async function acceptProviderWebhook(database, { raw, source, now, verify, parse }) {
  const body = providerEventEnvelope({ raw, source, verify, parse });
  if (!body) return { accepted: false, ignored: true };
  return acceptWebhook(database, { raw, source, body, now, verify: () => true, maxAgeMs: PROVIDER_EVENT_MAX_AGE_MS });
}

export async function processInbox(database, now = new Date()) {
  return transaction(database, async connection => {
    const { rows: [event] } = await connection.query(
      'SELECT * FROM travel_inbox WHERE processed_at IS NULL ORDER BY received_at,id LIMIT 1 FOR UPDATE SKIP LOCKED');
    if (!event) return false;
    // A callback requests reconciliation. The provider's current state remains authoritative.
    const target = reconcileTarget(event);
    await connection.query(
      `UPDATE travel_outbox SET run_after=$3
       WHERE status='pending' AND booking_id=$1 AND kind=$2 AND attempts=0 AND run_after>$3`,
      [target.bookingId, target.jobKind, now]);
    await connection.query('UPDATE travel_inbox SET processed_at=$2 WHERE id=$1', [event.id, now]);
    return true;
  });
}
