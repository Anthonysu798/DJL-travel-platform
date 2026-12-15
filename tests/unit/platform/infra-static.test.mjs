import assert from 'node:assert/strict';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { join, posix } from 'node:path';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import { API_VARIABLES } from '../../../services/api/src/config/schema.mjs';
import { parseYaml } from './yaml-subset.mjs';

// PM decision 35 (V11-PORTS.3): static checks, no Docker, that the deployment files match the repository.
// - Every COPY source, CMD/ENTRYPOINT/HEALTHCHECK script and npm script in services/api, apps/web and apps/staff
//   Dockerfiles exists in the build context (and is not dropped by .dockerignore) or is produced by the build.
// - Every environment name in infra/compose/compose.yaml is a declared API variable (config/schema.mjs) or a
//   documented gateway variable (apps/web|staff/.env.example); every ${...} it reads is in infra/compose/.env.example.
// - Every script, file and npm script .github/workflows/ci.yml runs exists; ci.yml covers every check contract.yml runs.
// Each checker is a pure function over file text, and the last tests prove each one reports a broken input.

const repoRoot = fileURLToPath(new URL('../../../', import.meta.url));
const repo = {
  read: path => readFileSync(join(repoRoot, path), 'utf8'),
  exists: path => existsSync(join(repoRoot, path)),
  isDirectory: path => existsSync(join(repoRoot, path)) && statSync(join(repoRoot, path)).isDirectory(),
};
const normal = path => posix.normalize(path).replace(/\/$/, '');

// ---- .dockerignore (moby pattern semantics: last match wins; a pattern also matches a path's parents) ----
function globRegExp(pattern) {
  let source = '';
  for (let index = 0; index < pattern.length; index++) {
    const char = pattern[index];
    if (char === '*' && pattern[index + 1] === '*') {
      source += pattern[index + 2] === '/' ? '(?:.*/)?' : '.*';
      index += pattern[index + 2] === '/' ? 2 : 1;
    } else if (char === '*') source += '[^/]*';
    else if (char === '?') source += '[^/]';
    else source += char.replace(/[.+^${}()|[\]\\]/g, '\\$&');
  }
  return new RegExp('^' + source + '$');
}
export function dockerIgnored(path, ignoreText) {
  const rules = ignoreText.split('\n').map(line => line.trim()).filter(line => line && !line.startsWith('#'))
    .map(line => ({ negate: line.startsWith('!'), pattern: globRegExp(normal(line.replace(/^!/, ''))) }));
  const parts = normal(path).split('/');
  const candidates = parts.map((_, index) => parts.slice(0, index + 1).join('/'));
  let ignored = false;
  for (const rule of rules) if (candidates.some(candidate => rule.pattern.test(candidate))) ignored = !rule.negate;
  return ignored;
}

// ---- Dockerfile model ----
export function parseDockerfile(text) {
  const instructions = text.replace(/\\\r?\n/g, ' ').split('\n').map(line => line.trim()).filter(line => line && !line.startsWith('#'))
    .map(line => { const match = /^(\w+)\s+(.*)$/.exec(line); return { op: match[1].toUpperCase(), rest: match[2].trim() }; });
  const stages = new Map();
  let stage = null;
  for (const { op, rest } of instructions) {
    if (op === 'ARG' && !stage) continue;
    if (op === 'FROM') {
      const [, image, name] = /^(\S+)(?:\s+AS\s+(\S+))?$/i.exec(rest);
      const base = stages.get(image);
      stage = {
        name: name ?? `stage-${stages.size}`, base: base?.name ?? null, workdir: base?.workdir ?? '/',
        copies: [...(base?.copies ?? [])], runs: [...(base?.runs ?? [])], commands: { ...(base?.commands ?? {}) },
      };
      stages.set(stage.name, stage);
    } else if (op === 'WORKDIR') {
      stage.workdir = posix.resolve(stage.workdir, rest);
    } else if (op === 'COPY') {
      const tokens = rest.split(/\s+/);
      const flags = Object.fromEntries(tokens.filter(token => token.startsWith('--')).map(token => token.slice(2).split('=')));
      const args = tokens.filter(token => !token.startsWith('--'));
      const dest = args.pop();
      stage.copies.push({ from: flags.from ?? null, fromDefined: flags.from ? stages.has(flags.from) && flags.from !== stage.name : true,
        srcs: args, dest: posix.resolve(stage.workdir, dest), destIsDir: dest.endsWith('/') || dest === '.' || args.length > 1 });
    } else if (op === 'RUN') {
      stage.runs.push({ command: rest, workdir: stage.workdir });
    } else if (op === 'CMD' || op === 'ENTRYPOINT' || op === 'HEALTHCHECK') {
      const exec = op === 'HEALTHCHECK' ? /CMD\s+(\[.*\])$/.exec(rest)?.[1] : rest;
      if (!exec?.startsWith('[')) throw new SyntaxError(`${op} must use the exec (JSON array) form: ${rest}`);
      stage.commands[op] = { args: JSON.parse(exec), workdir: stage.workdir };
    }
  }
  return stages;
}

const looksLikeFile = path => /\.[A-Za-z0-9]+$/.test(posix.basename(path)) && !posix.basename(path).startsWith('.');
// Where a path inside a stage comes from: a repository path, or { unmapped } when no COPY put it there.
function origin(stages, stageName, absolute) {
  const stage = stages.get(stageName);
  let found = null;
  for (const copy of stage.copies) {
    for (const src of copy.srcs) {
      const sourceIsDir = copy.from ? !looksLikeFile(src) : repo.isDirectory(src);
      const target = sourceIsDir ? copy.dest : copy.destIsDir ? posix.join(copy.dest, posix.basename(src)) : copy.dest;
      const prefix = target === '/' ? '/' : target + '/';
      if (absolute === target || absolute.startsWith(prefix)) found = { copy, src, rest: absolute === target ? '' : absolute.slice(prefix.length) };
    }
  }
  if (!found) return { unmapped: absolute, stage: stageName };
  const { copy, src, rest } = found;
  if (copy.from) return origin(stages, copy.from, rest ? posix.join(src, rest) : src);
  return { repo: normal(rest ? posix.join(src, rest) : src) };
}

function nextConfigHasStandalone(app) {
  const config = ['next.config.ts', 'next.config.mjs', 'next.config.js'].map(name => `${app}/${name}`).find(repo.exists);
  return Boolean(config) && /output:\s*["']standalone["']/.test(repo.read(config)) && /outputFileTracingRoot/.test(repo.read(config));
}

function originProblems(stages, found, label) {
  if (found.unmapped) {
    const stage = stages.get(found.stage);
    const npmCi = posix.basename(found.unmapped) === 'node_modules' &&
      stage.runs.some(run => /\bnpm ci\b/.test(run.command) && run.workdir === posix.dirname(found.unmapped));
    return npmCi ? [] : [`${label}: ${found.unmapped} is never copied into stage ${found.stage}`];
  }
  const path = found.repo;
  const generated = /^(.*?)\/(\.next|node_modules)(\/|$)/.exec(path);
  if (generated) {
    const [, owner, kind] = generated;
    if (kind === 'node_modules') return repo.exists(`${owner}/package-lock.json`) ? [] : [`${label}: ${path} needs ${owner}/package-lock.json`];
    const scripts = repo.exists(`${owner}/package.json`) ? JSON.parse(repo.read(`${owner}/package.json`)).scripts ?? {} : {};
    if (!scripts.build) return [`${label}: ${path} is a build output but ${owner} has no build script`];
    if (path.includes('/.next/standalone') && !nextConfigHasStandalone(owner)) return [`${label}: ${path} needs output "standalone" in ${owner}/next.config`];
    return [];
  }
  return repo.exists(path) ? [] : [`${label}: ${path} does not exist`];
}

// Script paths a command runs: node <file> (skipping flags and -e code), or the node files inside sh -c "...".
export function commandPaths(args) {
  if (!Array.isArray(args) || !args.length) return [];
  if (['sh', 'bash'].includes(args[0]) && args[1] === '-c') {
    const tokens = args[2].split(/\s+|&&|;|\|\|/).filter(Boolean);
    return tokens.flatMap((token, index) => (tokens[index - 1] === 'node' && !token.startsWith('-') ? [token] : []));
  }
  if (args[0] !== 'node') return [];
  for (let index = 1; index < args.length; index++) {
    if (['-e', '--eval', '-p', '--print'].includes(args[index])) return [];
    if (!args[index].startsWith('-')) return [args[index]];
  }
  return [];
}

export function dockerfileProblems(path, text, ignoreText) {
  const problems = [];
  const stages = parseDockerfile(text);
  for (const stage of stages.values()) {
    for (const copy of stage.copies) {
      if (copy.from) {
        if (!copy.fromDefined) problems.push(`${path} ${stage.name}: COPY --from=${copy.from} names no earlier stage`);
        else for (const src of copy.srcs) problems.push(...originProblems(stages, origin(stages, copy.from, src), `${path} ${stage.name} COPY --from=${copy.from} ${src}`));
      } else {
        for (const src of copy.srcs) {
          if (!repo.exists(src)) problems.push(`${path} ${stage.name}: COPY ${src} does not exist`);
          else if (dockerIgnored(src, ignoreText)) problems.push(`${path} ${stage.name}: COPY ${src} is excluded by .dockerignore`);
        }
      }
    }
    for (const [op, { args, workdir }] of Object.entries(stage.commands)) {
      for (const script of commandPaths(args)) {
        problems.push(...originProblems(stages, origin(stages, stage.name, posix.resolve(workdir, script)), `${path} ${stage.name} ${op} ${script}`));
      }
    }
    for (const run of stage.runs) {
      if (/\bnpm ci\b/.test(run.command)) problems.push(...originProblems(stages, origin(stages, stage.name, posix.join(run.workdir, 'package-lock.json')), `${path} ${stage.name} RUN npm ci`));
      for (const [, script] of run.command.matchAll(/\bnpm run ([\w:-]+)/g)) {
        const manifest = origin(stages, stage.name, posix.join(run.workdir, 'package.json'));
        const scripts = manifest.repo && repo.exists(manifest.repo) ? JSON.parse(repo.read(manifest.repo)).scripts ?? {} : {};
        if (!scripts[script]) problems.push(`${path} ${stage.name}: RUN npm run ${script} has no such script in ${manifest.repo ?? run.workdir}`);
      }
    }
  }
  return problems;
}

// ---- compose ----
const envFileNames = text => new Set([...text.matchAll(/^#?\s*([A-Z][A-Z0-9_]*)=/gm)].map(match => match[1]));
// Variables read by images DJL does not build, each with its documentation.
const thirdPartyVariables = {
  postgres: { POSTGRES_USER: 'official postgres image', POSTGRES_DB: 'official postgres image', POSTGRES_PASSWORD: 'official postgres image',
    POSTGRES_INITDB_ARGS: 'official postgres image' },
  // node-postgres (pg) reads the libpq connect timeout from the environment.
  api: { PGCONNECT_TIMEOUT: 'node-postgres / libpq connection timeout in seconds' },
};

export function composeProblems(text, files = repo) {
  const problems = [];
  const compose = parseYaml(text);
  const allowed = {
    api: new Set([...API_VARIABLES.map(variable => variable.name), ...Object.keys(thirdPartyVariables.api)]),
    web: envFileNames(files.read('apps/web/.env.example')),
    staff: envFileNames(files.read('apps/staff/.env.example')),
    postgres: new Set(Object.keys(thirdPartyVariables.postgres)),
  };
  const kindOf = service => {
    if (!service.build) return /^postgres:/.test(service.image ?? '') ? 'postgres' : null;
    return { 'services/api/Dockerfile': 'api', 'apps/web/Dockerfile': 'web', 'apps/staff/Dockerfile': 'staff' }[service.build.dockerfile] ?? null;
  };
  for (const [name, service] of Object.entries(compose.services)) {
    const kind = kindOf(service);
    if (!kind) { problems.push(`compose ${name}: unknown image`); continue; }
    for (const variable of Object.keys(service.environment ?? {})) {
      if (!allowed[kind].has(variable)) problems.push(`compose ${name}: ${variable} is not a documented ${kind} variable`);
    }
    for (const dependency of Object.keys(service.depends_on ?? {})) {
      if (!compose.services[dependency]) problems.push(`compose ${name}: depends on unknown service ${dependency}`);
    }
    const shared = /^service:(.+)$/.exec(service.network_mode ?? '')?.[1];
    if (shared && !compose.services[shared]) problems.push(`compose ${name}: network_mode names unknown service ${shared}`);
    if (service.build) {
      const dockerfile = normal(posix.join('infra/compose', service.build.context, service.build.dockerfile));
      if (dockerfile !== service.build.dockerfile || !files.exists(dockerfile)) { problems.push(`compose ${name}: ${dockerfile} does not exist`); continue; }
      const stages = parseDockerfile(files.read(dockerfile));
      const target = service.build.target ?? [...stages.keys()].at(-1);
      if (!stages.has(target)) { problems.push(`compose ${name}: ${dockerfile} has no stage ${target}`); continue; }
      const { workdir } = stages.get(target);
      for (const script of commandPaths(service.command)) {
        problems.push(...originProblems(stages, origin(stages, target, posix.resolve(workdir, script)), `compose ${name} command ${script}`));
      }
    }
  }
  const declared = envFileNames(files.read('infra/compose/.env.example'));
  for (const [, variable] of text.matchAll(/\$\{([A-Z][A-Z0-9_]*)/g)) {
    if (!declared.has(variable)) problems.push(`compose reads \${${variable}}, which infra/compose/.env.example does not list`);
  }
  return [...new Set(problems)];
}

// ---- GitHub workflow ----
const expand = (text, matrix) => (typeof text === 'string' ? text.replace(/\$\{\{\s*matrix\.(\w+)\s*\}\}/g, (_, name) => matrix[name]) : text);
// The one expression form ci.yml uses for the image Dockerfile: matrix.X == 'v' && 'a' || format('b{0}c', matrix.X).
function evaluate(text, matrix) {
  const expression = /^\$\{\{\s*matrix\.(\w+) == '([^']*)' && '([^']*)' \|\| format\('([^']*)', matrix\.(\w+)\)\s*\}\}$/.exec(text ?? '');
  if (!expression) {
    if (/\$\{\{/.test(expand(text, matrix) ?? '')) throw new SyntaxError('Unsupported workflow expression: ' + text);
    return expand(text, matrix);
  }
  const [, key, value, then, format, formatKey] = expression;
  return matrix[key] === value ? then : format.replace('{0}', matrix[formatKey]);
}

const pathLike = token => /^[\w.@-]+(\/[\w.@-]*)+$/.test(token) || /^[\w.-]+\.(py|mjs|js|sh|ts|json|ya?ml|dart)$/.test(token);

// One shell command's npm invocation: npm [--prefix D] ci|test|run S, with --prefix anywhere after npm.
function npmProblems(tokens, cwd, label, files) {
  if (tokens[0] !== 'npm') return [];
  const prefixAt = tokens.indexOf('--prefix');
  const dir = prefixAt > 0 ? normal(posix.join(cwd, tokens[prefixAt + 1])) : cwd;
  const words = tokens.slice(1).filter((token, index) => !token.startsWith('-') && index + 1 !== prefixAt + 1);
  const [verb, name] = words;
  const manifest = normal(`${dir}/package.json`);
  if (!files.exists(manifest)) return [`${label}: ${manifest} does not exist`];
  const scripts = JSON.parse(files.read(manifest)).scripts ?? {};
  if (verb === 'ci') return files.exists(`${dir}/package-lock.json`) ? [] : [`${label}: npm ci needs ${dir}/package-lock.json`];
  const script = verb === 'run' ? name : verb === 'test' ? 'test' : null;
  if (!script) return [];
  if (!scripts[script]) return [`${label}: ${manifest} has no "${script}" script`];
  // The files an invoked services/api script names must exist too (globs are left to node --test).
  const problems = [];
  if (dir === 'services/api') {
    for (const word of scripts[script].replace(/"/g, '').split(/\s+/)) {
      if (!word.includes('*') && !word.startsWith('-') && (word.endsWith('.mjs') || word.startsWith('../'))) {
        if (!files.exists(normal(posix.join(dir, word)))) problems.push(`${label}: script "${script}" runs ${word}, which does not exist`);
      }
    }
  }
  return problems;
}

function runProblems(run, cwd, label, installed, files) {
  const problems = [];
  const loops = new Map([...run.matchAll(/for (\w+) in ([^;]+);/g)].map(([, name, values]) => [name, values.trim().split(/\s+/)]));
  for (const command of run.replace(/>&2|2>&1/g, ' ').split(/&&|\|\||[;|\n]/)) {
    const tokens = command.trim().split(/\s+/).map(token => token.replace(/^["']|["']$/g, '')).filter(Boolean)
      .filter((token, index, all) => !(/^[A-Z_][A-Z0-9_]*=/.test(token) && all.slice(0, index).every(before => /^[A-Z_][A-Z0-9_]*=/.test(before) || ['if', 'then', 'do'].includes(before))));
    while (['if', 'then', 'do', 'else', '!'].includes(tokens[0])) tokens.shift();
    if (!tokens.length || ['echo', 'printf', 'exit', 'fi', 'done', 'for'].includes(tokens[0])) continue;
    problems.push(...npmProblems(tokens, cwd, label, files));
    for (const raw of tokens) {
      let variants = [raw];
      for (const [name, values] of loops) if (raw.includes('$' + name)) variants = values.map(value => raw.replaceAll('${' + name + '}', value).replaceAll('$' + name, value));
      for (const token of variants) {
        if (token.startsWith('-') || token.includes('=') || token.includes('*') || token.includes('$') || /^[a-z]+:\/\//.test(token) || !pathLike(token)) continue;
        const path = normal(posix.join(cwd, token));
        const modules = /^(.*?)\/node_modules(\/|$)/.exec(path);
        if (modules) {
          if (!installed.has(modules[1])) problems.push(`${label}: ${token} needs an earlier npm ci in ${modules[1]}`);
          continue;
        }
        if (!files.exists(path)) problems.push(`${label}: ${path} does not exist`);
      }
    }
  }
  return problems;
}

export function workflowProblems(text, files = repo) {
  const problems = [];
  const workflow = parseYaml(text);
  for (const [jobName, job] of Object.entries(workflow.jobs)) {
    const matrices = Object.entries(job.strategy?.matrix ?? {});
    const combos = matrices.length ? matrices[0][1].map(value => ({ [matrices[0][0]]: value })) : [{}];
    for (const matrix of combos) {
      const installed = new Set();
      for (const [index, step] of job.steps.entries()) {
        const label = `ci ${jobName}${Object.keys(matrix).length ? ' (' + Object.values(matrix).join(',') + ')' : ''} step ${index + 1}`;
        for (const field of ['node-version-file', 'cache-dependency-path', 'file']) {
          if (step.with?.[field] === undefined) continue;
          const path = evaluate(step.with[field], matrix);
          if (!files.exists(path)) problems.push(`${label}: ${field} ${path} does not exist`);
        }
        if (typeof step.run !== 'string') continue;
        const cwd = expand(step['working-directory'] ?? job.defaults?.run?.['working-directory'] ?? '.', matrix);
        if (!files.exists(cwd)) problems.push(`${label}: working-directory ${cwd} does not exist`);
        const run = expand(step.run, matrix);
        problems.push(...runProblems(run, cwd, label, installed, files));
        for (const [, prefix] of run.matchAll(/npm ci --prefix (\S+)/g)) installed.add(normal(prefix));
        if (/^npm ci\b/.test(run.trim())) installed.add(normal(cwd));
      }
    }
  }
  return problems;
}

// contract.yml is superseded by ci.yml's contract-and-tokens job: every command it runs must run there too.
const normalizedRun = run => run.replace(/\s+--no-audit\b/g, '').replace(/\s+/g, ' ').trim();
export function supersessionProblems(ciText, contractText) {
  const ci = parseYaml(ciText);
  const covered = new Set(ci.jobs['contract-and-tokens'].steps.filter(step => step.run).map(step => normalizedRun(step.run)));
  const problems = [];
  for (const job of Object.values(parseYaml(contractText).jobs)) {
    for (const step of job.steps) {
      if (step.run && !covered.has(normalizedRun(step.run))) problems.push(`contract.yml runs "${normalizedRun(step.run)}", which ci.yml contract-and-tokens does not`);
      if (step.uses && !ci.jobs['contract-and-tokens'].steps.some(other => other.uses === step.uses)) problems.push(`contract.yml uses ${step.uses}, which ci.yml contract-and-tokens does not`);
    }
  }
  if (!/Supersedes \.github\/workflows\/contract\.yml/.test(ciText)) problems.push('ci.yml does not note that contract-and-tokens supersedes contract.yml');
  return problems;
}

// ---- the checks on the real files ----
const dockerfiles = ['services/api/Dockerfile', 'apps/web/Dockerfile', 'apps/staff/Dockerfile'];

test('every COPY, CMD, ENTRYPOINT, HEALTHCHECK script and npm script in the three Dockerfiles exists or is built', () => {
  const ignore = repo.read('.dockerignore');
  for (const path of dockerfiles) assert.deepEqual(dockerfileProblems(path, repo.read(path), ignore), [], path);
  // The model resolves what the images actually run.
  const api = parseDockerfile(repo.read('services/api/Dockerfile'));
  assert.deepEqual(origin(api, 'runtime', '/app/services/api/src/server.mjs'), { repo: 'services/api/src/server.mjs' });
  assert.deepEqual(origin(api, 'local-tools', '/app/infra/local/seed.mjs'), { repo: 'infra/local/seed.mjs' });
  assert.deepEqual(origin(api, 'runtime', '/app/services/api/node_modules/pg'), { unmapped: '/app/services/api/node_modules/pg', stage: 'deps' });
  const web = parseDockerfile(repo.read('apps/web/Dockerfile'));
  assert.deepEqual(origin(web, 'runtime', '/app/apps/web/server.js'), { repo: 'apps/web/.next/standalone/apps/web/server.js' });
  assert.deepEqual(origin(web, 'runtime', '/app/apps/web/public/robots.txt'), { repo: 'apps/web/public/robots.txt' });
  assert.deepEqual(api.get('runtime').commands.CMD.args, ['node', 'src/server.mjs']);
});

test('every compose environment name is a declared API or documented gateway variable, and every ${...} is in .env.example', () => {
  assert.deepEqual(composeProblems(repo.read('infra/compose/compose.yaml')), []);
  for (const [image, names] of Object.entries(thirdPartyVariables)) {
    for (const [name, source] of Object.entries(names)) assert.ok(source.length > 10, `${image} ${name} says where it is documented`);
  }
});

test('every script, file and npm script ci.yml runs exists, and ci.yml runs the no-database unit suite', () => {
  const text = repo.read('.github/workflows/ci.yml');
  assert.deepEqual(workflowProblems(text), []);
  const runs = Object.values(parseYaml(text).jobs).flatMap(job => job.steps.map(step => step.run).filter(Boolean));
  assert.ok(runs.includes('npm --prefix services/api run test:unit:no-db'));
  assert.ok(runs.includes('node --test "tests/security/unit/**/*.test.mjs"'));
});

test('contract.yml stays, and ci.yml contract-and-tokens runs every check it runs', () => {
  assert.ok(repo.exists('.github/workflows/contract.yml'));
  assert.deepEqual(supersessionProblems(repo.read('.github/workflows/ci.yml'), repo.read('.github/workflows/contract.yml')), []);
  assert.deepEqual(workflowProblems(repo.read('.github/workflows/contract.yml')), []);
});

// ---- each checker reports a broken input (mutation proof) ----
test('the Dockerfile check reports a missing COPY source, an ignored one, a missing script, a bad stage and a missing npm script', () => {
  const ignore = repo.read('.dockerignore');
  const api = repo.read('services/api/Dockerfile');
  const mutations = {
    'COPY services/api/src ./src': ['COPY services/api/srcx ./src', /COPY services\/api\/srcx does not exist/],
    'CMD ["node", "src/server.mjs"]': ['CMD ["node", "src/servr.mjs"]', /CMD src\/servr\.mjs: services\/api\/src\/servr\.mjs does not exist/],
    'COPY infra/local/seed.mjs /app/infra/local/seed.mjs': ['COPY docs/integrations/live-adapter-guide.md /app/infra/local/seed.mjs', /is excluded by \.dockerignore/],
    'COPY --from=deps /app/services/api/node_modules ./node_modules': ['COPY --from=nope /app/services/api/node_modules ./node_modules', /names no earlier stage/],
  };
  for (const [from, [to, expected]] of Object.entries(mutations)) {
    assert.ok(api.includes(from), from);
    const problems = dockerfileProblems('services/api/Dockerfile', api.replace(from, to), ignore);
    assert.ok(problems.some(problem => expected.test(problem)), `${to}: ${problems.join(' | ')}`);
  }
  const web = repo.read('apps/web/Dockerfile');
  assert.ok(dockerfileProblems('apps/web/Dockerfile', web.replace('RUN npm run build', 'RUN npm run bundle'), ignore).some(problem => /npm run bundle has no such script/.test(problem)));
  assert.ok(dockerfileProblems('apps/web/Dockerfile', web.replace('CMD ["node", "apps/web/server.js"]', 'CMD ["node", "apps/web/missing/server.js"]'), ignore).length === 0,
    'a path inside the standalone build output is trusted to the build');
  assert.ok(dockerfileProblems('apps/web/Dockerfile', web.replace('COPY --from=build /app/apps/web/public ./apps/web/public', 'COPY --from=build /app/apps/web/publik ./apps/web/public'), ignore)
    .some(problem => /apps\/web\/publik does not exist/.test(problem)));
  assert.equal(dockerIgnored('infra/local/seed.mjs', ignore), false);
  assert.equal(dockerIgnored('infra/local/stack.py', ignore), true);
  assert.equal(dockerIgnored('services/api/node_modules', ignore), true);
  assert.equal(dockerIgnored('services/api/src', ignore), false);
  assert.throws(() => parseDockerfile('FROM x\nCMD node src/server.mjs'), /exec \(JSON array\) form/);
});

test('the compose check reports an undeclared variable, an unlisted interpolation, a missing script and a missing stage', () => {
  const compose = repo.read('infra/compose/compose.yaml');
  const cases = [
    ['  DJL_LISTEN_HOST: 127.0.0.1', '  DJL_LISTEN_HOST: 127.0.0.1\n      DJL_NOT_A_VARIABLE: "1"', /api: DJL_NOT_A_VARIABLE is not a documented api variable/],
    ['      API_ORIGIN: http://127.0.0.1:4300\n      DJL_ENVIRONMENT: local\n      PORT: "3000"', '      API_ORIGIN: http://127.0.0.1:4300\n      DJL_ENVIRONMENT: local\n      DJL_MOCK_KEY: x\n      PORT: "3000"', /web: DJL_MOCK_KEY is not a documented web variable/],
    ['DJL_BUILD_ID: ${DJL_BUILD_ID:-compose-local}', 'DJL_BUILD_ID: ${DJL_COMPOSE_UNKNOWN:-compose-local}', /reads \$\{DJL_COMPOSE_UNKNOWN\}/],
    ['command: ["node", "src/worker.mjs"]', 'command: ["node", "src/wroker.mjs"]', /worker command src\/wroker\.mjs: services\/api\/src\/wroker\.mjs does not exist/],
    ['node /app/infra/local/seed.mjs', 'node /app/infra/local/reseed.mjs', /\/app\/infra\/local\/reseed\.mjs is never copied into stage local-tools/],
    ['target: local-tools', 'target: local-toolz', /has no stage local-toolz/],
  ];
  for (const [from, to, expected] of cases) {
    assert.ok(compose.includes(from), from);
    const problems = composeProblems(compose.replace(from, to));
    assert.ok(problems.some(problem => expected.test(problem)), `${to}: ${problems.join(' | ')}`);
  }
});

test('the workflow check reports a missing script, a missing npm script, a missing file and an uninstalled tool', () => {
  const ci = repo.read('.github/workflows/ci.yml');
  const cases = [
    ['run: python3 packages/design-tokens/verify.py', 'run: python3 packages/design-tokens/verfy.py', /packages\/design-tokens\/verfy\.py does not exist/],
    ['run: npm --prefix services/api run test:unit:no-db', 'run: npm --prefix services/api run test:unit:nodb', /services\/api\/package\.json has no "test:unit:nodb" script/],
    ['run: sh tool/check.sh', 'run: sh tool/chek.sh', /apps\/mobile\/tool\/chek\.sh does not exist/],
    ['DJL_ENVIRONMENT=production node "services/api/src/$entry.mjs"', 'DJL_ENVIRONMENT=production node "services/api/src/$entry.js"', /services\/api\/src\/server\.js does not exist/],
    ['      - run: npm ci --prefix apps/web\n', '', /apps\/web\/node_modules\/\.bin\/tsc needs an earlier npm ci in apps\/web/],
    ['node-version-file: .nvmrc', 'node-version-file: .nvmrcx', /node-version-file \.nvmrcx does not exist/],
    ["format('apps/{0}/Dockerfile', matrix.image)", "format('apps/{0}/Dockerfil', matrix.image)", /file apps\/web\/Dockerfil does not exist/],
    ['run: npm run typecheck', 'run: npm run type-check', /apps\/web\/package\.json has no "type-check" script/],
  ];
  for (const [from, to, expected] of cases) {
    assert.ok(ci.includes(from), from);
    const problems = workflowProblems(ci.replace(from, to));
    assert.ok(problems.some(problem => expected.test(problem)), `${to}: ${problems.join(' | ')}`);
  }
  // A services/api script that names a missing file is reported through the npm step that runs it.
  const files = { ...repo, read: path => (path === 'services/api/package.json'
    ? repo.read(path).replace('../../tests/contract/limits-parity.test.mjs', '../../tests/contract/limits-parity-gone.test.mjs') : repo.read(path)) };
  assert.ok(workflowProblems(ci, files).some(problem => /runs \.\.\/\.\.\/tests\/contract\/limits-parity-gone\.test\.mjs, which does not exist/.test(problem)));
  const contract = repo.read('.github/workflows/contract.yml');
  const grown = contract.replace('      - run: python3 infra/local/stack.py check', '      - run: python3 infra/local/stack.py check\n      - run: python3 infra/local/validate-tracker.py');
  assert.deepEqual(supersessionProblems(ci, grown), ['contract.yml runs "python3 infra/local/validate-tracker.py", which ci.yml contract-and-tokens does not']);
  assert.ok(supersessionProblems(ci.replace('# Supersedes .github/workflows/contract.yml', '# Replaces the contract workflow'), contract).length === 1);
});
