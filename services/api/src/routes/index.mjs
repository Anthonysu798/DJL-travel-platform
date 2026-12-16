import { platformRoutes } from './platform.mjs';
import { discoveryRoutes } from './discovery.mjs';
import { rentalRoutes } from './rentals.mjs';
import { catalogRoutes } from './catalog.mjs';
import { healthRoutes } from './health.mjs';
import { paymentConfigRoutes } from './payment-config.mjs';
import { quoteBookingRoutes } from './quotes-bookings.mjs';
import { securityRoutes } from './security.mjs';
import { supportRoutes } from './support.mjs';
import { tripRoutes } from './trips.mjs';
import { webhookRoutes } from './webhooks.mjs';

export { routeTable } from './table.mjs';

// Route order is part of the contract: health, then identity and staff, then the product routes.
// Every route these modules serve is listed in table.mjs and checked against it (tests/unit/api/route-table.test.mjs).
// deps: { database, config, security, bookings, servicing, services, inbox, log }. Modules with I/O arrive as deps; log
// takes safe codes only.
export function apiRoutes(deps) {
  return [
    healthRoutes(deps),
    securityRoutes(deps),
    platformRoutes(deps),
    discoveryRoutes(deps),
    catalogRoutes(deps),
    rentalRoutes(deps),
    paymentConfigRoutes(deps),
    // Callbacks are verified by the same adapters the bookings service resolved (resolved here when absent).
    webhookRoutes({ ...deps, providers: deps.bookings?.providers }),
    quoteBookingRoutes(deps),
    tripRoutes(deps),
    supportRoutes(deps),
  ];
}
