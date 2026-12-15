import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { dirname, join, posix } from 'node:path';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import { KEY_PROVIDER_PORT, assertKeyProvider } from '../../../services/api/src/integrations/keys/port.mjs';
import { createEnvLocalKeyProvider } from '../../../services/api/src/integrations/keys/env-local.mjs';
import * as ports from '../../../services/api/src/integrations/ports.mjs';

// PM decision 35 (V11-PORTS.3): the live adapter guide documents the ports the code asserts, and the guide and the
// go-live checklist only point at things that exist.
// - For each port the guide documents (section 4), its method names equal the methods the code's port asserts:
//   PORTS (assertPort) for the travel supplier and payment provider, KEY_PROVIDER_PORT (assertKeyProvider) for keys.
// - The KeyService typedef in ports.mjs lists the same members, and ports.mjs re-exports the one key contract.
// - Every relative link resolves (and its #anchor names a heading); every repository path in backticks exists.

const repoRoot = fileURLToPath(new URL('../../../', import.meta.url));
const read = path => readFileSync(join(repoRoot, path), 'utf8');
const guidePath = 'docs/integrations/live-adapter-guide.md';
const checklistPath = 'docs/operations/go-live-checklist.md';

/** Method names per "### Port" table in section 4 of the guide (backticked name( in the first column). */
export function documentedPorts(markdown) {
  const section = markdown.slice(markdown.indexOf('## 4. Port reference'), markdown.indexOf('## 5.'));
  const result = {};
  for (const block of section.split(/^### /m).slice(1)) {
    const [heading, ...lines] = block.split('\n');
    const rows = lines.filter(line => line.startsWith('|') && !/^\|\s*-/.test(line)).slice(1);
    if (!rows.length) continue;
    result[heading.trim()] = [...new Set(rows.flatMap(row => [...row.split('|')[1].matchAll(/`([A-Za-z]+)\(/g)].map(match => match[1])))].sort();
  }
  return result;
}

/** What the code asserts for each port. */
export function assertedPorts() {
  const methods = definition => [...definition.required, ...definition.optional].sort();
  return { ...Object.fromEntries(Object.entries(ports.PORTS).map(([name, definition]) => [name, methods(definition)])), KeyService: methods(KEY_PROVIDER_PORT) };
}

/** @property names of a JSDoc typedef in a source file. */
export function typedefMembers(source, name) {
  const start = source.indexOf(`@typedef {object} ${name}`);
  assert.ok(start >= 0, `typedef ${name} exists`);
  const block = source.slice(start, source.indexOf('*/', start));
  const members = [];
  for (const line of block.split('\n').slice(1)) {
    if (/@typedef/.test(line)) break;
    const match = /@property\s+\{.*?\}\s+\[?(\w+)/.exec(line);
    if (match) members.push(match[1]);
  }
  return members.sort();
}

// GitHub heading anchors: lower case, punctuation dropped, spaces to hyphens.
const slug = heading => heading.trim().toLowerCase().replace(/[^\p{L}\p{N}\s_-]/gu, '').replace(/\s/g, '-');
const anchorsOf = markdown => new Set(markdown.split('\n').filter(line => /^#{1,6}\s/.test(line)).map(line => slug(line.replace(/^#+\s*/, ''))));

/** Broken relative links and backticked repository paths in a markdown file. */
export function referenceProblems(path, markdown, { exists = file => existsSync(join(repoRoot, file)), readFile = read } = {}) {
  const problems = [];
  const prose = markdown.replace(/```[\s\S]*?```/g, '');
  for (const [, target] of prose.matchAll(/\[[^\]]*\]\(([^)\s]+)\)/g)) {
    if (/^[a-z]+:/i.test(target)) continue;
    const [file, anchor] = target.split('#');
    const resolved = file ? posix.normalize(posix.join(dirname(path), file)) : path;
    if (!exists(resolved)) { problems.push(`${path}: link ${target} -> ${resolved} does not exist`); continue; }
    if (anchor && resolved.endsWith('.md') && !anchorsOf(readFile(resolved)).has(anchor)) problems.push(`${path}: link ${target} names no heading #${anchor}`);
  }
  for (const [, code] of prose.matchAll(/`([^`\n]+)`/g)) {
    const candidate = code.replace(/[.,;:]$/, '');
    if (!/^(services|tests|apps|packages|infra|docs)\/[\w./-]+$/.test(candidate) || /[<>*{}]/.test(candidate)) continue;
    if (!exists(candidate.replace(/\/$/, ''))) problems.push(`${path}: \`${candidate}\` does not exist`);
  }
  return problems;
}

test('for each port the guide documents, its methods equal the methods the code asserts', () => {
  const documented = documentedPorts(read(guidePath));
  const asserted = assertedPorts();
  assert.deepEqual(Object.keys(documented).sort(), Object.keys(asserted).sort(), 'the guide documents exactly the code ports');
  for (const [port, methods] of Object.entries(asserted)) assert.deepEqual(documented[port], methods, port);
  assert.deepEqual(asserted.KeyService, ['activeVersion', 'init', 'status', 'unwrap', 'wrap']);
});

test('ports.mjs documents and re-exports the one KeyService contract; the stale contract is gone', () => {
  const source = read('services/api/src/integrations/ports.mjs');
  assert.deepEqual(typedefMembers(source, 'KeyService'), ['name', ...KEY_PROVIDER_PORT.required, ...KEY_PROVIDER_PORT.optional].sort());
  assert.equal(ports.KEY_PROVIDER_PORT, KEY_PROVIDER_PORT);
  assert.equal(ports.assertKeyProvider, assertKeyProvider);
  assert.equal(Object.hasOwn(ports.PORTS, 'KeyService'), false, 'assertPort no longer carries a second key contract');
  assert.doesNotMatch(source, /\bderive\b/);
  // The synthetic emulator satisfies the contract; an adapter missing any listed method does not.
  assert.equal(assertKeyProvider(createEnvLocalKeyProvider({ env: { DJL_LOCAL_MODE: 'synthetic', DJL_MOCK_KEY: 'a1'.repeat(32) } })).name, 'env-local');
  const complete = { name: 'test-kms', activeVersion() {}, wrap() {}, unwrap() {}, status() {} };
  for (const method of KEY_PROVIDER_PORT.required) assert.throws(() => assertKeyProvider({ ...complete, [method]: undefined }), new RegExp(`lacks ${method}`));
  assert.throws(() => assertKeyProvider({ ...complete, init: 'later' }), /init must be a function/);
  assert.doesNotThrow(() => assertKeyProvider({ ...complete, init: async () => {} }));
});

test('the guide places the key code where it is and no longer asks to port it from security/core.mjs', () => {
  const guide = read(guidePath);
  assert.doesNotMatch(guide, /key code lives in `services\/api\/src\/security\/core\.mjs`/);
  assert.doesNotMatch(guide, /Porting it behind this interface is a prerequisite/);
  assert.match(guide, /`services\/api\/src\/integrations\/keys\/env-local\.mjs`/);
  assert.match(guide, /\| Key provider port \| `services\/api\/src\/integrations\/keys\/port\.mjs` \|/);
});

test('every relative link and repository path in the guide and the checklist resolves', () => {
  for (const path of [guidePath, checklistPath]) assert.deepEqual(referenceProblems(path, read(path)), [], path);
  // The checklist points at the key contract and the guide's KeyService section.
  const checklist = read(checklistPath);
  assert.match(checklist, /\]\(\.\.\/\.\.\/services\/api\/src\/integrations\/keys\/port\.mjs\)/);
  assert.match(checklist, /\]\(\.\.\/integrations\/live-adapter-guide\.md#keyservice\)/);
});

test('the drift and reference checks report a renamed method, a missing row, a dead link, a bad anchor and a dead path', () => {
  const guide = read(guidePath);
  const renamed = documentedPorts(guide.replace('| `status()` | none |', '| `health()` | none |'));
  assert.notDeepEqual(renamed.KeyService, assertedPorts().KeyService);
  assert.deepEqual(renamed.KeyService, ['activeVersion', 'health', 'init', 'unwrap', 'wrap']);
  const dropped = documentedPorts(guide.replace(/^\| `verifyPaymentMethod\(.*\n/m, ''));
  assert.ok(!dropped.PaymentProvider.includes('verifyPaymentMethod'));
  const problems = referenceProblems(guidePath, '[a](missing.md) [b](../operations/go-live-checklist.md#no-such-heading) `services/api/src/nowhere.mjs` `services/api/src/integrations/travel/<id>.mjs`');
  assert.deepEqual(problems, [
    `${guidePath}: link missing.md -> docs/integrations/missing.md does not exist`,
    `${guidePath}: link ../operations/go-live-checklist.md#no-such-heading names no heading #no-such-heading`,
    `${guidePath}: \`services/api/src/nowhere.mjs\` does not exist`,
  ]);
  assert.equal(slug('### 4. Port reference'.replace(/^#+\s*/, '')), '4-port-reference');
});
