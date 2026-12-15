// Provider error taxonomy shared by every travel, payment, key and identity adapter.
//
// Every failure an adapter surfaces resolves to exactly one disposition:
//   retryable  - nothing happened upstream; the caller may retry with the same idempotency key.
//   reconcile  - the upstream outcome is unknown; record a pending operation and reconcile by
//                looking the order or payment up with the DJL reference. Never assume failure.
//   definitive - the provider decided; surface it to the traveler or operator and do not retry.
//
// Provider errors extend ServiceError so a route that lets one escape still renders a safe,
// documented code and status. Messages are fixed strings: upstream text, payloads and secrets
// never reach `message`. The original error is kept only as a non-enumerable `cause`.
import { ServiceError } from '../errors.mjs';

export const DISPOSITIONS = Object.freeze(['retryable', 'reconcile', 'definitive']);

/** @typedef {'retryable'|'reconcile'|'definitive'} Disposition */
/** @typedef {{status:number, disposition:Disposition, message:string}} ProviderErrorSpec */

/** @type {Readonly<Record<string, ProviderErrorSpec>>} */
export const PROVIDER_ERROR_CODES = Object.freeze({
  PROVIDER_UNAVAILABLE: { status: 503, disposition: 'retryable', message: 'The provider is temporarily unavailable.' },
  RATE_LIMITED: { status: 503, disposition: 'retryable', message: 'The provider is temporarily unavailable.' },
  OUTCOME_UNKNOWN: { status: 503, disposition: 'reconcile', message: 'The provider result is pending confirmation.' },
  SOLD_OUT: { status: 409, disposition: 'definitive', message: 'This option is no longer available.' },
  PRICE_CHANGED: { status: 409, disposition: 'definitive', message: 'The price changed. Review the new total.' },
  SUPPLIER_REJECTED: { status: 409, disposition: 'definitive', message: 'The supplier cannot fulfill this request.' },
  NOT_CANCELLABLE: { status: 409, disposition: 'definitive', message: 'This booking cannot be cancelled.' },
  PAYMENT_DECLINED: { status: 402, disposition: 'definitive', message: 'The payment was declined.' },
  PAYMENT_ACTION_REQUIRED: { status: 402, disposition: 'definitive', message: 'The payment needs another verification step.' },
  AUTHORIZATION_EXPIRED: { status: 409, disposition: 'definitive', message: 'The payment authorization expired.' },
  REFUND_REJECTED: { status: 409, disposition: 'definitive', message: 'The refund cannot be issued as requested.' },
  IDEMPOTENCY_CONFLICT: { status: 409, disposition: 'definitive', message: 'This request conflicts with an earlier one.' },
  INVALID_INPUT: { status: 400, disposition: 'definitive', message: 'The provider request is invalid.' },
  NOT_FOUND: { status: 404, disposition: 'definitive', message: 'This record is unavailable.' },
  NOT_SUPPORTED: { status: 409, disposition: 'definitive', message: 'This action is not supported for this product.' },
  PROVIDER_MISCONFIGURED: { status: 503, disposition: 'definitive', message: 'The provider is not configured.' },
});

// Codes the existing synthetic adapters already throw, mapped onto the taxonomy. The original
// code is preserved on `providerCode` so domain services can keep their current behaviour.
export const LEGACY_CODE_MAP = Object.freeze({
  MOCK_PROVIDER_OUTAGE: 'PROVIDER_UNAVAILABLE',
  PROVIDER_UNAVAILABLE: 'PROVIDER_UNAVAILABLE',
  SUPPLIER_OUTCOME_UNKNOWN: 'OUTCOME_UNKNOWN',
  SUPPLIER_UNAVAILABLE: 'SUPPLIER_REJECTED',
  SOLD_OUT: 'SOLD_OUT',
  RETURN_UNAVAILABLE: 'SOLD_OUT',
  CABIN_UNAVAILABLE: 'SOLD_OUT',
  NOT_CANCELLABLE: 'NOT_CANCELLABLE',
  AUTHORIZATION_EXPIRED: 'AUTHORIZATION_EXPIRED',
  INVALID_REFUND: 'REFUND_REJECTED',
  REFUND_LIMIT: 'REFUND_REJECTED',
  REFUND_BINDING_CHANGED: 'IDEMPOTENCY_CONFLICT',
  INVALID_PAYMENT_TOKEN: 'INVALID_INPUT',
  INVALID_DATES: 'INVALID_INPUT',
  // Request validation codes the kind modules raise (car rentals among them). They describe the traveler's
  // request, so they are definitive and never retried as an outage.
  INVALID_ROUTE: 'INVALID_INPUT',
  INVALID_QUANTITY: 'INVALID_INPUT',
  OUTSIDE_COUNTER_HOURS: 'INVALID_INPUT',
  DRIVER_AGE_UNSUPPORTED: 'INVALID_INPUT',
  UNSUPPORTED_KIND: 'NOT_SUPPORTED',
  NOT_FOUND: 'NOT_FOUND',
});

// Operations whose side effects may have landed upstream even when the response was lost.
export const MUTATING_OPERATIONS = Object.freeze(new Set(['create', 'cancel', 'authorize', 'capture', 'void', 'refund']));

const NETWORK_NOT_SENT = new Set(['ECONNREFUSED', 'ENOTFOUND', 'EAI_AGAIN', 'EHOSTUNREACH', 'ENETUNREACH', 'CERT_HAS_EXPIRED',
  'UNABLE_TO_VERIFY_LEAF_SIGNATURE', 'DEPTH_ZERO_SELF_SIGNED_CERT']);
const SAFE_LABEL = /^[a-z][a-z0-9_.-]{0,63}$/;

export class ProviderError extends ServiceError {
  /**
   * @param {string} code taxonomy code from PROVIDER_ERROR_CODES
   * @param {{provider?:string, operation?:string, providerCode?:string, retryAfterSeconds?:number, cause?:unknown}} [options]
   */
  constructor(code, options = {}) {
    const spec = PROVIDER_ERROR_CODES[code];
    if (!spec) throw new TypeError('Unknown provider error code.');
    super(code, spec.status, spec.message);
    this.name = new.target.name;
    this.disposition = spec.disposition;
    this.retryable = spec.disposition === 'retryable';
    this.pendingReconciliation = spec.disposition === 'reconcile';
    if (typeof options.provider === 'string' && SAFE_LABEL.test(options.provider)) this.provider = options.provider;
    if (typeof options.operation === 'string' && SAFE_LABEL.test(options.operation)) this.operation = options.operation;
    if (typeof options.providerCode === 'string' && /^[A-Z_]{3,64}$/.test(options.providerCode)) this.providerCode = options.providerCode;
    if (Number.isInteger(options.retryAfterSeconds) && options.retryAfterSeconds > 0 && options.retryAfterSeconds <= 3600) {
      this.retryAfterSeconds = options.retryAfterSeconds;
    }
    if (options.cause !== undefined) Object.defineProperty(this, 'cause', { value: options.cause, enumerable: false });
  }

  /** A log-safe projection: never includes the cause or any provider payload. */
  toJSON() {
    return { code: this.code, disposition: this.disposition, provider: this.provider, operation: this.operation,
      providerCode: this.providerCode };
  }
}

/** Nothing happened upstream; safe to retry with the same idempotency key. */
export class ProviderUnavailableError extends ProviderError {
  constructor(options = {}) { super(options.code === 'RATE_LIMITED' ? 'RATE_LIMITED' : 'PROVIDER_UNAVAILABLE', options); }
}

/** The provider made a definitive decision (declined, sold out, unsupported, invalid). */
export class ProviderRejectedError extends ProviderError {
  constructor(code, options = {}) {
    if (PROVIDER_ERROR_CODES[code]?.disposition !== 'definitive') throw new TypeError('Rejections need a definitive code.');
    super(code, options);
  }
}

/** The upstream outcome is unknown: record a pending operation and reconcile by DJL reference. */
export class ProviderUncertainError extends ProviderError {
  constructor(options = {}) { super('OUTCOME_UNKNOWN', options); }
}

function isAbort(error) {
  return error?.name === 'AbortError' || error?.name === 'TimeoutError' || error?.code === 'ABORT_ERR' ||
    error?.code === 'UND_ERR_HEADERS_TIMEOUT' || error?.code === 'UND_ERR_BODY_TIMEOUT' || error?.code === 'ETIMEDOUT';
}

/**
 * Resolve any thrown value to a ProviderError. Unknown failures of mutating operations are treated
 * as OUTCOME_UNKNOWN (reconcile), never as a definitive failure, so a lost success cannot double-book
 * or double-charge on retry. Unknown read failures are retryable.
 * @param {unknown} error
 * @param {{provider?:string, operation?:string}} [context]
 * @returns {ProviderError}
 */
export function classifyProviderError(error, context = {}) {
  if (error instanceof ProviderError) return error;
  const operation = context.operation;
  const mutating = typeof operation === 'string' && MUTATING_OPERATIONS.has(operation);
  const options = { ...context, cause: error };
  const sourceCode = typeof error?.code === 'string' ? error.code : undefined;
  if (sourceCode && /^[A-Z_]{3,64}$/.test(sourceCode)) options.providerCode = sourceCode;
  const mapped = sourceCode && (LEGACY_CODE_MAP[sourceCode] ?? (PROVIDER_ERROR_CODES[sourceCode] ? sourceCode : undefined));
  if (mapped === 'PROVIDER_UNAVAILABLE' || mapped === 'RATE_LIMITED') return new ProviderUnavailableError({ ...options, code: mapped });
  if (mapped === 'OUTCOME_UNKNOWN') return new ProviderUncertainError(options);
  if (mapped) return new ProviderRejectedError(mapped, options);
  if (isAbort(error)) return mutating ? new ProviderUncertainError(options) : new ProviderUnavailableError(options);
  if (sourceCode && NETWORK_NOT_SENT.has(sourceCode)) return new ProviderUnavailableError(options);
  return mutating ? new ProviderUncertainError(options) : new ProviderUnavailableError(options);
}

/** HTTP status and disposition for a taxonomy code, or undefined when the code is unknown. */
export function describeProviderError(code) {
  const spec = PROVIDER_ERROR_CODES[code];
  return spec ? { code, status: spec.status, disposition: spec.disposition } : undefined;
}

/**
 * Run one provider call and resolve any failure to the taxonomy.
 * @template T
 * @param {{provider?:string, operation:string}} context
 * @param {() => Promise<T>|T} run
 * @returns {Promise<T>}
 */
export async function withProviderErrors(context, run) {
  try {
    return await run();
  } catch (error) {
    throw classifyProviderError(error, context);
  }
}

/**
 * Map an upstream HTTP status to the taxonomy. A 5xx or 408 on a mutating operation means the
 * request may have been applied, so it is OUTCOME_UNKNOWN; on a read it is retryable.
 * @param {number} status
 * @param {{provider?:string, operation:string, retryAfterSeconds?:number}} context
 * @returns {ProviderError}
 */
export function providerErrorForStatus(status, context) {
  const mutating = MUTATING_OPERATIONS.has(context.operation);
  if (status === 429) return new ProviderUnavailableError({ ...context, code: 'RATE_LIMITED' });
  if (status === 408 || status >= 500) return mutating ? new ProviderUncertainError(context) : new ProviderUnavailableError(context);
  if (status === 401 || status === 403) return new ProviderRejectedError('PROVIDER_MISCONFIGURED', context);
  if (status === 404) return new ProviderRejectedError('NOT_FOUND', context);
  if (status === 409) return new ProviderRejectedError('SUPPLIER_REJECTED', context);
  if (status === 402) return new ProviderRejectedError('PAYMENT_DECLINED', context);
  return new ProviderRejectedError('INVALID_INPUT', context);
}
