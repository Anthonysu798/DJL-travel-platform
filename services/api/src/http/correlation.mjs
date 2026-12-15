import { randomUUID } from 'node:crypto';
import { correlationIdFrom } from '../observability/logger.mjs';

/** A fresh server-generated correlation id. */
export function newCorrelationId() {
  return randomUUID();
}

/**
 * The correlation id for a request. The audience gateways forward X-Correlation-ID so one id follows a
 * request through gateway and API logs. A forwarded value is reused only when it is 8-64 characters of
 * letters, digits, dot, dash or underscore (no spaces, separators or control characters, so it cannot
 * forge log fields or response headers); anything else is replaced by a fresh UUID.
 * @param {import('node:http').IncomingHttpHeaders} headers
 */
export function correlationIdFor(headers = {}) {
  return correlationIdFrom(headers['x-correlation-id']);
}
