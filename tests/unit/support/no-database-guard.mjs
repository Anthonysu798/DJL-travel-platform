// Preloaded into every test process by services/api/scripts/test-unit-no-db.mjs (npm run test:unit:no-db).
// PM decision 34, V11-SPINE.3: the unit suite runs with PostgreSQL unreachable and must never even try to reach it.
//
// Any TCP connection to a PostgreSQL port (the unreachable one the runner configures, 5432 or the local stack's
// 55439) is refused like a closed port and marks this test process failed (exit code 1), so a test that tolerates
// the connection error still fails the run. Loopback connections to the ephemeral ports unit tests listen on are
// untouched. Not a test file: node --test only runs *.test.mjs.
import net from 'node:net';

function portOf(url) {
  try {
    const port = Number(new URL(url).port);
    return Number.isInteger(port) && port > 0 ? port : undefined;
  } catch {
    return undefined;
  }
}

export const guardedPorts = new Set([1, 5432, 55439, Number(process.env.PGPORT), portOf(process.env.DATABASE_URL)]
  .filter(port => Number.isInteger(port) && port > 0));

// Socket#connect is called as connect(options[, cb]), connect(port[, host][, cb]), connect(path[, cb]) or, from
// net.connect(), with Node's normalized [options, cb] array.
export function requestedPort(args) {
  const first = Array.isArray(args[0]) ? args[0][0] : args[0];
  if (first && typeof first === 'object') return first.path ? undefined : Number(first.port);
  if (typeof first === 'number' || (typeof first === 'string' && /^[0-9]+$/.test(first))) return Number(first);
  return undefined;
}

// Ports this process is itself listening on. 55439 lies inside the ephemeral port ranges of macOS and Linux, so a
// test server started with listen(0) can be given it when the local stack is down (CI); a test that then talks to
// its own server is not reaching PostgreSQL and must not fail the run.
const ownPorts = new Set();
const listen = net.Server.prototype.listen;
net.Server.prototype.listen = function trackedListen(...args) {
  this.once('listening', () => {
    const address = this.address();
    if (!address || typeof address !== 'object') return;
    ownPorts.add(address.port);
    this.once('close', () => ownPorts.delete(address.port));
  });
  return listen.apply(this, args);
};

const attempts = [];
const connect = net.Socket.prototype.connect;
net.Socket.prototype.connect = function guardedConnect(...args) {
  const port = requestedPort(args);
  if (!guardedPorts.has(port) || ownPorts.has(port)) return connect.apply(this, args);
  attempts.push(port);
  process.exitCode = 1;
  process.stderr.write(`NO_DATABASE_GUARD: a unit test opened a connection to PostgreSQL port ${port}.\n`);
  const refused = Object.assign(new Error(`connect ECONNREFUSED (no-database guard, port ${port})`), { code: 'ECONNREFUSED' });
  process.nextTick(() => this.destroy(refused));
  return this;
};

process.on('exit', () => {
  if (attempts.length) {
    process.exitCode = 1;
    process.stderr.write(`NO_DATABASE_GUARD: ${attempts.length} PostgreSQL connection attempt(s); this test file fails.\n`);
  }
});
