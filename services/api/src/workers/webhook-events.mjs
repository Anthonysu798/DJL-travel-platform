// The inbox envelope rules shared by the synthetic callback route and the provider route, kept free of the database
// so they can be checked without PostgreSQL. workers/inbox.mjs stores what these accept.
import { ServiceError } from '../errors.mjs';

/** The event kinds each callback source may send. */
export const WEBHOOK_EVENTS = new Map([['travel', new Set(['booking_updated'])], ['payment', new Set(['payment_updated', 'refund_updated'])]]);

/** The synthetic envelope's window, either side of the receiving clock. */
export const SYNTHETIC_WINDOW_MS = 5 * 60_000;

// A provider redelivers an event it could not hand over (Stripe retries for up to three days). Its signature carries
// the delivery time and the adapter's verifyWebhook enforces the replay window on it, so the event's own creation
// time only has to be recent enough to matter: a week.
export const PROVIDER_EVENT_MAX_AGE_MS = 7 * 24 * 60 * 60_000;

/**
 * Checks an envelope's id, kind and time and returns the event time. An event older than `maxAgeMs` (never less
 * than the synthetic window) or more than the synthetic window in the future is INVALID_EVENT.
 */
export function checkEventEnvelope(body, source, now, maxAgeMs = SYNTHETIC_WINDOW_MS) {
  const occurredAt = new Date(body?.occurredAt);
  if (typeof body?.id !== 'string' || !/^[\w-]{3,80}$/.test(body.id) || !WEBHOOK_EVENTS.get(source)?.has(body.kind) ||
      typeof body.occurredAt !== 'string' || !Number.isFinite(occurredAt.getTime()) ||
      occurredAt.getTime() - now.getTime() > SYNTHETIC_WINDOW_MS ||
      now.getTime() - occurredAt.getTime() > Math.max(maxAgeMs, SYNTHETIC_WINDOW_MS)) {
    throw new ServiceError('INVALID_EVENT', 400);
  }
  return occurredAt;
}

/**
 * A provider callback in the provider's own format: `verify(raw)` (the adapter's verifyWebhook) runs before anything
 * is read from the body, then `parse(raw)` (its parseWebhook) gives the inbox envelope, or null for an event DJL does
 * not act on. Returns the envelope or null; a bad signature is INVALID_SIGNATURE, an unreadable event INVALID_EVENT.
 * @param {{raw: Buffer|string, source: string, verify: (raw: Buffer|string) => boolean, parse: (raw: Buffer|string) => object|null}} input
 * @returns {{id: string, bookingId: string, kind: string, occurredAt: string}|null}
 */
export function providerEventEnvelope({ raw, source, verify, parse }) {
  if (!WEBHOOK_EVENTS.has(source) || typeof verify !== 'function' || verify(raw) !== true) throw new ServiceError('INVALID_SIGNATURE', 401);
  let event;
  try {
    event = parse(raw);
  } catch {
    throw new ServiceError('INVALID_EVENT', 400);
  }
  if (event === null || event === undefined) return null;
  if (typeof event !== 'object') throw new ServiceError('INVALID_EVENT', 400);
  return { id: event.id, bookingId: event.bookingId, kind: event.kind, occurredAt: event.occurredAt };
}
