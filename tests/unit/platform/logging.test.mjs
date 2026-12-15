import assert from 'node:assert/strict';
import { test } from 'node:test';
import { legacyLogAdapter } from '../../../services/api/src/observability/legacy-log.mjs';
import { createLogger, REDACTED } from '../../../services/api/src/observability/logger.mjs';
import { logSink } from './support.mjs';

const clock = () => new Date('2026-12-07T12:00:00Z');
const canaries = ['guest@example.com', '4111 1111 1111 1111', 'Synthetic Guest', 'tok_live_abcdefghijklmnopqrstuvwxyz0123456789ABCD'];

test('worker alerts logged through the legacy adapter keep code and safe fields; personal data is redacted', () => {
  const sink = logSink();
  const legacy = legacyLogAdapter(createLogger({ service: 'worker', build: 'b1', write: sink.write, clock }));
  legacy.warn(JSON.stringify({ code: 'WORKER_RETRY_EXHAUSTED', operationId: 'op-1', kind: 'refund', attempts: 5 }));
  legacy.warn(JSON.stringify({ code: 'ORDERS_AGING', count: 3 }));
  legacy.error(JSON.stringify({ code: 'SUPPLIER_FAILED', passengerName: canaries[2], contactEmail: canaries[0], reason: 'card ' + canaries[1],
    providerCode: 'token ' + canaries[3], correlationId: 'corr-0123456789' }));
  assert.deepEqual(sink.lines[0], { ts: '2026-12-07T12:00:00.000Z', level: 'warn', service: 'worker', build: 'b1', code: 'WORKER_RETRY_EXHAUSTED',
    operationId: 'op-1', kind: 'refund', attempts: 5 });
  assert.deepEqual(sink.lines[1].count, 3);
  const failed = sink.lines[2];
  assert.equal(failed.level, 'error');
  assert.equal(failed.correlationId, 'corr-0123456789');
  assert.equal(failed.passengerName, REDACTED);
  assert.equal(failed.contactEmail, REDACTED);
  const raw = sink.raw();
  for (const canary of canaries) assert.ok(!raw.includes(canary), canary);
});

test('unparseable legacy lines are never echoed', () => {
  const sink = logSink();
  const legacy = legacyLogAdapter(createLogger({ service: 'api', write: sink.write, clock }));
  legacy.error('plain text with ' + canaries[0]);
  legacy.warn('[1,2,3]');
  legacy.log(JSON.stringify({ count: 2 }));
  assert.deepEqual(sink.lines.map(line => line.code), ['LEGACY_LOG_UNPARSED', 'LEGACY_LOG_UNPARSED', 'LOG_EVENT']);
  assert.ok(!sink.raw().includes(canaries[0]));
});

test('a forged correlation id or code in a logged event cannot inject fields', () => {
  const sink = logSink();
  const log = createLogger({ service: 'api', write: sink.write, clock });
  log.info('HTTP_REQUEST', { correlationId: 'x\n{"level":"error"}', route: '/v1/trips/:id', status: 200, durationMs: 1.5, level: 'error', service: 'evil' });
  const [line] = sink.lines;
  assert.equal(line.correlationId, undefined);
  assert.equal(line.level, 'info');
  assert.equal(line.service, 'api');
  assert.equal(sink.lines.length, 1);
});
