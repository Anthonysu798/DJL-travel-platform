import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import { childProcessCalls, forbiddenChains, importedNames, importsOf, usesChildProcess, withoutComments } from './support/import-graph.mjs';

// Unit tests run with no PostgreSQL, no network and a fixed clock (PM decision 34, V11-SPINE.3).
// Scope: every test file under tests/unit/** and tests/security/unit/** (the api-unit, api-contract and security-unit
// rows). Static half: no test reaches the database driver or the pool module through its imports, except the files
// allowlisted below, which import a module on that path for pure helpers and never open a pool. Runtime half:
// `npm --prefix services/api run test:unit:no-db` runs tests/unit/** with DATABASE_URL and PG* pointing at
// 127.0.0.1:1 and a preload that fails any test process that tries to connect.
const repoRoot = fileURLToPath(new URL('../../../', import.meta.url));
const roots = ['tests/unit', 'tests/security/unit'].map(path => join(repoRoot, path));
const isDatabase = (specifier, target) => specifier === 'pg' || specifier.startsWith('pg/') || /[\\/]src[\\/]db\.mjs$/.test(target);

// Bindings that open a pool or start the process that does: an allowlisted file may never import them.
const connecting = new Set(['openDatabase', 'main', 'bookingApi', '*', 'default']);

// Files that import a module on the path to src/db.mjs (and so pg) without connecting. Each entry names, per module
// the test imports directly, the exact bindings it uses, and why none of them opens a pool. A new import from such a
// module, or a new file on the path, fails this test until it is reviewed and listed here.
const importsWithoutConnecting = {
  'tests/unit/integrations/db-config.test.mjs': {
    via: { 'services/api/src/db.mjs': ['poolOptions', 'settingsFromEnvironment'] },
    reason: 'pure parsers that turn validated variables into pool options; openDatabase() is never called',
  },
  'tests/unit/integrations/ports.test.mjs': {
    via: { 'services/api/src/workers/inbox.mjs': ['webhookSignature'] },
    reason: 'computes a webhook HMAC; inbox processing (which queries) never runs',
  },
  'tests/unit/platform/health-routes.test.mjs': {
    via: { 'services/api/src/server.mjs': ['readinessComponents'] },
    reason: 'builds readiness components around an in-memory database double; main() never runs',
  },
  'tests/unit/platform/worker-shutdown.test.mjs': {
    via: { 'services/api/src/worker.mjs': ['createLoop', 'loopIntervals', 'onShutdown', 'startBackgroundWork'] },
    reason: 'drives startBackgroundWork(null, ...) with injected tasks and a stub pool; the worker main() never runs',
  },
};

// Files that start a child process. A child that inherited DATABASE_URL could connect, so each child must get an
// explicit environment (never ...process.env) and exit before opening anything.
const spawnsProcesses = {
  'tests/unit/platform/config-boot.test.mjs':
    'spawns src/server.mjs and src/worker.mjs with refused configurations and only PATH from the parent; both exit 1 before opening a pool',
  'tests/unit/api/no-database-guard.test.mjs':
    'spawns node with the no-database guard preloaded and only PATH from the parent, to prove the guard fails a connecting process',
};

function testFiles(directory) {
  return readdirSync(directory, { withFileTypes: true }).flatMap(entry => {
    const path = join(directory, entry.name);
    if (entry.isDirectory()) return entry.name === 'node_modules' ? [] : testFiles(path);
    return entry.name.endsWith('.test.mjs') ? [path] : [];
  });
}

const repoPath = file => relative(repoRoot, file).split('\\').join('/');

/**
 * Compares what each file reaches with the allowlist.
 * @returns {string[]} problems, empty when the files and the allowlist agree
 */
export function databaseReachProblems(files, allowlist, io) {
  const problems = [];
  const read = io?.read ?? (file => readFileSync(file, 'utf8'));
  const seen = new Set();
  for (const file of files) {
    const name = repoPath(file);
    const chains = forbiddenChains(file, isDatabase, io);
    const entry = allowlist[name];
    if (!chains.length) continue;
    seen.add(name);
    if (!entry) {
      problems.push(`${name} reaches the database: ${chains.map(chain => chain.map(repoPath).join(' -> ')).join('; ')}`);
      continue;
    }
    const firstHops = [...new Set(chains.map(chain => repoPath(chain[1])))].sort();
    if (JSON.stringify(firstHops) !== JSON.stringify(Object.keys(entry.via).sort())) {
      problems.push(`${name} reaches the database through ${firstHops.join(', ')}, not the listed ${Object.keys(entry.via).join(', ')}`);
    }
    const names = importedNames(read(file));
    for (const [specifier, bindings] of names) {
      const target = specifier.startsWith('.') ? repoPath(resolve(file, '..', specifier)) : specifier;
      if (!Object.hasOwn(entry.via, target)) continue;
      const used = [...new Set(bindings)].sort();
      if (JSON.stringify(used) !== JSON.stringify([...entry.via[target]].sort())) {
        problems.push(`${name} imports ${used.join(', ')} from ${target}; the allowlist lists ${entry.via[target].join(', ')}`);
      }
      for (const binding of used) if (connecting.has(binding)) problems.push(`${name} imports ${binding} from ${target}, which can open a pool`);
    }
  }
  for (const name of Object.keys(allowlist)) if (!seen.has(name)) problems.push(`${name} is allowlisted but no longer reaches the database`);
  return problems;
}

/**
 * Files that load node:child_process must be listed and must not hand the child the parent's environment: every
 * call names an explicit env (a call without one inherits all of process.env, DATABASE_URL included), and the file
 * never uses process.env as a whole object (spread, alias or passed on); reading one variable such as
 * process.env.PATH is fine. A file whose child_process use this check cannot follow (a dynamic import or require)
 * is refused until it imports the functions statically.
 */
export function childProcessProblems(files, allowlist, read = file => readFileSync(file, 'utf8')) {
  const problems = [];
  const seen = new Set();
  for (const file of files) {
    const name = repoPath(file);
    const source = read(file);
    if (!usesChildProcess(source)) continue;
    seen.add(name);
    if (!Object.hasOwn(allowlist, name)) problems.push(`${name} starts a child process and is not allowlisted`);
    if (/\bprocess\s*\.\s*env\b(?!\s*(?:\.\s*[A-Za-z_$]|\[))/.test(withoutComments(source))) {
      problems.push(`${name} passes the parent environment (and any DATABASE_URL) to a child`);
    }
    const calls = childProcessCalls(source);
    if (!calls.length) problems.push(`${name} loads child_process in a way this check cannot follow; import its functions statically`);
    for (const { callee, args } of calls) {
      if (!/(?:^|[{,\s])env\s*:/.test(args)) problems.push(`${name} calls ${callee}() without an explicit env, so the child inherits DATABASE_URL`);
    }
  }
  for (const name of Object.keys(allowlist)) if (!seen.has(name)) problems.push(`${name} is allowlisted but starts no child process`);
  return problems;
}

const allFiles = () => roots.flatMap(testFiles);

test('no unit test reaches pg or db.mjs through its imports, except the reviewed allowlist', () => {
  const files = allFiles();
  assert.ok(files.length >= 45, 'unit tests are discovered under tests/unit and tests/security/unit');
  assert.ok(files.includes(fileURLToPath(import.meta.url)));
  assert.ok(files.some(file => repoPath(file).startsWith('tests/security/unit/')), 'security unit tests are in scope');
  assert.deepEqual(databaseReachProblems(files, importsWithoutConnecting), []);
  for (const [name, { reason }] of Object.entries(importsWithoutConnecting)) assert.ok(reason.length > 20, name + ' says why');
});

test('every unit test that starts a child process is listed and scrubs the child environment', () => {
  assert.deepEqual(childProcessProblems(allFiles(), spawnsProcesses), []);
});

test('the guard catches an injected pg import, a transitive db.mjs import and a dynamic import', () => {
  const sources = {
    '/repo/tests/unit/a.test.mjs': "import assert from 'node:assert';\nimport { x } from '../../services/api/src/x.mjs';",
    '/repo/services/api/src/x.mjs': "export { y } from './y.mjs';\nimport pg from 'pg';",
    '/repo/services/api/src/y.mjs': "const db = await import('./db.mjs');",
    '/repo/services/api/src/db.mjs': '',
  };
  const io = { read: file => sources[file], exists: file => Object.hasOwn(sources, file) };
  const chains = forbiddenChains('/repo/tests/unit/a.test.mjs', isDatabase, io).map(chain => chain.at(-1));
  assert.deepEqual(chains.sort(), ['/repo/services/api/src/db.mjs', 'pg']);
  assert.deepEqual(importsOf("import 'side-effect';\nexport * from \"./z.mjs\";"), ['side-effect', './z.mjs']);
  assert.deepEqual(importsOf("/** @param {import('pg').Pool} db */\n// import x from 'pg';\nconst u = 'http://a'; import y from './y.mjs';"), ['./y.mjs']);
});

test('the allowlist refuses an unlisted file, an unlisted binding, a connecting binding and a stale entry', () => {
  const root = repoRoot;
  const file = name => join(root, name);
  const sources = {
    [file('tests/unit/listed.test.mjs')]: "import { poolOptions } from '../../services/api/src/db.mjs';",
    [file('tests/unit/widened.test.mjs')]: "import { poolOptions, openDatabase } from '../../services/api/src/db.mjs';",
    [file('tests/unit/stranger.test.mjs')]: "import { readinessComponents } from '../../services/api/src/server.mjs';",
    [file('tests/unit/clean.test.mjs')]: "import assert from 'node:assert';",
    [file('services/api/src/db.mjs')]: "import pg from 'pg';",
    [file('services/api/src/server.mjs')]: "import { openDatabase } from './db.mjs';",
  };
  const io = { read: path => sources[path], exists: path => Object.hasOwn(sources, path) };
  const allowlist = {
    'tests/unit/listed.test.mjs': { via: { 'services/api/src/db.mjs': ['poolOptions'] }, reason: 'pure helper' },
    'tests/unit/widened.test.mjs': { via: { 'services/api/src/db.mjs': ['poolOptions'] }, reason: 'pure helper' },
    'tests/unit/clean.test.mjs': { via: { 'services/api/src/db.mjs': ['poolOptions'] }, reason: 'stale' },
  };
  const files = ['listed', 'widened', 'stranger', 'clean'].map(name => file(`tests/unit/${name}.test.mjs`));
  const problems = databaseReachProblems(files, allowlist, io);
  assert.equal(problems.length, 4, problems.join('\n'));
  assert.match(problems[0], /widened\.test\.mjs imports openDatabase, poolOptions from services\/api\/src\/db\.mjs; the allowlist lists poolOptions/);
  assert.match(problems[1], /widened\.test\.mjs imports openDatabase from .*can open a pool/);
  assert.match(problems[2], /stranger\.test\.mjs reaches the database: tests\/unit\/stranger\.test\.mjs -> services\/api\/src\/server\.mjs -> services\/api\/src\/db\.mjs/);
  assert.match(problems[3], /clean\.test\.mjs is allowlisted but no longer reaches the database/);
  assert.deepEqual(databaseReachProblems([files[0]], { 'tests/unit/listed.test.mjs': allowlist['tests/unit/listed.test.mjs'] }, io), []);
});

test('child-process checks refuse an unlisted spawner and one that hands the child process.env', () => {
  // Built from pieces so this file itself neither loads the module nor spreads the environment.
  const module = (prefix = 'node:') => `'${prefix}child` + `_process'`;
  const spread = '...' + 'process.env';
  const sources = {
    [join(repoRoot, 'tests/unit/a.test.mjs')]: `import { spawnSync } from ${module()};\nspawnSync('node', [], { env: { ${spread} } });`,
    [join(repoRoot, 'tests/unit/b.test.mjs')]: `import { spawn } from ${module('')};\nspawn('node', [], { env: { PATH: process.env.PATH } });`,
    [join(repoRoot, 'tests/unit/c.test.mjs')]: `// import { spawn } from ${module()};\nimport assert from 'node:assert';`,
  };
  const files = Object.keys(sources);
  const problems = childProcessProblems(files, { 'tests/unit/a.test.mjs': 'x', 'tests/unit/c.test.mjs': 'stale' }, path => sources[path]);
  assert.deepEqual(problems, [
    'tests/unit/a.test.mjs passes the parent environment (and any DATABASE_URL) to a child',
    'tests/unit/b.test.mjs starts a child process and is not allowlisted',
    'tests/unit/c.test.mjs is allowlisted but starts no child process',
  ]);
  // A call with no env inherits the whole parent environment; so does an aliased or passed-on process.env.
  const listed = ['d', 'e', 'f', 'g', 'h'].map(letter => `tests/unit/${letter}.test.mjs`);
  const more = {
    [join(repoRoot, listed[0])]: `import { spawnSync as run } from ${module()};\nrun(process.execPath, ['x.mjs'], { cwd: '/tmp', timeout: 1 });\n/x/.exec('x');`,
    [join(repoRoot, listed[1])]: `import * as cp from ${module()};\ncp.execFile('node', ['x.mjs'], () => {});\ncp.spawn('node', [], { env: { PATH: process.env.PATH } });`,
    [join(repoRoot, listed[2])]: `import { spawn } from ${module()};\nconst inherited = process` + `.env;\nspawn('node', [], { env: inherited });`,
    [join(repoRoot, listed[3])]: `const { spawn } = await import(${module()});\nspawn('node', [], { env: {} });`,
    [join(repoRoot, listed[4])]: `import { spawnSync } from ${module()};\nspawnSync('node', ['-e', 'f(")")'], {\n  cwd: '/tmp', env: { PATH: process.env['PATH'] },\n});`,
  };
  assert.deepEqual(childProcessProblems(Object.keys(more), Object.fromEntries(listed.map(name => [name, 'x'])), path => more[path]), [
    'tests/unit/d.test.mjs calls run() without an explicit env, so the child inherits DATABASE_URL',
    'tests/unit/e.test.mjs calls cp.execFile() without an explicit env, so the child inherits DATABASE_URL',
    'tests/unit/f.test.mjs passes the parent environment (and any DATABASE_URL) to a child',
    'tests/unit/g.test.mjs loads child_process in a way this check cannot follow; import its functions statically',
  ]);
  assert.deepEqual(childProcessCalls(more[join(repoRoot, listed[4])]).map(call => call.callee), ['spawnSync']);
  assert.match(childProcessCalls(more[join(repoRoot, listed[4])])[0].args, /env: \{ PATH/);
  assert.deepEqual([...importedNames("import a, { b as c, d } from './x.mjs';\nimport * as ns from './y.mjs';\nawait import('./z.mjs');")],
    [['./x.mjs', ['b', 'd', 'default']], ['./y.mjs', ['*']], ['./z.mjs', ['*']]]);
});
