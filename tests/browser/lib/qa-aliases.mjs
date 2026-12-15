// Naming rules for additive QA staff aliases on the live local stack.
// Every alias the QA platform writes is qa_<6 hex run id>_<role slot>, at most 40 characters,
// so it can never collide with or be mistaken for a seeded fixture alias.
import { randomBytes } from 'node:crypto';

export const QA_ALIAS_PATTERN = /^qa_[0-9a-f]{6}_[a-z_]+$/;
export const QA_RUN_PATTERN = /^[0-9a-f]{6}$/;
export const QA_TEAM = 'desk';

// slot -> {role, audience}. One alias per staff role plus the peers needed for maker/checker flows.
export const QA_SLOTS = Object.freeze({
  support: { role: 'support', audience: 'staff' },
  support_peer: { role: 'support', audience: 'staff' },
  manager: { role: 'manager', audience: 'staff' },
  risk_analyst: { role: 'risk_analyst', audience: 'staff' },
  finance: { role: 'finance', audience: 'staff' },
  admin_a: { role: 'admin', audience: 'staff' },
  admin_b: { role: 'admin', audience: 'staff' },
  auditor: { role: 'auditor', audience: 'staff' },
  traveler: { role: 'traveler', audience: 'traveler' },
});
export const STAFF_ROLES = Object.freeze(['support', 'manager', 'risk_analyst', 'finance', 'admin', 'auditor']);

export function newRunId(bytes = randomBytes) {
  return bytes(3).toString('hex');
}

export function assertRun(run) {
  if (!QA_RUN_PATTERN.test(String(run))) throw new Error('A QA run id is exactly 6 lowercase hex characters.');
  return run;
}

export function qaOrg(run) {
  return 'qa_' + assertRun(run);
}

export function isQaAlias(alias, run) {
  if (typeof alias !== 'string' || alias.length > 40 || !QA_ALIAS_PATTERN.test(alias)) return false;
  return run === undefined || alias.startsWith('qa_' + run + '_');
}

export function qaAlias(run, slot) {
  if (!/^[a-z_]+$/.test(String(slot))) throw new Error('Invalid QA alias slot.');
  const alias = `qa_${assertRun(run)}_${slot}`;
  if (!isQaAlias(alias, run)) throw new Error('QA alias exceeds the alias rules.');
  return alias;
}

export function qaAliases(run) {
  return Object.fromEntries(Object.keys(QA_SLOTS).map(slot => [slot, qaAlias(run, slot)]));
}

// Every staff role must have at least one alias, or a journey cannot cover it.
export function coveredRoles() {
  return [...new Set(Object.values(QA_SLOTS).filter(s => s.audience === 'staff').map(s => s.role))].sort();
}
