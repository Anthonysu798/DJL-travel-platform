import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createServer } from 'node:net';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import { noDatabaseEnvironment, unreachable } from '../../../services/api/scripts/test-unit-no-db.mjs';

// PM decision 34: npm run test:unit:no-db preloads tests/unit/support/no-database-guard.mjs into every test process.
// These tests run the guard in a child process (only PATH from this process) and prove it fails a process that
// tries to reach PostgreSQL, even when the code swallows the connection error, while other loopback traffic works.
const guard = new URL('../support/no-database-guard.mjs', import.meta.url).href;

function run(script, env = {}) {
  return spawnSync(process.execPath, ['--import', guard, '--input-type=module', '-e', script], {
    env: { PATH: process.env.PATH, ...env }, encoding: 'utf8', timeout: 15_000,
  });
}

// Each script connects and swallows any error, the way a tolerant test would.
const tolerant = connect => `
import net from 'node:net';
const socket = ${connect};
await new Promise(resolve => { socket.once('error', resolve); socket.once('connect', () => { socket.destroy(); resolve(); }); });
`;

test('a process that connects to the unreachable port or 5432 fails, even when it swallows the error', () => {
  for (const connect of ["net.connect({ port: 1, host: '127.0.0.1' })", "new net.Socket().connect(5432, '127.0.0.1')",
    "net.createConnection('1', '127.0.0.1')"]) {
    const result = run(tolerant(connect));
    assert.equal(result.status, 1, connect + ': ' + result.stderr);
    assert.match(result.stderr, /NO_DATABASE_GUARD: a unit test opened a connection to PostgreSQL port (1|5432)\./, connect);
  }
});

test('the port named by DATABASE_URL or PGPORT is guarded too', () => {
  const result = run(tolerant("net.connect({ port: 6543, host: '127.0.0.1' })"), { DATABASE_URL: 'postgresql://x@127.0.0.1:6543/djl_mock' });
  assert.equal(result.status, 1, result.stderr);
  assert.equal(run(tolerant("net.connect({ port: 6544, host: '127.0.0.1' })"), { PGPORT: '6544' }).status, 1);
});

test('loopback connections to other ports and processes that never connect pass', async () => {
  const server = createServer(socket => socket.end());
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  try {
    const { port } = server.address();
    const result = run(tolerant(`net.connect({ port: ${port}, host: '127.0.0.1' })`));
    assert.equal(result.status, 0, result.stderr);
    assert.equal(result.stderr, '');
  } finally {
    await new Promise(resolve => server.close(resolve));
  }
  assert.equal(run('process.exitCode = 0;').status, 0);
});

test('a guarded port this process is itself listening on is not PostgreSQL: a test talking to its own server passes', async () => {
  // A free port stands in for 55439 handed to a test server by listen(0) while the local stack is down.
  const probe = createServer();
  await new Promise(resolve => probe.listen(0, '127.0.0.1', resolve));
  const { port } = probe.address();
  await new Promise(resolve => probe.close(resolve));
  // The process listens on the guarded port, then connects to it while its server is open (or after closing it).
  const ownServer = closedFirst => `
import net from 'node:net';
const server = net.createServer(socket => socket.end());
await new Promise(resolve => server.listen(${port}, '127.0.0.1', resolve));
${closedFirst ? 'await new Promise(resolve => server.close(resolve));' : ''}
const socket = net.connect({ port: ${port}, host: '127.0.0.1' });
await new Promise(resolve => { socket.once('error', resolve); socket.once('connect', () => { socket.destroy(); resolve(); }); });
${closedFirst ? '' : 'await new Promise(resolve => server.close(resolve));'}
`;
  const own = run(ownServer(false), { PGPORT: String(port) });
  assert.equal(own.status, 0, own.stderr);
  assert.equal(own.stderr, '');
  // Once its server has closed, the port is guarded again.
  const closed = run(ownServer(true), { PGPORT: String(port) });
  assert.equal(closed.status, 1, closed.stderr);
  assert.match(closed.stderr, new RegExp(`NO_DATABASE_GUARD: a unit test opened a connection to PostgreSQL port ${port}\\.`));
});

test('the no-db runner replaces every inherited database variable with the unreachable values', () => {
  const env = noDatabaseEnvironment({ PATH: '/bin', DATABASE_URL: 'postgresql://u@127.0.0.1:55439/djl_mock', DATABASE_URL_FILE: '/run/x',
    PGHOST: 'db.example', PGPASSWORD: 'synthetic-canary', PGSSLMODE: 'require', HOME: '/home/u' });
  assert.deepEqual(env, { PATH: '/bin', HOME: '/home/u', ...unreachable });
  assert.equal(new URL(env.DATABASE_URL).port, '1');
  assert.equal(env.PGPORT, '1');
  assert.ok(!JSON.stringify(env).includes('synthetic-canary'));
  assert.ok(fileURLToPath(guard).endsWith('tests/unit/support/no-database-guard.mjs'));
});
