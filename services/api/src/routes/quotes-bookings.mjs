import { loseArmedResponse } from '../integrations/travel/response-loss.mjs';
import { externalTravel } from '../modules/providers.mjs';
import { purchaseBody, quoteBody } from '../validation/requests.mjs';

// POST /v1/quotes and POST /v1/bookings. Travelers authenticate before their body is examined.
// With a sandbox or live supplier, quoted offer ids are the supplier's (<kind>-<reference>) and the synthetic
// transport fixture (a lost purchase response armed in mock_response_loss) never runs.
export function quoteBookingRoutes({ security, database, bookings, config }) {
  const external = externalTravel(config);
  const traveler = (request, now) => security.authenticate({ request, database, audience: 'traveler', now });
  return async function quotesAndBookings({ request, method, path, body, now }) {
    if (method !== 'POST') return null;
    if (path === '/v1/quotes') {
      const owner = await traveler(request, now);
      return { status: 201, body: await bookings.quote(owner.id, quoteBody(body, now, { external }), now) };
    }
    if (path === '/v1/bookings') {
      const owner = await traveler(request, now);
      const trip = await bookings.purchase(owner.id, purchaseBody(body), request.headers['idempotency-key'], now);
      return { status: 202, body: trip, dropResponse: external ? false : await loseArmedResponse(database, owner.id, trip.id, now) };
    }
    return null;
  };
}
