// Prometheus exposition on its own listener, bound to loopback only. It is never on the public API
// port, so the API's Host allowlist and routes stay unchanged and a scraper must run beside the
// process (same host or container network namespace). Only GET /metrics answers; everything else is 404.
import { createServer } from 'node:http';

export const METRICS_HOST = '127.0.0.1';

/**
 * @param {{metrics: {render: () => string, contentType: string}, port: number, host?: string}} options
 * @returns {Promise<import('node:http').Server>} resolves once listening
 */
export function startMetricsServer({ metrics, port, host = METRICS_HOST }) {
  if (host !== METRICS_HOST && host !== '::1') throw new TypeError('The metrics listener binds to loopback only.');
  const server = createServer({ requestTimeout: 5_000, headersTimeout: 5_000, maxHeaderSize: 4_096 }, (request, response) => {
    const path = (request.url ?? '').split('?')[0];
    if (request.method === 'GET' && path === '/metrics') {
      let body;
      try {
        body = metrics.render();
      } catch {
        response.writeHead(500, { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' });
        response.end('metrics unavailable\n');
        return;
      }
      response.writeHead(200, { 'Content-Type': metrics.contentType, 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
      response.end(body);
      return;
    }
    response.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' });
    response.end('not found\n');
  });
  return new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(port, host, () => {
      server.off('error', reject);
      resolve(server);
    });
  });
}
