// Route templates for logs and metrics. A raw path can carry booking ids, offer ids or anything a
// client typed, so it never reaches a log line or a metric label. Each segment is kept only when it
// is a known static word of the API surface; everything else becomes ":id". Templates are bounded
// in depth and therefore in cardinality.

const STATIC_SEGMENTS = new Set([
  'discovery','guide','home','collections','destinations','popular','weekend-drives','flight-deals','media',
  'guest-sessions','favorites','destination','merge','notifications','unread-count','read','read-all','fare-watches','preferences','search-history',
  'car-rates', 'rental-quotes', 'rentals', 'payment-config', 'capabilities',
  'v1', 'internal', 'mock-webhooks', 'provider-webhooks', 'travel', 'payment',
  'health', 'healthz', 'livez', 'readyz', 'metrics',
  'account', 'bookings', 'quotes', 'offers', 'hotels', 'flights', 'cars', 'trips', 'receipt', 'cancel', 'cancellation-quote',
  'session', 'challenge', 'enroll', 'password', 'step-up', 'travelers',
  'staff', 'access', 'audit', 'cases', 'refunds', 'risk',
]);
const MAX_SEGMENTS = 6;
const METHODS = new Set(['GET', 'HEAD', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS']);

/** @param {string} path a URL pathname */
export function routeTemplate(path) {
  if (typeof path !== 'string' || !path.startsWith('/')) return '/:invalid';
  const segments = path.split('/').slice(1);
  if (segments.length === 1 && segments[0] === '') return '/';
  const shown = segments.slice(0, MAX_SEGMENTS).map(segment => STATIC_SEGMENTS.has(segment) ? segment : ':id');
  return '/' + shown.join('/') + (segments.length > MAX_SEGMENTS ? '/:more' : '');
}

/** The request method for logs and labels: standard verbs as sent, anything else as OTHER. */
export function methodLabel(method) {
  return METHODS.has(method) ? method : 'OTHER';
}
