// The HTTP boundary as one request handler: Host/Origin guard, the global query bound, body parsing, routing, the
// single error envelope, Retry-After passthrough, correlation ids, one structured log line and metrics per request.
// It has no I/O of its own; the route function and the logger arrive as dependencies.
import { boundedQueryObject } from '../validation/query.mjs';
import { testProfile } from '../config/travel-profile.mjs';
import { ServiceError } from '../errors.mjs';
import { bodyLimitFor, bodyMethods, readBody } from './body.mjs';
import { correlationIdFor } from './correlation.mjs';
import { hostPolicy } from './hosts.mjs';
import { errorResponse, retryAfterHeaders, sendJson } from './respond.mjs';
import { methodLabel, routeTemplate } from './route-template.mjs';

function pathOf(url) {
  try {
    return new URL(url, 'http://localhost').pathname;
  } catch {
    return '/:invalid';
  }
}

const statusClass = status => status >= 100 && status < 600 ? Math.floor(status / 100) + 'xx' : 'dropped';

/**
 * @param {{route: (context: object) => Promise<{status: number, body: unknown, dropResponse?: boolean}>,
 *   config: {now: () => Date, allowedHosts?: string[], environment?: string},
 *   log?: ReturnType<typeof import('../observability/logger.mjs').createLogger>,
 *   legacyLogger?: {error: (line: string) => void},
 *   instruments?: ReturnType<typeof import('../observability/metrics.mjs').apiInstruments>,
 *   clock?: () => number}} dependencies
 *   With `log`, every request emits one HTTP_REQUEST line (route template, method, status, durationMs,
 *   correlationId, and the error code for 5xx). Without it, only 5xx codes go to `legacyLogger` as before.
 */
export function createRequestHandler({ route, config, log, legacyLogger = console, instruments, clock = () => performance.now() }) {
  const assertHostAllowed = hostPolicy(config);
  const profile = testProfile(config);
  return async function handle(request, response) {
    const started = clock();
    const correlationId = correlationIdFor(request.headers);
    const template = routeTemplate(pathOf(request.url));
    const method = methodLabel(request.method);
    let status = 0;
    let errorCode = null;
    try {
      assertHostAllowed(request.headers);
      const requiredProfile = request.headers['x-djl-require-profile'];
      if (requiredProfile !== undefined && (profile === 'unavailable' || requiredProfile !== profile)) {
        throw new ServiceError('NOT_SUPPORTED', 409, 'This build requires a different test environment.');
      }
      const url = new URL(request.url, 'http://localhost');
      // Every route, including those that read no query, gets a bounded one: at most 32 parameters of at most 200
      // characters, else 400 INVALID_QUERY before the body is read or any route runs (validation/query.mjs).
      const query = boundedQueryObject(url.searchParams);
      // Host-facing namespaces resolve to the same handlers and authorization.
      const publicPath = url.pathname.replace(/^\/api\/v1\/travel\/(?=(?:destinations|discovery|hotels|cars|car-rates|flights|offers|quotes|bookings|rental-quotes|rentals|trips|search-history|fare-watches|payment-config|capabilities)(?:\/|$))/, '/v1/')
        .replace(/^\/api\/v1\/(?=(?:favorites|notifications|guest-sessions|preferences|media)(?:\/|$))/, '/v1/');
      const { raw, body } = bodyMethods.includes(request.method)
        ? await readBody(request, { limit: bodyLimitFor(publicPath) }) : { body: {} };
      const result = await route({
        request, method: request.method, path: publicPath, query, raw, body, now: config.now(),
      });
      if (result.dropResponse) {
        response.destroy();
      } else {
        status = result.status;
        const cache = result.etag ? { ETag: result.etag, 'Cache-Control': result.bytes
          ? 'public, max-age=31536000, immutable' : 'public, max-age=60, must-revalidate' } : {};
        if (result.etag && request.headers['if-none-match'] === result.etag) {
          status = 304;
          response.writeHead(status, { ...cache, 'X-Correlation-ID': correlationId });
          response.end();
        } else if (result.bytes) {
          response.writeHead(status, { ...cache, 'Content-Type':'image/webp', 'X-Content-Type-Options':'nosniff',
            'X-Correlation-ID': correlationId, 'Content-Length': result.bytes.length });
          response.end(result.bytes);
        } else sendJson(response, result.status, result.body, correlationId, cache);
      }
    } catch (error) {
      // Validation errors name the request field (Error.error.field) so clients can map it to an input.
      const failure = errorResponse(error, { includeField: true });
      status = failure.status;
      errorCode = failure.logCode;
      if (failure.logCode && !log) legacyLogger.error(JSON.stringify({ code: failure.logCode, correlationId }));
      sendJson(response, failure.status, failure.body, correlationId, retryAfterHeaders(error, failure.status, failure.body.error.code));
    } finally {
      const seconds = Math.max(0, (clock() - started) / 1000);
      try {
        instruments?.requests.inc({ route: template, method, status: statusClass(status) });
        instruments?.duration.observe({ route: template, method }, seconds);
      } catch {
        // Metrics must never take the request path down.
      }
      if (log) {
        const fields = { correlationId, route: template, method, status, durationMs: Math.round(seconds * 10_000) / 10,
          ...(errorCode ? { error: errorCode } : {}), ...(status === 0 ? { outcome: 'dropped' } : {}) };
        if (status >= 500) log.error('HTTP_REQUEST', fields);
        else log.info('HTTP_REQUEST', fields);
      }
    }
  };
}
