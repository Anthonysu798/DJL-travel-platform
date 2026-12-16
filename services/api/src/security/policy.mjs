export const allRoles = ['support','manager','risk_analyst','finance','admin','auditor'];
export const policy = {
  open_workspace: allRoles, list_lookup:['support','manager'],read_masked:['support','manager'],
  assign:['manager'],add_note:['support','manager'],reveal_contact:['support'],request_refund:['support','manager'],
  list_assigned:['risk_analyst'],hold_release_or_decline:['risk_analyst'],list_pending:['finance'],
  approve_or_reject:['finance'],read_reconciliation:['finance'],invite_suspend_revoke:['admin'],
  request_or_approve_grant:['admin'],read_filtered_history:['auditor'],
  list_support_cases:['support','manager'],read_support_case:['support','manager'],
  reply_support_case:['support','manager'],resolve_support_case:['support','manager'],
};
export const allowed = (action, role) => Object.hasOwn(policy, action) && policy[action].includes(role);

export function conflictingRoles(first, second) {
  if (first === second) return false;
  if (['admin', 'auditor'].includes(first) || ['admin', 'auditor'].includes(second)) return true;
  return [first, second].includes('finance') && [first, second].some(role => role === 'support' || role === 'risk_analyst');
}
