import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { API_VARIABLES, parseHostList, parseOrigin } from '../../../services/api/src/config/schema.mjs';
import { problemCollector } from '../../../services/api/src/config/problems.mjs';

const root = new URL('../../../', import.meta.url);
const read = path => readFileSync(new URL(path, root), 'utf8');
const assignments = text => new Map(text.split('\n').map(line => /^([A-Z][A-Z0-9_]*)=(.*)$/.exec(line.trim())).filter(Boolean).map(match => [match[1], match[2]]));

test('every declared API variable is documented in services/api/.env.example', () => {
  const example = read('services/api/.env.example');
  for (const { name } of API_VARIABLES) assert.match(example, new RegExp('^#? ?' + name + '=', 'm'), name);
});

test('every declared API variable is listed in the production runbook and provider guide', () => {
  const docs = read('docs/operations/production-runbook.md') + read('docs/integrations/provider-configuration.md');
  // Every variable, synthetic-only ones included: the runbook lists each one production boot refuses.
  for (const { name } of API_VARIABLES) assert.ok(docs.includes(name), name);
  const refused = read('docs/operations/production-runbook.md').split('\n').find(line => line.startsWith('- Refused in production:'));
  for (const { name, production } of API_VARIABLES) {
    if (production === 'forbidden' && !/^DJL_MOCK_KEY_V/.test(name)) assert.ok(refused.includes('`' + name + '`'), 'refused list names ' + name);
  }
});

test('example files carry no secret values', () => {
  for (const path of ['services/api/.env.example', 'apps/web/.env.example', 'apps/staff/.env.example']) {
    const text = read(path);
    assert.ok(!/[a-f0-9]{32,}/i.test(text), path + ' contains key-like material');
    for (const [name, value] of assignments(text)) {
      const variable = API_VARIABLES.find(entry => entry.name === name);
      if (variable?.secret || /(KEY|SECRET|TOKEN|PASSWORD)(_FILE)?$/.test(name)) assert.equal(value, '', path + ': ' + name + ' must be empty');
    }
  }
});

test('the schema declares secrets with the file convention and forbids synthetic material in production', () => {
  for (const name of ['DATABASE_URL', 'DJL_IDEMPOTENCY_KEY', 'DJL_WEBHOOK_KEY', 'DJL_LOOKUP_KEY']) {
    const variable = API_VARIABLES.find(entry => entry.name === name);
    assert.equal(variable.secret, true, name);
    assert.equal(variable.file, true, name);
    assert.equal(variable.production, 'required', name);
  }
  for (const name of ['DJL_LOCAL_MODE', 'DJL_MOCK_KEY', 'DJL_LOCAL_IDENTITY_KEY', 'DJL_FIXED_CLOCK', 'DJL_MOCK_CATALOG_DELAY_MS',
    'DJL_VELOCITY_LIMIT', 'DJL_RISK_UNAVAILABLE']) {
    assert.equal(API_VARIABLES.find(entry => entry.name === name).production, 'forbidden', name);
  }
  assert.equal(new Set(API_VARIABLES.map(entry => entry.name)).size, API_VARIABLES.length, 'no duplicates');
});

test('host lists and origins are parsed strictly', () => {
  const collector = problemCollector();
  assert.deepEqual(parseHostList('API.example.com, api.example.com:443,[::1]:4300', 'H', collector), ['api.example.com', 'api.example.com:443', '[::1]:4300']);
  assert.equal(collector.size, 0);
  parseHostList('ok.example, bad_host!, x:99999', 'H', collector);
  assert.equal(collector.size, 2);
  const origins = problemCollector();
  assert.equal(parseOrigin('https://a.example', 'O', { requireHttps: true }, origins).origin, 'https://a.example');
  for (const bad of ['https://u:p@a.example', 'https://a.example/x', 'https://a.example?q', 'ftp://a.example', 'nope']) {
    assert.equal(parseOrigin(bad, 'O', { requireHttps: true }, origins), undefined, bad);
  }
  assert.equal(parseOrigin('http://a.example', 'O', { requireHttps: true }, origins), undefined);
});
