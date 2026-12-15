import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, symlinkSync, writeFileSync, existsSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createOutput, isInside, resolveOutputRoot, runStamp } from './output.mjs';

function fakeRepo() {
  const root = mkdtempSync(join(tmpdir(), 'djl-output-'));
  mkdirSync(join(root, 'docs/qa/screenshots'), { recursive: true });
  return root;
}
const now = new Date('2026-12-07T09:08:07.123Z');

test('defaults to a timestamped run folder under artifacts/local/qa-runs', () => {
  const root = fakeRepo();
  const resolved = resolveOutputRoot({ env: {}, root, now });
  assert.equal(runStamp(now), '20261207T090807Z');
  assert.equal(resolved.root, join(root, 'artifacts/local/qa-runs/20261207T090807Z'));
  assert.equal(resolved.publishing, false);
});

test('DJL_QA_RUN names the shared run folder and is validated', () => {
  const root = fakeRepo();
  assert.equal(resolveOutputRoot({ env: { DJL_QA_RUN: 'suite-run_1' }, root }).root, join(root, 'artifacts/local/qa-runs/suite-run_1'));
  assert.throws(() => resolveOutputRoot({ env: { DJL_QA_RUN: '../escape' }, root }), /DJL_QA_RUN/);
});

test('DJL_QA_OUTPUT overrides the root and resolves relative to the repository', () => {
  const root = fakeRepo();
  assert.equal(resolveOutputRoot({ env: { DJL_QA_OUTPUT: 'artifacts/local/custom' }, root }).root, join(root, 'artifacts/local/custom'));
});

test('refuses docs/qa unless DJL_QA_PUBLISH=1', () => {
  const root = fakeRepo();
  assert.throws(() => resolveOutputRoot({ env: { DJL_QA_OUTPUT: 'docs/qa/screenshots/x' }, root }), /Refusing to write browser output under docs\/qa/);
  assert.throws(() => resolveOutputRoot({ env: { DJL_QA_OUTPUT: 'docs/qa' }, root }), /docs\/qa/);
  const published = resolveOutputRoot({ env: { DJL_QA_OUTPUT: 'docs/qa/screenshots/x', DJL_QA_PUBLISH: '1' }, root });
  assert.equal(published.publishing, true);
  assert.equal(resolveOutputRoot({ env: { DJL_QA_OUTPUT: 'docs/qa-other' }, root }).publishing, false);
});

test('a symlink cannot redirect output into docs/qa', () => {
  const root = fakeRepo();
  mkdirSync(join(root, 'artifacts/local'), { recursive: true });
  symlinkSync(join(root, 'docs/qa/screenshots'), join(root, 'artifacts/local/sneaky'));
  assert.throws(() => resolveOutputRoot({ env: { DJL_QA_OUTPUT: 'artifacts/local/sneaky/run' }, root }), /docs\/qa/);
});

test('a different letter case cannot bypass the docs/qa guard on a case-insensitive volume', t => {
  const root = fakeRepo();
  if (!existsSync(join(root, 'DOCS/QA'))) return t.skip('volume is case-sensitive; docs/QA is a different folder');
  assert.throws(() => resolveOutputRoot({ env: { DJL_QA_OUTPUT: 'docs/QA/screenshots/x' }, root }), /docs\/qa/);
  assert.throws(() => resolveOutputRoot({ env: { DJL_QA_OUTPUT: 'Docs/Qa' }, root }), /docs\/qa/);
});

test('dir() creates nested folders inside the run root and rejects unsafe names', () => {
  const root = fakeRepo();
  const out = createOutput({ env: { DJL_QA_RUN: 'r1' }, root });
  const folder = out.dir('desktop_web', 'layout-1440');
  assert.ok(existsSync(folder) && isInside(folder, out.root));
  assert.equal(out.dir(), out.root);
  assert.throws(() => out.dir('..'), /Unsafe output folder/);
  assert.throws(() => out.dir('a/b'), /Unsafe output folder/);
  assert.throws(() => out.file(folder, '../x.png'), /Unsafe output file/);
  assert.equal(out.file(folder, 'home.png'), join(folder, 'home.png'));
});

test('publishing never overwrites an existing evidence folder but may reuse one it claimed', () => {
  const root = fakeRepo();
  const env = { DJL_QA_OUTPUT: 'docs/qa/screenshots/batch-1', DJL_QA_PUBLISH: '1' };
  const existing = join(root, 'docs/qa/screenshots/batch-1/staff');
  mkdirSync(existing, { recursive: true });
  writeFileSync(join(existing, 'old.png'), 'x');
  const out = createOutput({ env, root });
  assert.throws(() => out.dir('staff'), /Refusing to overwrite existing evidence/);
  const fresh = out.dir('fresh');
  writeFileSync(join(fresh, 'new.png'), 'x');
  assert.equal(out.dir('fresh'), fresh);
  rmSync(root, { recursive: true, force: true });
});
