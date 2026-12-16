// Every route the API serves, as method and path template ({id} and {source} are path parameters).
//
// The route modules in this folder (and security/** for identity and staff) match requests themselves; this table
// is the registry they are checked against. tests/unit/api/route-table.test.mjs proves, through the real HTTP
// handler, that:
//   - the table equals the published contract (packages/contracts/openapi.json) plus the routes marked
//     `contract: false`, so a route cannot be added to either side alone;
//   - every entry is served by apiRoutes() and no other method on its path succeeds;
//   - every entry refuses an oversize query with 400 INVALID_QUERY (PM decision 33), and every entry with a body
//     refuses an unknown field with 400 and a body over its limit with 413 (16 KiB; 256 KiB for the provider webhook
//     route, http/body.mjs bodyLimitFor).
// Add a route here, in the contract (or with contract: false and a reason) and in its module together.
//
// body: the route reads a JSON request body. auth: who may call it ('none', 'traveler', 'staff', or 'session' for
// either audience); an identity route may also open a session.

const route = (method, path, { body = false, auth = 'none', contract = true, reason } = {}) =>
  Object.freeze({ method, path, body, auth, contract, ...(reason ? { reason } : {}) });

export const routeTable = Object.freeze([
  // Probes (routes/health.mjs).
  route('GET', '/health'),
  route('GET', '/healthz', { contract: false, reason: 'alias of /health kept for existing callers' }),
  route('GET', '/livez'),
  route('GET', '/readyz'),

  // Identity, account and traveler sign-up (security/core.mjs, security/travelers.mjs, security/passkeys.mjs).
  route('POST', '/v1/session/challenge', { body: true }),
  route('POST', '/v1/session/enroll', { body: true }),
  route('POST', '/v1/session', { body: true }),
  route('GET', '/v1/session', { auth: 'session' }),
  route('DELETE', '/v1/session', { auth: 'session' }),
  route('POST', '/v1/session/step-up', { body: true, auth: 'staff' }),
  route('POST', '/v1/session/password', { body: true }),
  route('POST', '/v1/travelers', { body: true }),
  route('GET', '/v1/account/authenticator', { auth: 'traveler' }),
  route('POST', '/v1/account/authenticator', { body: true, auth: 'traveler' }),
  route('GET', '/v1/account', { auth: 'traveler' }),
  route('PUT', '/v1/account', { body: true, auth: 'traveler' }),

  // Staff workspace (security/staff.mjs).
  route('GET', '/v1/staff', { auth: 'staff' }),
  ...['cases', 'risk', 'refunds', 'access', 'audit', 'support'].flatMap(group => [
    route('GET', `/v1/staff/${group}`, { auth: 'staff' }),
    route('GET', `/v1/staff/${group}/{id}`, { auth: 'staff' }),
    ...(group === 'audit' ? [] : [route('POST', `/v1/staff/${group}/{id}`, { body: true, auth: 'staff' })]),
  ]),
  route('POST', '/v1/staff/access', { body: true, auth: 'staff' }),

  // Shared platform and discovery, published in OpenAPI 1.3.
  route('GET', '/v1/discovery/guide'),
  route('GET', '/v1/discovery/home'),
  route('GET', '/v1/discovery/collections/{id}'),
  route('GET', '/v1/discovery/weekend-drives'),
  route('GET', '/v1/discovery/flight-deals'),
  route('GET', '/v1/destinations'),
  route('GET', '/v1/destinations/popular'),
  route('GET', '/v1/destinations/{id}'),
  route('POST', '/v1/guest-sessions', { body: true }),
  route('GET', '/v1/favorites', { auth: 'traveler' }),
  route('PUT', '/v1/favorites/{domain}/{type}/{id}', { body: true, auth: 'traveler' }),
  route('DELETE', '/v1/favorites/{domain}/{type}/{id}', { auth: 'traveler' }),
  route('POST', '/v1/favorites/merge', { body: true, auth: 'traveler' }),
  route('GET', '/v1/preferences', { auth: 'traveler' }),
  route('PUT', '/v1/preferences', { body: true, auth: 'traveler' }),
  route('GET', '/v1/search-history', { auth: 'traveler' }),
  route('POST', '/v1/search-history', { body: true, auth: 'traveler' }),
  route('DELETE', '/v1/search-history', { auth: 'traveler' }),
  route('DELETE', '/v1/search-history/{id}', { auth: 'traveler' }),
  route('GET', '/v1/notifications', { auth: 'traveler' }),
  route('GET', '/v1/notifications/unread-count', { auth: 'traveler' }),
  route('PUT', '/v1/notifications/{id}/read', { body: true, auth: 'traveler' }),
  route('POST', '/v1/notifications/read-all', { body: true, auth: 'traveler' }),
  route('DELETE', '/v1/notifications/{id}', { auth: 'traveler' }),
  route('GET', '/v1/fare-watches', { auth: 'traveler' }),
  route('POST', '/v1/fare-watches', { body: true, auth: 'traveler' }),
  route('DELETE', '/v1/fare-watches/{id}', { auth: 'traveler' }),

  // Traveler support desk (routes/support.mjs), published in OpenAPI 1.4.
  route('GET', '/v1/support/cases', { auth: 'traveler' }),
  route('POST', '/v1/support/cases', { body: true, auth: 'traveler' }),
  route('GET', '/v1/support/cases/{id}', { auth: 'traveler' }),
  route('POST', '/v1/support/cases/{id}/messages', { body: true, auth: 'traveler' }),
  route('POST', '/v1/support/cases/{id}/close', { body: true, auth: 'traveler' }),
  route('POST', '/v1/support/assistant', { body: true, auth: 'traveler' }),

  // Catalog (routes/catalog.mjs): one collection per registered kind, and offer detail.
  route('GET', '/v1/hotels'),
  route('GET', '/v1/flights'),
  route('GET', '/v1/cars'),
  route('GET', '/v1/car-rates'),
  route('POST', '/v1/rental-quotes', { body:true, auth:'traveler' }),
  route('POST', '/v1/rentals', { body:true, auth:'traveler' }),
  route('GET', '/v1/rentals', { auth:'traveler' }),
  route('POST', '/v1/rentals/{id}/cancel', { body:true, auth:'traveler' }),
  route('GET', '/v1/offers/{id}'),

  // Signed provider callbacks (routes/webhooks.mjs).
  route('POST', '/internal/mock-webhooks/{source}', { body: true, contract: false,
    reason: 'provider callback ingress, signed by the provider; not a client API' }),
  route('POST', '/internal/provider-webhooks/{source}', { body: true, contract: false,
    reason: 'the endpoint registered with each provider; verified and parsed by the selected adapter; not a client API' }),

  // Client payment configuration (routes/payment-config.mjs): mock, or Stripe with the mode's publishable key.
  route('GET', '/v1/payment-config'),
  route('GET', '/v1/capabilities'),

  // Quotes and bookings (routes/quotes-bookings.mjs).
  route('POST', '/v1/quotes', { body: true, auth: 'traveler' }),
  route('POST', '/v1/bookings', { body: true, auth: 'traveler' }),

  // My Trips (routes/trips.mjs).
  route('GET', '/v1/trips', { auth: 'traveler' }),
  route('GET', '/v1/trips/{id}', { auth: 'traveler' }),
  route('GET', '/v1/trips/{id}/receipt', { auth: 'traveler' }),
  route('POST', '/v1/trips/{id}/cancellation-quote', { body: true, auth: 'traveler' }),
  route('POST', '/v1/trips/{id}/cancel', { body: true, auth: 'traveler' }),
]);
