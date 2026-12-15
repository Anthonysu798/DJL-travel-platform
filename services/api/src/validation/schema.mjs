import { ServiceError, unavailable } from '../errors.mjs';

// Dependency-free request parsers. Each returns the parsed value or throws a ServiceError that the HTTP
// layer renders as the standard error envelope. `field` names a request key the client can map to an input.

const safeField = /^[A-Za-z][A-Za-z0-9_]{0,40}$/;
const controlOrFormat = /[\p{Cc}\p{Cf}]/u;

/** True when a string holds a control (Cc) or invisible format (Cf) character, the characters optionalString refuses. */
export function hasHiddenCharacters(value) {
  return typeof value === 'string' && controlOrFormat.test(value);
}

export function invalid(code, message, field, status = 400) {
  return new ServiceError(code, status, message, typeof field === 'string' && safeField.test(field) ? { field } : undefined);
}

export function isPlainObject(value) {
  return !!value && typeof value === 'object' && !Array.isArray(value);
}

// Rejects any key outside `permitted`. Unknown key names are never echoed back.
export function strictFields(body, permitted, { code = 'INVALID_REQUEST', message = 'This request has an unsupported field.' } = {}) {
  if (!isPlainObject(body) || !Object.keys(body).every(field => permitted.includes(field))) throw invalid(code, message);
  return body;
}

const present = value => value !== undefined && value !== null;

/**
 * Optional bounded string. Returns undefined when absent (and when empty with `emptyAsAbsent`).
 * @param {unknown} value
 * @param {{field?: string, code?: string, message?: string, min?: number, max: number, pattern?: RegExp,
 *          trim?: boolean, noControl?: boolean, emptyAsAbsent?: boolean}} rules
 */
export function optionalString(value, rules) {
  const { field, code = 'INVALID_REQUEST', message = 'Enter a valid value.', min = 0, max, pattern, trim = true,
    noControl = true, emptyAsAbsent = false } = rules;
  if (!present(value)) return undefined;
  if (typeof value !== 'string') throw invalid(code, message, field);
  const text = trim ? value.trim() : value;
  if (emptyAsAbsent && text === '') return undefined;
  if (text.length < min || value.length > max || (noControl && controlOrFormat.test(value)) || (pattern && !pattern.test(text))) {
    throw invalid(code, message, field);
  }
  return text;
}

export function requiredString(value, rules) {
  const text = optionalString(value, { ...rules, emptyAsAbsent: false });
  if (text === undefined) throw invalid(rules.code ?? 'INVALID_REQUEST', rules.message ?? 'Enter a valid value.', rules.field);
  return text;
}

const digits = /^\d{1,9}$/;

/**
 * Optional integer within [min, max]. Accepts JSON integers and plain digit strings (query values);
 * rejects decimals ('2.0'), exponents, signs, whitespace, booleans and arrays.
 */
export function optionalInteger(value, { field, code = 'INVALID_REQUEST', message = 'Enter a whole number.', min, max }) {
  if (!present(value)) return undefined;
  const number = typeof value === 'number' ? value : typeof value === 'string' && digits.test(value) ? Number(value) : NaN;
  if (!Number.isSafeInteger(number) || number < min || number > max) throw invalid(code, message, field);
  return number;
}

// Optional enumerated value. `normalize` maps the raw string before comparison; '' counts as absent.
export function optionalEnum(value, allowed, { field, code = 'INVALID_REQUEST', message = 'Choose a supported option.', normalize = text => text } = {}) {
  if (!present(value) || value === '') return undefined;
  if (typeof value !== 'string' || value.length > 64) throw invalid(code, message, field);
  const normalized = normalize(value);
  if (!allowed.includes(normalized)) throw invalid(code, message, field);
  return normalized;
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Record identifiers read as "unavailable" when malformed, so probing reveals nothing.
export function recordId(value) {
  if (typeof value !== 'string' || !uuidPattern.test(value)) throw unavailable();
  return value;
}

export function optionalRecordId(value) {
  return present(value) ? recordId(value) : undefined;
}

const offerIdPattern = /^[a-z0-9-]{1,80}$/;

export function offerId(value) {
  if (typeof value !== 'string' || !offerIdPattern.test(value)) throw unavailable();
  return value;
}

const idempotencyPattern = /^[a-zA-Z0-9._:-]{8,128}$/;

export function idempotencyKey(value) {
  if (typeof value !== 'string' || !idempotencyPattern.test(value)) {
    throw invalid('INVALID_IDEMPOTENCY_KEY', 'A valid Idempotency-Key header is required.', 'idempotencyKey');
  }
  return value;
}
