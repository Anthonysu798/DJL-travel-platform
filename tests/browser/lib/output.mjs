// Where browser suites write screenshots and run summaries.
//
// Default: artifacts/local/qa-runs/<UTC stamp>/ (git-ignored, disposable).
// DJL_QA_OUTPUT overrides the root (relative paths resolve from the repository root).
// DJL_QA_RUN names the run folder so several suites in one test-all run share it.
// docs/qa is the reviewed evidence store: writing there needs DJL_QA_PUBLISH=1, and
// publishing never reuses a directory that already holds files.
import { existsSync, lstatSync, mkdirSync, readdirSync, realpathSync } from 'node:fs';
import { dirname, isAbsolute, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const repoRoot = fileURLToPath(new URL('../../../', import.meta.url));
const runPattern = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
const segmentPattern = /^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$/;

export function runStamp(date = new Date()) {
  return date.toISOString().replace(/[-:]/g, '').replace(/\.\d{3}Z$/, 'Z');
}

export function isInside(child, parent) {
  const rel = relative(parent, child);
  return rel === '' || (!rel.startsWith('..') && !isAbsolute(rel));
}

// Resolve symlinks on the closest existing ancestor so a link cannot smuggle output into docs/qa.
// The native realpath also returns the on-disk letter case, so docs/QA on a case-insensitive
// volume (the macOS default) is recognised as docs/qa.
function realTarget(path) {
  let existing = path;
  while (!existsSync(existing) && dirname(existing) !== existing) existing = dirname(existing);
  const real = existsSync(existing) ? realpathSync.native(existing) : existing;
  return resolve(real, relative(existing, path));
}

export function resolveOutputRoot({ env = process.env, root = repoRoot, now = new Date() } = {}) {
  const run = env.DJL_QA_RUN || runStamp(now);
  if (!runPattern.test(run)) throw new Error('DJL_QA_RUN must be 1-64 letters, digits, dot, dash or underscore.');
  const target = env.DJL_QA_OUTPUT ? resolve(root, env.DJL_QA_OUTPUT) : resolve(root, 'artifacts/local/qa-runs', run);
  const evidence = realTarget(resolve(root, 'docs/qa'));
  const publishing = isInside(realTarget(target), evidence) || isInside(target, resolve(root, 'docs/qa'));
  if (publishing && env.DJL_QA_PUBLISH !== '1') {
    throw new Error('Refusing to write browser output under docs/qa. Set DJL_QA_PUBLISH=1 to publish reviewed evidence on purpose.');
  }
  return { root: target, run, publishing };
}

export function createOutput(options = {}) {
  const { root, run, publishing } = resolveOutputRoot(options);
  const claimed = new Set();
  // dir() with no segments is the run root itself.
  function dir(...segments) {
    for (const segment of segments) {
      if (!segmentPattern.test(String(segment))) throw new Error('Unsafe output folder name: ' + JSON.stringify(segment));
    }
    const path = resolve(root, ...segments.map(String));
    if (!isInside(path, root)) throw new Error('Output folder escapes the run root.');
    if (publishing && !claimed.has(path)) {
      if (existsSync(path) && (lstatSync(path).isSymbolicLink() || readdirSync(path).length)) {
        throw new Error('Refusing to overwrite existing evidence in ' + relative(options.root ?? repoRoot, path) + '. Choose a new batch name.');
      }
      claimed.add(path);
    }
    mkdirSync(path, { recursive: true, mode: 0o700 });
    return path;
  }
  function file(folder, name) {
    if (!segmentPattern.test(name)) throw new Error('Unsafe output file name: ' + JSON.stringify(name));
    return resolve(folder, name);
  }
  return { root, run, publishing, dir, file };
}

let shared;
// One output root per process, created lazily so importing this module never touches disk.
export function output() {
  shared ??= createOutput();
  return shared;
}
