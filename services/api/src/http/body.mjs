import { ServiceError } from '../errors.mjs';

export const maxBodyBytes = 16_384;

// POST /internal/provider-webhooks/{travel|payment} receives the provider's own event, not a DJL request. Duffel's
// webhook events carry the related order or booking in data.object, whose size Duffel does not document
// (https://duffel.com/docs/api/v2/webhooks, webhook-events/schema); a multi-passenger, multi-segment order is well over
// 16 KiB, and a refused event would only be redelivered for 72 hours and then lost. Stripe events carry one object too.
// The route therefore reads up to 256 KiB. It is still bounded, and nothing is parsed or stored before the adapter's
// verifyWebhook has checked the signature over these bytes. Every other route keeps the 16 KiB limit.
export const providerWebhookBodyBytes = 262_144;
const providerWebhookPath = /^\/internal\/provider-webhooks\/(?:travel|payment)$/;

/** The body limit for a request path: providerWebhookBodyBytes for the provider webhook route, else maxBodyBytes. */
export const bodyLimitFor = pathname => (providerWebhookPath.test(pathname ?? '') ? providerWebhookBodyBytes : maxBodyBytes);
export const bodyMethods = Object.freeze(['POST', 'PUT', 'PATCH', 'DELETE']);

// Parses a JSON object from raw bytes. An empty body reads as {}.
export function parseJsonObject(raw) {
  try {
    if (raw.length === 0) return {};
    const body = JSON.parse(raw);
    if (!body || Array.isArray(body) || typeof body !== 'object') throw new Error('not an object');
    return body;
  } catch {
    throw new ServiceError('INVALID_REQUEST', 400, 'Send a valid JSON object.');
  }
}

/** Reads at most `limit` bytes and returns the raw buffer (for webhook signatures) and the parsed object. */
export async function readBody(request, { limit = maxBodyBytes } = {}) {
  const buffers = [];
  let size = 0;
  for await (const chunk of request.iterator({ destroyOnReturn: false })) {
    size += chunk.length;
    if (size > limit) {
      request.resume();
      throw new ServiceError('REQUEST_TOO_LARGE', 413, 'This request is too large.');
    }
    buffers.push(chunk);
  }
  const raw = Buffer.concat(buffers);
  return { raw, body: parseJsonObject(raw) };
}
