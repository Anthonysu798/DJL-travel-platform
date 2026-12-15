import { cancelBody, cancellationQuoteBody, tripsQuery } from '../validation/requests.mjs';

const tripPath = /^\/v1\/trips\/([^/]+)(?:\/(receipt|cancellation-quote|cancel))?$/;

/** How long a trip view waits for the supplier's cancellation terms before it is returned without them. */
export const cancellationDeadlineMs = 1500;

const TIMED_OUT = Symbol('timed out');

function warn(log, code, reason) {
  try {
    log?.warn?.(code, { reason });
  } catch {
    // Logging never fails a trip view.
  }
}

/**
 * The trip view carries the cancellation tier in force now as details.cancellation, so a trip in a car's late window
 * does not read as if the (past) free-cancellation deadline still applied. Best effort and bounded: every GET
 * /v1/trips/:id and /receipt asks the supplier for its terms, so the call gets `deadlineMs` (an AbortSignal is passed
 * down to the supplier). On a timeout, a provider error or no terms, details.cancellation is omitted (never invented)
 * and a safe code is logged: TRIP_CANCELLATION_TIMEOUT or TRIP_CANCELLATION_UNAVAILABLE. The trip itself never
 * fails or waits longer because of the supplier.
 * @param {{cancellationStatus?: Function}} servicing
 * @param {{deadlineMs?: number, log?: {warn: (code: string, fields?: object) => void}}} [options]
 */
export async function withCancellation(servicing, trip, ownerId, tripId, now, { deadlineMs = cancellationDeadlineMs, log } = {}) {
  if (typeof servicing?.cancellationStatus !== 'function' || !trip?.details || typeof trip.details !== 'object') return trip;
  const controller = new AbortController();
  let timer;
  const deadline = new Promise(resolve => {
    timer = setTimeout(() => {
      controller.abort(new DOMException('The supplier did not answer in time.', 'TimeoutError'));
      resolve(TIMED_OUT);
    }, deadlineMs);
  });
  let failed = false;
  const status = Promise.resolve()
    .then(() => servicing.cancellationStatus(ownerId, tripId, now, { signal: controller.signal }))
    .catch(() => { failed = true; return undefined; });
  let cancellation;
  try {
    cancellation = await Promise.race([status, deadline]);
  } finally {
    clearTimeout(timer);
  }
  if (cancellation === TIMED_OUT) {
    warn(log, 'TRIP_CANCELLATION_TIMEOUT', 'deadline');
    return trip;
  }
  if (!cancellation) {
    warn(log, 'TRIP_CANCELLATION_UNAVAILABLE', failed ? 'error' : 'provider');
    return trip;
  }
  return { ...trip, details: { ...trip.details, cancellation } };
}

// My Trips: list, detail/receipt, cancellation quote and cancellation. Owner-scoped throughout.
export function tripRoutes({ security, database, bookings, servicing, log, cancellationDeadline = cancellationDeadlineMs }) {
  const cancellationOptions = { deadlineMs: cancellationDeadline, log };
  const traveler = (request, now) => security.authenticate({ request, database, audience: 'traveler', now });
  return async function trips({ request, method, path, query, body, now }) {
    if (method === 'GET' && path === '/v1/trips') {
      const owner = await traveler(request, now);
      const { cursor, limit } = tripsQuery(query);
      return { status: 200, body: await bookings.list(owner.id, cursor, limit) };
    }
    const trip = tripPath.exec(path);
    if (!trip) return null;
    const [, tripId, action] = trip;
    const owner = await traveler(request, now);
    if (method === 'GET' && (!action || action === 'receipt')) {
      return { status: 200, body: await withCancellation(servicing, await bookings.trip(owner.id, tripId), owner.id, tripId, now, cancellationOptions) };
    }
    if (method === 'POST' && action === 'cancellation-quote') {
      cancellationQuoteBody(body);
      return { status: 201, body: await servicing.quote(owner.id, tripId, now) };
    }
    if (method === 'POST' && action === 'cancel') {
      const { quoteId } = cancelBody(body);
      return { status: 202, body: await withCancellation(servicing, await servicing.cancel(owner.id, tripId, quoteId, now), owner.id, tripId, now, cancellationOptions) };
    }
    return null;
  };
}
