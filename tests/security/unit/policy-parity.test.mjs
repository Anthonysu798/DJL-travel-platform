// DB-free guards that fail when security policy drifts from what the clients,
// gateways and contract assume.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { isAuditAction, isAuditReason } from '../../../services/api/src/security/core.mjs';
import { allRoles, allowed, policy } from '../../../services/api/src/security/policy.mjs';
import { listActions } from '../../../services/api/src/security/staff.mjs';

const root = fileURLToPath(new URL('../../../', import.meta.url));
const openapi = JSON.parse(readFileSync(join(root, 'packages/contracts/openapi.json'), 'utf8'));
// Node strips the TypeScript types; these modules have no runtime imports.
const travelerGateway = await import('../../../apps/web/src/lib/gateway-routes.ts');
const staffGateway = await import('../../../apps/staff/src/lib/gateway-routes.ts');
const { moduleRules } = await import('../../../apps/staff/src/lib/module-rules.ts');

// Routes a gateway may expose ahead of the contract. Each entry names the spec
// that defines it and must be removed once the contract lists the route.
// GET /v1/cars left this list when contract v1.1 published it.
const pendingContract = new Map([]);

function contractHas(method, template) {
  return Boolean(openapi.paths['/' + template]?.[method.toLowerCase()]);
}

test('pending gateway routes are not yet in the contract, and the car catalog is', () => {
  for (const key of pendingContract.keys()) {
    const [method, path] = key.split(' ');
    assert.equal(contractHas(method, path.slice(1)), false, `${key} is in openapi.json now; remove it from pendingContract`);
  }
  assert.ok(contractHas('GET', 'v1/cars'), 'openapi.json defines GET /v1/cars');
  assert.ok(Object.values(travelerGateway.gatewayRoutes).flat().includes('v1/cars'), 'the traveler gateway exposes the car catalog');
});

test('staff UI module visibility mirrors the server list policy for every module', () => {
  assert.deepEqual(Object.keys(moduleRules).sort(), Object.keys(listActions).sort());
  for (const [module, action] of Object.entries(listActions)) {
    assert.ok(Object.hasOwn(policy, action), `${module} maps to a policy action`);
    assert.deepEqual([...moduleRules[module].roles].sort(), [...policy[action]].sort(), module);
    for (const role of allRoles) assert.equal(moduleRules[module].roles.includes(role), allowed(action, role), `${module} ${role}`);
  }
});

for (const [name, gateway] of [['traveler', travelerGateway], ['staff', staffGateway]]) {
  test(`${name} gateway exposes only routes the contract defines`, () => {
    for (const [method, templates] of Object.entries(gateway.gatewayRoutes)) {
      for (const template of templates) {
        const key = `${method} /${template}`;
        if (contractHas(method, template)) continue;
        assert.ok(pendingContract.has(key), `${name} gateway allows ${key}, which is not in openapi.json`);
      }
    }
  });
}

test('the traveler gateway never reaches staff or passkey routes, and the staff gateway never reaches traveler commerce', () => {
  const traveler = Object.values(travelerGateway.gatewayRoutes).flat();
  const staff = Object.values(staffGateway.gatewayRoutes).flat();
  assert.deepEqual(traveler.filter(path => /^v1\/(staff|session\/(challenge|enroll|step-up))(\/|$)/.test(path)), []);
  assert.deepEqual(staff.filter(path => /^v1\/(travelers|session\/password|quotes|bookings|trips|account|hotels|flights|cars|offers)(\/|$)/.test(path)), []);
  assert.equal(travelerGateway.isAllowedRoute('GET', ['v1', 'staff', 'cases']), false);
  assert.equal(staffGateway.isAllowedRoute('POST', ['v1', 'bookings']), false);
});

function sourceFiles(directory) {
  return readdirSync(directory).flatMap(name => {
    const path = join(directory, name);
    return statSync(path).isDirectory() ? sourceFiles(path) : path.endsWith('.mjs') ? [path] : [];
  });
}

// Audit calls take an object literal ({ action: '...', reasonCode: '...' }) or,
// for identity events, positional arguments. Unknown values are silently
// redacted by writeAudit, so every literal used in code must be allowlisted.
function auditLiterals(text) {
  const found = [];
  for (const call of text.matchAll(/\b(?:writeAudit|audit)\(\s*[A-Za-z_$][\w$]*\s*,\s*\{([\s\S]*?)\}\s*\)/g)) {
    for (const match of call[1].matchAll(/\baction\s*:\s*'([A-Za-z_]+)'/g)) found.push(['action', match[1]]);
    for (const match of call[1].matchAll(/\breasonCode\s*:\s*'([A-Za-z_]+)'/g)) found.push(['reason', match[1]]);
  }
  for (const match of text.matchAll(/\bidentityAudit\([^,]+,[^,]+,\s*'([a-z_]+)'\s*,\s*'([A-Za-z_]+)'/g)) {
    found.push(['action', match[1]], ['reason', match[2]]);
  }
  return found;
}

test('every audit action and reason code written by the API is in the audit allowlists', () => {
  const files = sourceFiles(join(root, 'services/api/src'));
  const literals = files.flatMap(file => auditLiterals(readFileSync(file, 'utf8')).map(([kind, value]) => [kind, value, file]));
  assert.ok(literals.length >= 20, 'the scan finds the audit calls');
  const missing = literals.filter(([kind, value]) => kind === 'action' ? !isAuditAction(value) : !isAuditReason(value))
    .map(([kind, value, file]) => `${kind} ${value} in ${file.slice(root.length)}`);
  assert.deepEqual(missing, []);
});

test('the audit literal scan recognises both call shapes', () => {
  assert.deepEqual(auditLiterals("await writeAudit(c, { action: 'session_open', reasonCode: 'logout', outcome: 'allow' });"),
    [['action', 'session_open'], ['reason', 'logout']]);
  assert.deepEqual(auditLiterals("await identityAudit(connection, person, 'passkey_enroll', 'proof_rejected', 'deny', now);"),
    [['action', 'passkey_enroll'], ['reason', 'proof_rejected']]);
  assert.equal(isAuditAction('not_a_real_action'), false);
});

test('the QA hold cleanup keeps its audit action and reason (fixture_qa_cleanup); unknown codes are still refused', () => {
  assert.equal(isAuditAction('fixture_qa_cleanup'), true);
  assert.equal(isAuditReason('fixture_qa_cleanup'), true);
  assert.equal(isAuditReason('fixture_qa_cleanup_all'), false);
  assert.equal(isAuditAction('fixture_cleanup'), false);
});
