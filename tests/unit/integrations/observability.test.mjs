import assert from 'node:assert/strict';
import { describe, test } from 'node:test';
import { createLogger, correlationIdFrom, redact, REDACTED, SAFE_FIELDS } from '../../../services/api/src/observability/logger.mjs';
import { apiInstruments, createMetrics } from '../../../services/api/src/observability/metrics.mjs';
import { expectedMigrationHead, liveness, readiness } from '../../../services/api/src/observability/health.mjs';

describe('logger', () => {
  const capture = (options = {}) => {
    const lines = [];
    const logger = createLogger({ service: 'api', build: 'b-42', clock: () => new Date('2027-01-01T00:00:00Z'), write: line => lines.push(JSON.parse(line)), ...options });
    return { logger, lines };
  };

  test('emits one JSON line with the required envelope fields', () => {
    const { logger, lines } = capture();
    logger.info('REQUEST_COMPLETED', { correlationId: 'c0ffee00-0000-4000-8000-000000000001', route: '/v1/trips/:id', status: 200, durationMs: 12 });
    assert.deepEqual(lines, [{ ts: '2027-01-01T00:00:00.000Z', level: 'info', service: 'api', build: 'b-42',
      correlationId: 'c0ffee00-0000-4000-8000-000000000001', code: 'REQUEST_COMPLETED', route: '/v1/trips/:id', status: 200, durationMs: 12 }]);
  });

  test('canary secrets and personal data never reach the output', () => {
    const { logger, lines } = capture();
    const canaries = ['hunter2-canary', 'tok_live_canary', 'jane.doe@example.com', '4111 1111 1111 1111', 'S3cretDbPass'];
    logger.error('PROVIDER_FAILED', {
      password: canaries[0], authorization: 'Bearer ' + canaries[1], contactEmail: canaries[2], cardNumber: canaries[3],
      databaseUrl: 'postgresql://app:' + canaries[4] + '@db/djl', detail: 'retry for ' + canaries[2] + ' with Bearer abc.def',
      nested: { passengerName: 'Jane Doe', token: 'x', list: [{ secret: 'y' }] }, error: Object.assign(new Error(canaries[0]), { code: 'E_BAD' }),
      body: { anything: 'goes' }, buffer: Buffer.from('raw'), level: 'debug', ts: 'forged', code: 'FORGED', service: 'forged',
      hexKey: 'a'.repeat(64), correlationId: 'bad id with spaces',
    });
    const text = JSON.stringify(lines);
    for (const canary of canaries) assert.ok(!text.includes(canary), 'leaked: ' + canary.slice(0, 4));
    assert.ok(!text.includes('Jane Doe') && !text.includes('a'.repeat(64)));
    const [line] = lines;
    assert.equal(line.password, REDACTED);
    assert.equal(line.level, 'error');
    assert.equal(line.service, 'api');
    assert.equal(line.code, 'PROVIDER_FAILED');
    assert.equal(line.correlationId, undefined);
    assert.deepEqual(line.error, { name: 'Error', code: 'E_BAD' });
    assert.equal(line.detail, REDACTED, 'free text outside the allowlist is never emitted');
    assert.equal(line.nested, REDACTED);
    assert.equal(line.body, REDACTED);
  });

  test('only allowlisted fields are emitted, at every depth; callers may extend the allowlist', () => {
    const { logger, lines } = capture();
    logger.info('WORKER_TICK', { worker: 'orders', count: 3, checks: { database: 'ok', hostname: 'db.internal' }, customerNote: 'call me', reason: 'mail jane@example.com' });
    assert.equal(lines[0].worker, 'orders');
    assert.equal(lines[0].count, 3);
    assert.equal(lines[0].customerNote, REDACTED);
    assert.deepEqual(lines[0].checks, { database: REDACTED, hostname: REDACTED });
    assert.equal(lines[0].reason, 'mail [email]', 'allowlisted strings are still scrubbed');
    const extended = capture({ fields: ['queueName', 'database'] });
    extended.logger.child({ queueName: 'refunds' }).warn('QUEUE_AGING', { checks: { database: 'ok' }, token: 'still-hidden' });
    assert.equal(extended.lines[0].queueName, 'refunds');
    assert.deepEqual(extended.lines[0].checks, { database: 'ok' });
    assert.equal(extended.lines[0].token, REDACTED, 'sensitive names stay redacted even when allowlisted');
    const sensitiveAllowed = capture({ fields: ['password'] });
    sensitiveAllowed.logger.info('X', { password: 'hunter2' });
    assert.equal(sensitiveAllowed.lines[0].password, REDACTED);
    assert.throws(() => createLogger({ service: 'api', fields: ['bad field'] }), TypeError);
    assert.ok(SAFE_FIELDS.includes('route') && !SAFE_FIELDS.includes('email'));
  });

  test('levels filter, children add context and a failing sink never throws', () => {
    const { logger, lines } = capture({ level: 'warn' });
    logger.info('IGNORED');
    logger.child({ correlationId: 'req-12345678', route: '/health' }).warn('SLOW');
    assert.equal(lines.length, 1);
    assert.equal(lines[0].correlationId, 'req-12345678');
    assert.equal(lines[0].route, '/health');
    assert.doesNotThrow(() => createLogger({ service: 'api', write: () => { throw new Error('EPIPE'); } }).error('X'));
    assert.throws(() => createLogger({ service: 'api', level: 'loud' }), TypeError);
    assert.equal(capture().logger.info('lower case code') ?? 'done', 'done');
  });

  test('correlation ids are reused only when well formed', () => {
    assert.equal(correlationIdFrom('req-12345678'), 'req-12345678');
    assert.equal(correlationIdFrom(['abcdefgh-1', 'x']), 'abcdefgh-1');
    for (const bad of [undefined, '', 'short', 'has space in it', 'x'.repeat(65), '<script>alert(1)</script>']) {
      assert.match(correlationIdFrom(bad), /^[0-9a-f-]{36}$/);
    }
  });

  test('redact handles cycles, depth and odd values', () => {
    const cycle = { a: 1 };
    cycle.self = cycle;
    assert.deepEqual(redact(cycle), { a: 1, self: '[circular]' });
    assert.equal(redact({ a: { b: { c: { d: { e: 1 } } } } }).a.b.c.d, '[depth]');
    assert.equal(redact(10n), '10');
    assert.equal(redact(NaN), 'NaN');
    assert.equal(redact(new Date('x')), 'Invalid Date');
  });
});

describe('metrics', () => {
  test('renders Prometheus text with escaped labels and histogram series', () => {
    const metrics = createMetrics();
    const { requests, duration, outboxDepth } = apiInstruments(metrics);
    requests.inc({ route: '/v1/trips/:id', method: 'GET', status: '2xx' });
    requests.inc({ route: '/v1/trips/:id', method: 'GET', status: '2xx' }, 2);
    requests.inc({ route: 'say "hi"\n', method: 'GET', status: '5xx' });
    duration.observe({ route: '/health', method: 'GET' }, 0.02);
    duration.observe({ route: '/health', method: 'GET' }, 3);
    outboxDepth.set({ queue: 'orders' }, 4);
    const text = metrics.render();
    assert.match(text, /# TYPE djl_http_requests_total counter/);
    assert.match(text, /djl_http_requests_total\{route="\/v1\/trips\/:id",method="GET",status="2xx"\} 3/);
    assert.match(text, /route="say \\"hi\\"\\n"/);
    assert.match(text, /djl_http_request_duration_seconds_bucket\{route="\/health",method="GET",le="0.025"\} 1/);
    assert.match(text, /djl_http_request_duration_seconds_bucket\{route="\/health",method="GET",le="\+Inf"\} 2/);
    assert.match(text, /djl_http_request_duration_seconds_sum\{route="\/health",method="GET"\} 3.02/);
    assert.match(text, /djl_outbox_depth\{queue="orders"\} 4/);
    assert.ok(text.endsWith('\n'));
  });

  test('series are bounded and misuse is rejected', () => {
    const metrics = createMetrics({ maxSeries: 2 });
    const counter = metrics.counter('djl_test_total', 'Test.', ['id']);
    for (const id of ['a', 'b', 'c', 'd']) counter.inc({ id });
    assert.match(metrics.render(), /djl_metrics_series_dropped_total 2/);
    assert.throws(() => counter.inc({ id: 'a' }, -1), RangeError);
    assert.throws(() => metrics.counter('bad name', 'x'), TypeError);
    assert.throws(() => metrics.counter('djl_ok_total', 'x', ['le']), TypeError);
    assert.throws(() => metrics.gauge('djl_test_total', 'x', ['id']), TypeError);
    const gauge = metrics.gauge('djl_test_gauge', 'x', ['queue']);
    for (const bad of [NaN, Infinity]) {
      assert.throws(() => gauge.inc({ queue: 'a' }, bad), RangeError);
      assert.throws(() => gauge.dec({ queue: 'a' }, bad), RangeError);
    }
    gauge.inc({ queue: 'a' }, 2);
    gauge.dec({ queue: 'a' });
    assert.match(metrics.render(), /djl_test_gauge\{queue="a"\} 1/);
    assert.equal(metrics.counter('djl_test_total', 'Test.', ['id']), counter);
    assert.throws(() => metrics.histogram('djl_h', 'x', [], [1, 0.5]), TypeError);
    const histogram = metrics.histogram('djl_timer_seconds', 'x', ['op'], [0.5, 1]);
    let now = 0;
    const stop = histogram.startTimer({ op: 'x' }, () => now);
    now = 750;
    stop();
    assert.match(metrics.render(), /djl_timer_seconds_bucket\{op="x",le="1"\} 1/);
    assert.throws(() => histogram.observe({}, -1), RangeError);
  });
});

describe('health', () => {
  const stubDb = rows => ({ query: async () => ({ rows }) });

  test('liveness does no I/O and reports the build', () => {
    const result = liveness({ build: 'b-1' });
    assert.equal(result.ok, true);
    assert.equal(result.build, 'b-1');
    assert.deepEqual(result.checks, { process: 'ok' });
  });

  test('the expected migration head is the newest shipped migration', () => {
    assert.match(expectedMigrationHead(), /^\d+.*\.sql$/);
    assert.equal(expectedMigrationHead(new URL('file:///nonexistent-djl-folder/')), undefined);
  });

  test('readiness is ok only when the database is reachable at the expected head', async () => {
    const config = { environment: 'local', build: 'b-1' };
    assert.deepEqual(await readiness({ db: stubDb([{ name: '032-x.sql' }]), config, expectedHead: '032-x.sql' }),
      { ok: true, status: 'ready', build: 'b-1', checks: { config: 'ok', database: 'ok', migrations: 'ok' } });
    const pending = await readiness({ db: stubDb([{ name: '031-x.sql' }]), config, expectedHead: '032-x.sql' });
    assert.equal(pending.ok, false);
    assert.equal(pending.checks.migrations, 'pending');
    const down = await readiness({ db: { query: async () => { throw new Error('connect ECONNREFUSED 10.0.0.5:5432 password=hunter2'); } }, config, expectedHead: '032-x.sql' });
    assert.deepEqual(down.checks, { config: 'ok', database: 'unavailable', migrations: 'unknown' });
    assert.ok(!JSON.stringify(down).includes('10.0.0.5') && !JSON.stringify(down).includes('hunter2'));
    const slow = await readiness({ db: { query: () => new Promise(() => {}) }, config, expectedHead: '032-x.sql', timeoutMs: 20 });
    assert.equal(slow.checks.database, 'unavailable');
    assert.equal((await readiness({ db: stubDb([]), config: undefined, expectedHead: '032-x.sql' })).checks.config, 'invalid');
    assert.equal((await readiness({ config })).checks.database, 'unavailable');
  });

  test('provider health is included without blocking on providers that cannot report', async () => {
    const config = { environment: 'local' };
    const result = await readiness({ db: stubDb([{ name: 'h.sql' }]), config, expectedHead: 'h.sql', timeoutMs: 20,
      providers: { travel: { health: async () => ({ ok: true }) }, payments: { health: async () => { throw new Error('x'); } }, keys: {}, 'Bad Name': {} } });
    assert.deepEqual(result.checks, { config: 'ok', database: 'ok', migrations: 'ok', provider_travel: 'ok', provider_payments: 'unavailable', provider_keys: 'unknown' });
    assert.equal(result.ok, false);
  });
});
