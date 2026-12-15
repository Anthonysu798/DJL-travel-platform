// npm run test:unit:no-db: the unit suite (tests/unit/**) with PostgreSQL unreachable. PM decision 34, V11-SPINE.3.
//
// 1. Every inherited database variable (DATABASE_URL, DATABASE_URL_FILE, PG*) is dropped and replaced with values
//    that point at 127.0.0.1:1, where nothing listens.
// 2. The port is probed first: if anything accepts a connection there, the run stops (it would not prove anything).
// 3. Each test process preloads tests/unit/support/no-database-guard.mjs, which fails that test file if any code
//    opens a TCP connection to a PostgreSQL port, even when the test tolerates the error.
// Exit code: the node --test exit code (0 only when every unit test passed and nothing tried to connect).
import { spawn } from 'node:child_process';
import net from 'node:net';
import { fileURLToPath, pathToFileURL } from 'node:url';

const apiRoot = fileURLToPath(new URL('..', import.meta.url));
const guard = pathToFileURL(fileURLToPath(new URL('../../../tests/unit/support/no-database-guard.mjs', import.meta.url))).href;
export const unreachable = Object.freeze({
  DATABASE_URL: 'postgresql://djl_unreachable@127.0.0.1:1/djl_mock',
  PGHOST: '127.0.0.1', PGPORT: '1', PGDATABASE: 'djl_mock', PGUSER: 'djl_unreachable', PGCONNECT_TIMEOUT: '1',
});

export function noDatabaseEnvironment(env = process.env) {
  const scrubbed = Object.fromEntries(Object.entries(env).filter(([name]) => !/^(PG|DATABASE_URL)/.test(name)));
  return { ...scrubbed, ...unreachable };
}

function refused(port, host = '127.0.0.1') {
  return new Promise(resolve => {
    const socket = net.connect({ port, host });
    socket.setTimeout(2_000);
    socket.once('connect', () => { socket.destroy(); resolve(false); });
    socket.once('timeout', () => { socket.destroy(); resolve(true); });
    socket.once('error', () => resolve(true));
  });
}

async function main() {
  if (!await refused(Number(unreachable.PGPORT))) {
    process.stderr.write('test:unit:no-db: something accepts connections on 127.0.0.1:1, so the database is not unreachable. Stop it and retry.\n');
    process.exit(1);
  }
  process.stdout.write('test:unit:no-db: DATABASE_URL and PG* point at 127.0.0.1:1 (refused); the no-database guard is preloaded.\n');
  const child = spawn(process.execPath, ['--import', guard, '--test', '../../tests/unit/**/*.test.mjs'], {
    cwd: apiRoot, env: noDatabaseEnvironment(), stdio: 'inherit',
  });
  child.on('exit', (code, signal) => process.exit(signal ? 1 : code ?? 1));
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) await main();
