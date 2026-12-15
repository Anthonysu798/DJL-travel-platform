// Unit tests for the test-only delay proxy, infra/local/qa-delay-proxy.py (PM decision 51b), against a fake API on
// loopback. Allowed and denied cases: pass-through, held requests and answers, a client giving up during a hold,
// injected 503 and 429 (with and without Retry-After), a dropped connection, the POST /v1/bookings 409 rewrites (with
// the API's own words), use counts, live rule changes, binding and the refused configurations. PM decision 57: one
// Server and one Date header per answer, a use spent only by a forwarded or answered request, and every rules-file
// write restarting the use counts.
import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { once } from 'node:events';
import { createServer, request as httpRequest } from 'node:http';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { tooManyRequests } from '../../../services/api/src/security/throttle.mjs';
import { errorResponse } from '../../../services/api/src/http/respond.mjs';

const root = fileURLToPath(new URL('../../../', import.meta.url));
const script = join(root, 'infra/local/qa-delay-proxy.py');
const work = mkdtempSync(join(tmpdir(), 'djl-qa-proxy-'));
const sleep = ms => new Promise(done => setTimeout(done, ms));
const tripId = '0f8fad5b-d9cb-469f-a165-70867728950e';

// A fake API: records each request it receives and answers 200 JSON (202 for a purchase).
const seen = [];
const upstream = createServer((request, response) => {
  const chunks = [];
  request.on('data', chunk => chunks.push(chunk));
  request.on('end', () => {
    seen.push({ method: request.method, url: request.url, headers: request.headers, body: Buffer.concat(chunks).toString(), at: Date.now() });
    const purchase = request.method === 'POST' && request.url === '/v1/bookings';
    if (request.url.startsWith('/v1/headers')) {
      // An API answer with its own Server and Date, twice each (PM decision 57): the proxy must pass one of each.
      response.sendDate = false;
      response.writeHead(200, ['Content-Type', 'application/json', 'Server', 'fake-api', 'Server', 'fake-api-2',
        'Date', 'Wed, 09 Dec 2026 15:00:00 GMT', 'Date', 'Wed, 09 Dec 2026 15:00:01 GMT', 'X-Upstream', 'fake']);
      response.end('{}');
      return;
    }
    response.writeHead(purchase ? 202 : 200, { 'Content-Type': 'application/json', 'X-Upstream': 'fake', 'Set-Cookie': 'a=1; HttpOnly' });
    response.end(JSON.stringify(purchase ? { id: tripId, status: 'pending' } : { items: [], path: request.url }));
  });
});
upstream.listen(0, '127.0.0.1');
await once(upstream, 'listening');
const upstreamOrigin = `http://127.0.0.1:${upstream.address().port}`;

const started = [];
async function startProxy(args, { rules } = {}) {
  const log = join(work, `proxy-${started.length}.log`);
  const rulesFile = join(work, `rules-${started.length}.json`);
  if (rules !== undefined) writeFileSync(rulesFile, JSON.stringify({ rules }));
  const child = spawn('python3', [script, '--port', '0', '--upstream', upstreamOrigin, '--log', log,
    ...(rules !== undefined ? ['--rules', rulesFile] : []), ...args], { stdio: ['ignore', 'pipe', 'pipe'], env: { ...process.env, PYTHONDONTWRITEBYTECODE: '1' } });
  started.push(child);
  let stderr = '';
  child.stderr.on('data', chunk => { stderr += chunk; });
  const line = await new Promise((resolve, reject) => {
    let out = '';
    child.stdout.on('data', chunk => { out += chunk; if (out.includes('\n')) resolve(out.split('\n')[0]); });
    child.once('exit', code => reject(new Error(`proxy exited ${code}: ${stderr}`)));
  });
  const [, host, port] = /^LISTENING http:\/\/([\d.]+):(\d+) -> /.exec(line) ?? [];
  assert.ok(port, line);
  return { child, host, origin: `http://127.0.0.1:${port}`, log: () => readFileSync(log, 'utf8'), rulesFile };
}
const refused = args => spawnSync('python3', [script, '--upstream', upstreamOrigin, ...args], { encoding: 'utf8', timeout: 20_000,
  env: { ...process.env, PYTHONDONTWRITEBYTECODE: '1' } });
const json = async response => ({ status: response.status, headers: response.headers, body: await response.json() });

test.after(() => {
  for (const child of started) child.kill();
  upstream.close();
  rmSync(work, { recursive: true, force: true });
});

test('allowed: with no matching rule every request passes unchanged; the log has no query, header, body or id', async () => {
  const proxy = await startProxy([], { rules: [{ method: 'GET', path: '/v1/cars', status: 503 }] });
  seen.length = 0;
  const get = await json(await fetch(`${proxy.origin}/v1/hotels?destination=Belize%20City&guests=2`, { headers: { Authorization: 'Bearer secret-token' } }));
  assert.deepEqual([get.status, get.body.path], [200, '/v1/hotels?destination=Belize%20City&guests=2']);
  assert.equal(get.headers.get('x-upstream'), 'fake');
  assert.equal(get.headers.get('set-cookie'), 'a=1; HttpOnly');
  const body = JSON.stringify({ quoteId: 'q1', passengerName: 'Synthetic Person' });
  const post = await json(await fetch(`${proxy.origin}/v1/bookings`, { method: 'POST', body,
    headers: { 'Content-Type': 'application/json', 'Idempotency-Key': 'k-123', Authorization: 'Bearer secret-token' } }));
  assert.deepEqual([post.status, post.body.id], [202, tripId]);
  const [first, second] = seen;
  assert.equal(first.headers.authorization, 'Bearer secret-token');
  assert.equal(first.headers.host, upstreamOrigin.slice('http://'.length));
  assert.deepEqual([second.method, second.url, second.body, second.headers['idempotency-key']], ['POST', '/v1/bookings', body, 'k-123']);
  const trip = await fetch(`${proxy.origin}/v1/trips/${tripId}`);
  assert.equal(trip.status, 200);
  const log = proxy.log();
  assert.match(log, /GET \/v1\/hotels pass: 200/);
  assert.match(log, /GET \/v1\/trips\/\[id\] pass: 200/);
  for (const secret of ['Belize', 'destination', 'secret-token', 'Synthetic Person', 'k-123', tripId]) assert.ok(!log.includes(secret), secret);
});

test('allowed: holdRequestMs holds only the matching request (path and query) before the API sees it', async () => {
  const proxy = await startProxy([], { rules: [{ method: 'GET', path: '/v1/hotels', query: { refundable: 'true' }, holdRequestMs: 700 }] });
  seen.length = 0;
  let sent = Date.now();
  await fetch(`${proxy.origin}/v1/hotels?destination=x`);
  assert.ok(seen[0].at - sent < 400, `an unmatched request is not held (${seen[0].at - sent} ms)`);
  sent = Date.now();
  const held = await fetch(`${proxy.origin}/v1/hotels?destination=x&refundable=true`);
  assert.equal(held.status, 200);
  assert.ok(seen[1].at - sent >= 650, `the API saw the held request after ${seen[1].at - sent} ms`);
  assert.match(proxy.log(), /GET \/v1\/hotels hold-request 700ms: 200/);
});

test('denied: a request whose client gives up during the hold never reaches the API', async () => {
  const proxy = await startProxy([], { rules: [{ path: '/v1/flights', holdRequestMs: 1500 }] });
  seen.length = 0;
  await assert.rejects(fetch(`${proxy.origin}/v1/flights?origin=YYZ`, { signal: AbortSignal.timeout(200) }));
  await sleep(1900);
  assert.deepEqual(seen, [], 'the abandoned request was forwarded');
  assert.match(proxy.log(), /GET \/v1\/flights hold-request 1500ms: client gave up during the hold; not forwarded/);
});

test('allowed: holdResponseMs lets the API act at once and holds its answer', async () => {
  const proxy = await startProxy(['--method', 'GET', '--path', '/v1/cars', '--hold-response-ms', '700']);
  seen.length = 0;
  const sent = Date.now();
  const response = await fetch(`${proxy.origin}/v1/cars?pickup=YYZ`);
  const received = Date.now();
  assert.equal(response.status, 200);
  assert.ok(seen[0].at - sent < 400, `the API saw it after ${seen[0].at - sent} ms`);
  assert.ok(received - sent >= 650, `the answer came after ${received - sent} ms`);
});

test('allowed: an injected 503 and 429 answer in the API envelope without forwarding; Retry-After only when set', async () => {
  const proxy = await startProxy([], { rules: [
    { path: '/v1/hotels', query: { refundable: 'true' }, status: 503, times: 1 },
    { path: '/v1/hotels', query: { refundable: 'true' }, status: 503, retryAfter: 7, times: 1 },
    { path: '/v1/cars', status: 429, retryAfter: 5, times: 1 },
    { path: '/v1/cars', status: 429, times: 1 },
  ] });
  seen.length = 0;
  const plain = await json(await fetch(`${proxy.origin}/v1/hotels?refundable=true`));
  assert.deepEqual([plain.status, plain.body], [503, { error: { code: 'PROVIDER_UNAVAILABLE', message: errorResponse(new Error('x')).body.error.message } }]);
  assert.equal(plain.body.error.message, 'The service is temporarily unavailable.');
  assert.equal(plain.headers.get('retry-after'), null);
  const hinted = await json(await fetch(`${proxy.origin}/v1/hotels?refundable=true`));
  assert.deepEqual([hinted.status, hinted.headers.get('retry-after')], [503, '7']);
  const limited = await json(await fetch(`${proxy.origin}/v1/cars?refundable=true`));
  assert.deepEqual([limited.status, limited.headers.get('retry-after')], [429, '5']);
  // The API's own RATE_LIMITED words (security/throttle.mjs).
  assert.deepEqual(limited.body, { error: { code: 'RATE_LIMITED', message: tooManyRequests(5).message } });
  assert.equal(limited.headers.get('content-type'), 'application/json; charset=utf-8');
  const bare = await json(await fetch(`${proxy.origin}/v1/cars?refundable=true`));
  assert.deepEqual([bare.status, bare.headers.get('retry-after'), bare.body.error.code], [429, null, 'RATE_LIMITED']);
  assert.deepEqual(seen, [], 'injected answers are never forwarded');
  // Uses spent: the same request now passes.
  assert.equal((await fetch(`${proxy.origin}/v1/cars?refundable=true`)).status, 200);
  assert.equal(seen.length, 1);
});

test('allowed: drop closes the connection with no answer and forwards nothing', async () => {
  const proxy = await startProxy(['--path', '/v1/flights', '--drop', '--times', '1']);
  seen.length = 0;
  await assert.rejects(fetch(`${proxy.origin}/v1/flights?origin=YYZ`));
  assert.deepEqual(seen, []);
  assert.equal((await fetch(`${proxy.origin}/v1/flights?origin=YYZ`)).status, 200, 'times 1: the next request passes');
});

test('allowed: POST /v1/bookings answers 409 IDEMPOTENCY_CONFLICT or QUOTE_USED in the API\'s words; other requests are untouched', async () => {
  const service = readFileSync(join(root, 'services/api/src/modules/bookings/service.mjs'), 'utf8');
  const apiMessage = code => new RegExp(`ServiceError\\('${code}', 409, '([^']+)'\\)`).exec(service)?.[1];
  const proxy = await startProxy([], { rules: [
    { rewrite: 'IDEMPOTENCY_CONFLICT', times: 1 },
    { method: 'POST', path: '/v1/bookings', rewrite: 'QUOTE_USED', forward: false, times: 1 },
  ] });
  seen.length = 0;
  const quote = await fetch(`${proxy.origin}/v1/quotes`, { method: 'POST', body: '{}', headers: { 'Content-Type': 'application/json' } });
  assert.equal(quote.status, 200, 'a quote is not a purchase');
  const listed = await fetch(`${proxy.origin}/v1/bookings`);
  assert.equal(listed.status, 200, 'GET /v1/bookings is not rewritten');
  const conflict = await json(await fetch(`${proxy.origin}/v1/bookings`, { method: 'POST', body: '{"quoteId":"q"}', headers: { 'Content-Type': 'application/json' } }));
  assert.deepEqual(conflict, { ...conflict, status: 409, body: { error: { code: 'IDEMPOTENCY_CONFLICT', message: apiMessage('IDEMPOTENCY_CONFLICT') } } });
  assert.equal(seen.filter(r => r.method === 'POST' && r.url === '/v1/bookings').length, 1, 'by default the purchase reaches the API first');
  const used = await json(await fetch(`${proxy.origin}/v1/bookings`, { method: 'POST', body: '{"quoteId":"q"}', headers: { 'Content-Type': 'application/json' } }));
  assert.deepEqual([used.status, used.body], [409, { error: { code: 'QUOTE_USED', message: apiMessage('QUOTE_USED') } }]);
  assert.equal(seen.filter(r => r.method === 'POST' && r.url === '/v1/bookings').length, 1, 'forward: false never sends the purchase');
  const log = proxy.log();
  assert.match(log, /POST \/v1\/bookings rewrite 409 IDEMPOTENCY_CONFLICT: answered 409 IDEMPOTENCY_CONFLICT in place of the API's 202/);
  assert.match(log, /POST \/v1\/bookings rewrite 409 QUOTE_USED \(not forwarded\): answered 409 QUOTE_USED \(not forwarded\)/);
  assert.equal((await fetch(`${proxy.origin}/v1/bookings`, { method: 'POST', body: '{}' })).status, 202, 'uses spent: purchases pass again');
});

test('allowed: a rules file change applies without a restart; an invalid edit keeps the previous rules', async () => {
  const proxy = await startProxy([], { rules: [] });
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 200);
  writeFileSync(proxy.rulesFile, JSON.stringify({ rules: [{ path: '/v1/hotels', status: 503 }] }));
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 503);
  writeFileSync(proxy.rulesFile, '{"rules": [{"path": "/v1/hotels", "status": 200}]}');
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 503, 'an invalid edit keeps the last good rules');
  assert.match(proxy.log(), /rules file invalid, keeping the previous rules: rule 1: status is an error status from 400 to 599/);
  writeFileSync(proxy.rulesFile, JSON.stringify({ rules: [] }));
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 200);
  // Deleting the file while the proxy runs clears the rules (independent review, wave 2k).
  writeFileSync(proxy.rulesFile, JSON.stringify({ rules: [{ path: '/v1/hotels', status: 503 }] }));
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 503);
  rmSync(proxy.rulesFile);
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 200, 'a deleted rules file clears the rules');
});

test('binding: 127.0.0.1 by default and 0.0.0.0 only on request; nothing else is accepted', async () => {
  const local = await startProxy(['--path', '/x', '--drop']);
  assert.equal(local.host, '127.0.0.1');
  // The all-interfaces case is read from --print-config, so the test never listens beyond loopback itself.
  const config = args => JSON.parse(refused(['--port', '0', '--path', '/x', '--drop', ...args, '--print-config']).stdout);
  assert.equal(config([]).host, '127.0.0.1');
  assert.equal(config(['--host', '0.0.0.0']).host, '0.0.0.0');
  assert.deepEqual(config(['--host', '0.0.0.0']).rules.map(rule => [rule.path, rule.drop]), [['/x', true]]);
  for (const host of ['192.168.1.20', '::', 'localhost']) {
    const result = refused(['--host', host, '--port', '0']);
    assert.notEqual(result.status, 0, host);
    assert.match(result.stderr, /invalid choice/, host);
  }
});

test('denied: refused configurations (non-loopback upstream, shared ports, rewrite off POST /v1/bookings, bad rules)', () => {
  const cases = [
    [['--upstream', 'http://203.0.113.5:4300', '--port', '0'], /upstream must be a loopback http origin/],
    [['--upstream', 'https://127.0.0.1:4300', '--port', '0'], /upstream must be a loopback http origin/],
    [['--port', '3000'], /refusing port 3000/],
    [['--port', '55439'], /refusing port 55439/],
    [['--port', '0', '--method', 'GET', '--path', '/v1/hotels', '--rewrite', 'QUOTE_USED'], /rewrite applies to POST \/v1\/bookings only/],
    [['--port', '0', '--path', '/v1/hotels', '--status', '200'], /status is an error status from 400 to 599/],
    [['--port', '0', '--path', '/v1/hotels', '--status', '500', '--retry-after', '3'], /retryAfter needs status 429 or 503/],
    [['--port', '0', '--path', '/v1/hotels', '--status', '503', '--drop'], /choose one of status, drop and rewrite/],
    [['--port', '0', '--path', '/v1/hotels'], /needs an action flag/],
    [['--port', '0', '--path', 'v1/hotels', '--drop'], /path starts with "\/"/],
  ];
  for (const [args, message] of cases) {
    const result = refused(args);
    assert.notEqual(result.status, 0, args.join(' '));
    assert.match(result.stderr, message, args.join(' '));
  }
  const file = join(work, 'bad-rules.json');
  for (const [rules, message] of [
    [{ rules: [{ path: '/v1/hotels', status: 503, extra: 1 }] }, /unknown key\(s\): extra/],
    [{ rules: [{ path: '/v1/hotels' }] }, /has no action/],
    [{ rules: [{ rewrite: 'SOLD_OUT' }] }, /rewrite is one of IDEMPOTENCY_CONFLICT, QUOTE_USED/],
    [{ rules: [{ path: '/v1/hotels', holdRequestMs: -1 }] }, /holdRequestMs is a whole number of ms/],
    [{ rules: [{ path: '/v1/hotels', status: 503, forward: false }] }, /forward applies to rewrite rules only/],
  ]) {
    writeFileSync(file, JSON.stringify(rules));
    const result = refused(['--port', '0', '--rules', file]);
    assert.notEqual(result.status, 0, JSON.stringify(rules));
    assert.match(result.stderr, message, JSON.stringify(rules));
  }
  // Independent review, wave 2k: a mistyped --rules path is refused at start instead of a proxy that injects nothing.
  const missing = refused(['--port', '0', '--rules', join(work, 'no-such-rules.json'), '--print-config']);
  assert.notEqual(missing.status, 0, 'a missing rules file starts nothing');
  assert.match(missing.stderr, /rules file not found \(--rules\)/);
  assert.equal(missing.stdout, '', 'nothing is configured or listened on');
});

// ---------------------------------------------------------------------------------------------------------------
// PM decision 57.

/** One request through node:http, so repeated headers stay visible (fetch joins them): status and raw header pairs. */
function rawRequest(origin, path, { method = 'GET' } = {}) {
  return new Promise((resolve, reject) => {
    const sent = httpRequest(origin + path, { method, agent: false }, response => {
      const pairs = [];
      for (let i = 0; i < response.rawHeaders.length; i += 2) pairs.push([response.rawHeaders[i].toLowerCase(), response.rawHeaders[i + 1]]);
      response.resume();
      response.on('end', () => resolve({ status: response.statusCode, pairs }));
    });
    sent.on('error', reject);
    sent.end();
  });
}
const named = (pairs, name) => pairs.filter(([key]) => key === name).map(([, value]) => value);

test('decision 57, allowed: every answer carries exactly one Server and one Date header', async () => {
  const proxy = await startProxy([], { rules: [
    { path: '/v1/cars', status: 503, retryAfter: 2 },
    { rewrite: 'QUOTE_USED', forward: false },
    { path: '/v1/flights', holdResponseMs: 200 },
  ] });
  // Forwarded (the fake API sends its own Date and no Server), held and forwarded, injected, rewritten.
  for (const [path, method, status] of [['/v1/hotels?x=1', 'GET', 200], ['/v1/flights', 'GET', 200], ['/v1/cars', 'GET', 503],
    ['/v1/bookings', 'POST', 409], ['/v1/trips/' + tripId, 'HEAD', 200]]) {
    const { status: got, pairs } = await rawRequest(proxy.origin, path, { method });
    assert.equal(got, status, path);
    assert.equal(named(pairs, 'server').length, 1, `${method} ${path}: Server ${JSON.stringify(named(pairs, 'server'))}`);
    assert.equal(named(pairs, 'date').length, 1, `${method} ${path}: Date ${JSON.stringify(named(pairs, 'date'))}`);
    assert.ok(!Number.isNaN(Date.parse(named(pairs, 'date')[0])), 'an HTTP date');
  }
  // The proxy names itself only where the API sent no Server; the API's own Date is kept.
  const forwarded = await rawRequest(proxy.origin, '/v1/hotels');
  assert.deepEqual(named(forwarded.pairs, 'server'), ['djl-qa-delay-proxy']);
});

test('decision 57, denied: no second Server or Date next to the API\'s own, even when the API repeats them', async () => {
  const proxy = await startProxy([], { rules: [] });
  const { status, pairs } = await rawRequest(proxy.origin, '/v1/headers');
  assert.equal(status, 200);
  assert.deepEqual(named(pairs, 'server'), ['fake-api'], 'the API\'s first Server, and not the proxy\'s');
  assert.deepEqual(named(pairs, 'date'), ['Wed, 09 Dec 2026 15:00:00 GMT'], 'the API\'s first Date, and not the proxy\'s');
  assert.deepEqual(named(pairs, 'x-upstream'), ['fake'], 'other headers still pass');
});

test('decision 57, allowed: a held request that is forwarded or answered spends its use', async () => {
  const proxy = await startProxy([], { rules: [
    { path: '/v1/hotels', holdRequestMs: 400, times: 1 },
    { path: '/v1/cars', status: 503, holdResponseMs: 300, times: 1 },
  ] });
  seen.length = 0;
  let sent = Date.now();
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 200);
  assert.ok(Date.now() - sent >= 350, 'the first request was held');
  sent = Date.now();
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 200);
  assert.ok(Date.now() - sent < 300, `times 1: the second request is not held (${Date.now() - sent} ms)`);
  assert.equal((await fetch(`${proxy.origin}/v1/cars`)).status, 503);
  assert.equal((await fetch(`${proxy.origin}/v1/cars`)).status, 200, 'the injected answer spent the use');
});

test('decision 57, denied: a client that gives up during a hold spends no use, and a use in flight is reserved', async () => {
  const proxy = await startProxy([], { rules: [
    { path: '/v1/flights', holdRequestMs: 1200, times: 1 },
    { path: '/v1/cars', status: 429, retryAfter: 5, holdResponseMs: 1200, times: 1 },
  ] });
  seen.length = 0;
  // Gave up during the request hold: never forwarded and the rule is still armed for the next request.
  await assert.rejects(fetch(`${proxy.origin}/v1/flights?try=1`, { signal: AbortSignal.timeout(150) }));
  await sleep(300);
  let sent = Date.now();
  assert.equal((await fetch(`${proxy.origin}/v1/flights?try=2`)).status, 200);
  assert.ok(Date.now() - sent >= 1100, `the second request was held too (${Date.now() - sent} ms)`);
  assert.deepEqual(seen.map(r => r.url), ['/v1/flights?try=2'], 'the abandoned request never reached the API');
  sent = Date.now();
  assert.equal((await fetch(`${proxy.origin}/v1/flights?try=3`)).status, 200);
  assert.ok(Date.now() - sent < 600, 'the use is spent now');
  // Gave up before an injected answer: still armed.
  await assert.rejects(fetch(`${proxy.origin}/v1/cars`, { signal: AbortSignal.timeout(150) }));
  await sleep(300);
  assert.equal((await fetch(`${proxy.origin}/v1/cars`)).status, 429);
  assert.equal((await fetch(`${proxy.origin}/v1/cars`)).status, 200);
  assert.match(proxy.log(), /GET \/v1\/flights hold-request 1200ms: client gave up during the hold; not forwarded, use not spent/);
  assert.match(proxy.log(), /GET \/v1\/cars hold-answer 1200ms, inject 429 Retry-After 5: client gave up; injected answer discarded, use not spent/);
  // Reserved: while one matched request is held, a concurrent one is not matched again (times is never exceeded).
  writeFileSync(proxy.rulesFile, JSON.stringify({ rules: [{ path: '/v1/hotels', holdRequestMs: 700, times: 1 }] }));
  const started = Date.now();
  const [held, other] = await Promise.all([
    fetch(`${proxy.origin}/v1/hotels?first`).then(() => Date.now() - started),
    sleep(150).then(() => fetch(`${proxy.origin}/v1/hotels?second`)).then(() => Date.now() - started),
  ]);
  assert.ok(held >= 650, `the first was held (${held} ms)`);
  assert.ok(other < 600, `the concurrent second passed at once (${other} ms)`);
});

// Independent review (wave 2l): the answer hold after the request left the proxy, on both sides of the rule. A
// forwarded request spends its use even when its client gives up while the answer is held (the API already acted on
// it); a 409 rewrite that is not forwarded spends nothing when its client gives up while that answer is held.
test('decision 57, allowed: a forwarded request spends its use even when its client gives up during the answer hold', async () => {
  const proxy = await startProxy([], { rules: [{ path: '/v1/hotels', holdResponseMs: 1200, times: 1 }] });
  seen.length = 0;
  await assert.rejects(fetch(`${proxy.origin}/v1/hotels?try=1`, { signal: AbortSignal.timeout(300) }));
  await sleep(300);
  assert.deepEqual(seen.map(r => r.url), ['/v1/hotels?try=1'], 'the API saw the first request before its answer was held');
  const sent = Date.now();
  assert.equal((await fetch(`${proxy.origin}/v1/hotels?try=2`)).status, 200);
  assert.ok(Date.now() - sent < 600, `times 1: the use went with the forwarded request, so this one is not held (${Date.now() - sent} ms)`);
  assert.match(proxy.log(), /GET \/v1\/hotels hold-answer 1200ms: upstream answered 200; client gave up during the hold, answer discarded \(/);
  assert.doesNotMatch(proxy.log(), /use not spent/);
});

test('decision 57, denied: a 409 rewrite that is not forwarded spends no use when its client gives up during the answer hold', async () => {
  const proxy = await startProxy([], { rules: [{ rewrite: 'QUOTE_USED', forward: false, holdResponseMs: 1200, times: 1 }] });
  const purchase = signal => fetch(`${proxy.origin}/v1/bookings`, { method: 'POST', body: '{"quoteId":"q"}',
    headers: { 'Content-Type': 'application/json' }, ...(signal ? { signal } : {}) });
  seen.length = 0;
  await assert.rejects(purchase(AbortSignal.timeout(200)));
  await sleep(300);
  assert.match(proxy.log(), /POST \/v1\/bookings hold-answer 1200ms, rewrite 409 QUOTE_USED \(not forwarded\): upstream answered None; client gave up during the hold, answer discarded, use not spent/);
  const sent = Date.now();
  const used = await purchase();
  assert.equal(used.status, 409, 'still armed: the abandoned request spent nothing');
  assert.equal((await used.json()).error.code, 'QUOTE_USED');
  assert.ok(Date.now() - sent >= 1100, `the answer was held again (${Date.now() - sent} ms)`);
  assert.equal((await purchase()).status, 202, 'the answered rewrite spent the use: the next purchase reaches the API');
  assert.equal(seen.filter(r => r.method === 'POST').length, 1, 'only the purchase after the spent use reached the API');
});

test('decision 57, allowed: every write to the rules file restarts the use counts, identical content included', async () => {
  const rules = [{ path: '/v1/hotels', status: 503, times: 1 }];
  const proxy = await startProxy([], { rules });
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 503);
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 200);
  for (let round = 0; round < 2; round++) {
    writeFileSync(proxy.rulesFile, JSON.stringify({ rules }));          // byte for byte the same file
    assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 503, `re-armed by write ${round + 1}`);
    assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 200);
  }
  assert.equal(proxy.log().match(/rules loaded: 1 rule\(s\), use counts reset/g).length, 3);
});

test('decision 57, denied: without a write the counts never restart, and an invalid write keeps them', async () => {
  const rules = [{ path: '/v1/hotels', status: 503, times: 1 }];
  const proxy = await startProxy([], { rules });
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 503);
  for (let i = 0; i < 3; i++) assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 200, 'no write, no reset');
  writeFileSync(proxy.rulesFile, '{"rules": [');                       // an invalid edit
  assert.equal((await fetch(`${proxy.origin}/v1/hotels`)).status, 200, 'the previous rules stay, with their spent use');
  assert.match(proxy.log(), /rules file invalid, keeping the previous rules/);
  assert.equal(proxy.log().match(/rules loaded/g).length, 1);
});
