import { paymentClientConfig } from '../modules/bookings/payment-methods.mjs';
import { travelCapabilities } from '../config/travel-profile.mjs';

// GET /v1/payment-config: how the traveler clients take a payment in this deployment (mock choices, or Stripe card entry
// with the publishable key of the mode). Public and read-only: no session, no body, never a secret. Computed once from
// the loaded configuration, which already refused a publishable key of the wrong mode at boot.
export function paymentConfigRoutes({ config, bookings }) {
  const body = Object.freeze(paymentClientConfig(config));
  const capabilities = travelCapabilities(config, bookings?.providers?.travel);
  return async function paymentConfig({ method, path }) {
    if (method === 'GET' && path === '/v1/capabilities') return { status: 200, body: capabilities };
    if (method !== 'GET' || path !== '/v1/payment-config') return null;
    return { status: 200, body };
  };
}
