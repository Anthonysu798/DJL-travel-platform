// Structured JSON logger. One line per event: ts, level, service, build, correlationId, code, then
// event fields. PRD.observability requires allowlists before emission: only field names in the
// allowlist (SAFE_FIELDS plus any the caller declares with `fields`) are emitted; any other field
// is replaced with [REDACTED], at every depth. Sensitive key names stay redacted even when
// allowlisted, and every emitted string is scrubbed of e-mail addresses, bearer tokens, long
// hex/base64 secrets and card-like digit runs. Free text should not be logged at all.
import { randomUUID } from 'node:crypto';

export const LEVELS = Object.freeze({ debug: 10, info: 20, warn: 30, error: 40 });
export const REDACTED = '[REDACTED]';

const SENSITIVE_KEY = /pass(word|phrase)?|secret|token|api[-_]?key|private[-_]?key|^key$|wrapping|authorization|cookie|session|signature|credential|email|e[-_]?mail|phone|^name$|first[-_]?name|last[-_]?name|passenger|traveler[-_]?name|contact|address|birth|dob|passport|document[-_]?number|card|pan$|cvc|cvv|iban|account[-_]?number|routing|ssn|recovery|otp|challenge|credential[-_]?id|ip$|user[-_]?agent|raw|body|payload|database[-_]?url|connection[-_]?string/i;
const SCRUBBERS = [
  [/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/gi, '[email]'],
  [/\bBearer\s+[A-Za-z0-9._~+/=-]+/gi, 'Bearer [token]'],
  [/\b(?:postgres(?:ql)?|https?):\/\/[^\s:@/]+:[^\s@/]+@/gi, '[url-with-credentials]@'],
  [/\b[a-f0-9]{32,}\b/gi, '[hex]'],
  [/\b(?:\d[ -]?){13,19}\b/g, '[number]'],
  [/\b[A-Za-z0-9_-]{40,}\b/g, '[opaque]'],
];
/** Field names that carry codes, counts, templates or opaque ids only. */
export const SAFE_FIELDS = Object.freeze([
  'route', 'method', 'status', 'durationMs', 'operation', 'provider', 'outcome', 'disposition', 'result', 'reason',
  'worker', 'queue', 'count', 'attempt', 'attempts', 'limit', 'depth', 'retryAfterSeconds', 'kind', 'action', 'role',
  'component', 'check', 'checks', 'environment', 'version', 'migration', 'port', 'objectId', 'operationId', 'jobId',
  'event', 'error', 'providerCode',
]);

const CORRELATION_ID = /^[A-Za-z0-9][A-Za-z0-9._-]{7,63}$/;
const MAX_STRING = 512;
const MAX_DEPTH = 4;
const MAX_KEYS = 40;

/** Reuse an inbound correlation id when it is well formed; otherwise mint a new one. */
export function correlationIdFrom(value) {
  const candidate = Array.isArray(value) ? value[0] : value;
  return typeof candidate === 'string' && CORRELATION_ID.test(candidate) ? candidate : randomUUID();
}

export function scrubString(value) {
  let text = value.length > MAX_STRING ? value.slice(0, MAX_STRING) + '…' : value;
  for (const [pattern, replacement] of SCRUBBERS) text = text.replace(pattern, replacement);
  return text;
}

/**
 * Deep copy with sensitive keys replaced and strings scrubbed. Errors keep only name and code.
 * With `allowed`, any key not in that set is replaced as well (allowlist mode, used by the logger).
 * @param {unknown} value
 * @param {number} [depth]
 * @param {WeakSet<object>} [seen]
 * @param {Set<string>} [allowed]
 */
export function redact(value, depth = 0, seen = new WeakSet(), allowed = undefined) {
  if (value === null || value === undefined || typeof value === 'boolean') return value;
  if (typeof value === 'number') return Number.isFinite(value) ? value : String(value);
  if (typeof value === 'bigint') return value.toString();
  if (typeof value === 'string') return scrubString(value);
  if (typeof value === 'function' || typeof value === 'symbol') return undefined;
  if (Buffer.isBuffer(value) || ArrayBuffer.isView(value)) return REDACTED;
  if (value instanceof Date) return Number.isFinite(value.getTime()) ? value.toISOString() : 'Invalid Date';
  if (value instanceof Error) {
    return { name: value.name, ...(typeof value.code === 'string' && /^[A-Z0-9_]{2,64}$/.test(value.code) ? { code: value.code } : {}) };
  }
  if (depth >= MAX_DEPTH) return '[depth]';
  if (seen.has(value)) return '[circular]';
  seen.add(value);
  if (Array.isArray(value)) return value.slice(0, MAX_KEYS).map(item => redact(item, depth + 1, seen, allowed));
  const output = {};
  for (const key of Object.keys(value).slice(0, MAX_KEYS)) {
    const hidden = SENSITIVE_KEY.test(key) || (allowed !== undefined && !allowed.has(key));
    output[key] = hidden ? REDACTED : redact(value[key], depth + 1, seen, allowed);
  }
  return output;
}

const RESERVED = new Set(['ts', 'level', 'service', 'build']);

const FIELD_NAME = /^[A-Za-z][A-Za-z0-9_]{0,63}$/;

/**
 * @param {{service: string, build?: string, level?: keyof LEVELS, write?: (line: string) => void,
 *   clock?: () => Date, base?: Record<string, unknown>, fields?: string[]}} options
 *   `fields` extends SAFE_FIELDS with further field names that carry no personal data or secrets.
 */
export function createLogger({ service, build = 'local', level = 'info', write = line => process.stdout.write(line + '\n'),
  clock = () => new Date(), base = {}, fields: extraFields = [] }) {
  if (!Object.hasOwn(LEVELS, level)) throw new TypeError('Unknown log level.');
  if (!Array.isArray(extraFields) || extraFields.some(name => typeof name !== 'string' || !FIELD_NAME.test(name))) {
    throw new TypeError('Allowlisted log fields must be plain identifiers.');
  }
  const allowed = new Set([...SAFE_FIELDS, ...extraFields]);
  const threshold = LEVELS[level];
  const emit = (eventLevel, code, fields = {}) => {
    if (LEVELS[eventLevel] < threshold) return;
    const { correlationId, ...rest } = { ...base, ...fields };
    const safe = redact(rest, 0, new WeakSet(), allowed);
    for (const key of RESERVED) delete safe[key];
    delete safe.code;
    const record = { ts: clock().toISOString(), level: eventLevel, service, build,
      ...(typeof correlationId === 'string' && CORRELATION_ID.test(correlationId) ? { correlationId } : {}),
      code: typeof code === 'string' && /^[A-Z][A-Z0-9_]{1,63}$/.test(code) ? code : 'LOG_EVENT', ...safe };
    try {
      write(JSON.stringify(record));
    } catch {
      // Logging must never take the request path down.
    }
  };
  return {
    level,
    debug: (code, fields) => emit('debug', code, fields),
    info: (code, fields) => emit('info', code, fields),
    warn: (code, fields) => emit('warn', code, fields),
    error: (code, fields) => emit('error', code, fields),
    /** A logger that adds `fields` (e.g. correlationId, route) to every line. */
    child: fields => createLogger({ service, build, level, write, clock, base: { ...base, ...fields }, fields: extraFields }),
  };
}
