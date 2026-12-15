// The synthetic webhook signature scheme ('djl-mock-webhook-v1'), identical to the one
// workers/inbox.mjs accepts. Shared by the mock travel and payment ports. Synthetic only.
import { createHmac, timingSafeEqual } from 'node:crypto';

export const MOCK_SIGNATURE_HEADER = 'x-mock-signature';

export function mockWebhookSignature(secret, source, raw) {
  return createHmac('sha256', secret).update('djl-mock-webhook-v1:' + source + ':').update(raw).digest('hex');
}

/** Constant-time check; false for any missing or malformed input. */
export function verifyMockWebhook(secret, source, raw, headers) {
  const signature = headers?.[MOCK_SIGNATURE_HEADER];
  if (!secret || (typeof raw !== 'string' && !Buffer.isBuffer(raw)) || typeof signature !== 'string' || !/^[a-f0-9]{64}$/.test(signature)) {
    return false;
  }
  return timingSafeEqual(Buffer.from(signature, 'hex'), Buffer.from(mockWebhookSignature(secret, source, raw), 'hex'));
}
