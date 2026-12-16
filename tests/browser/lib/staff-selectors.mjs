// @ts-check
// The staff selector contract (PM decision 38, V11-STAFF-UI.2): every accessible name, label, heading, link,
// feedback text, inline validation message and CSS hook that the staff browser journeys locate, in one place.
// tests/browser/staff-live.mjs, staff.mjs, staff-cars.mjs, staff-refund-recovery.mjs, staff-view.mjs, staff-profiles.mjs
// and lib/staff-session.mjs import their selectors from
// here instead of spelling them inline, and apps/staff/src/staff-selectors.test.tsx renders the staff components
// and asserts that each entry resolves with its role and exact accessible name on the screen named in `where`
// (not a substring search of the source). It also fails when a journey spells a selector inline again.
//
// A staff UI change that renames anything below must change this file in the same change; the journeys follow.
// Values are copied verbatim from the journeys as they were on 2026-12-09: there is no git history, so whether
// they equal the pre-redesign names cannot be proven retroactively (PM decision 38). The manifest freezes the
// contract from now on.

const freeze = Object.freeze;

/** Button accessible names (getByRole('button', { name, exact: true })). Action options and their submits share a name. */
export const buttons = freeze({
  registerOrRecover: 'Register or recover a passkey',
  registerPasskey: 'Register passkey',
  signIn: 'Sign in with passkey',
  returnToSignIn: 'Return to sign-in',
  signOut: 'Sign out',
  verifyPasskey: 'Verify passkey',
  revealContact: 'Reveal contact details',
  maskContact: 'Mask contact details',
  requestRefund: 'Request refund',
  reviewRefund: 'Review refund request',
  refreshStatus: 'Refresh status',
  resolveHold: 'Resolve hold',
  addCaseNote: 'Add case note',
  reassignCase: 'Reassign case',
  reviewAccessGrant: 'Review access grant',
  manageStaffAccount: 'Manage staff account',
  verifyAndInvite: 'Verify and invite',
  search: 'Search',
});

/** Form control labels (getByLabel). */
export const labels = freeze({
  staffAlias: 'Staff alias',
  recoveryCode: 'Local recovery code',
  refundAmount: 'Refund amount',
  refundReason: 'Reason for the refund',
  decisionReason: 'Decision reason',
  caseNote: 'Case note',
  teamMemberAlias: 'Team member alias',
  auditFilter: 'Exact event ID or action',
});

/** Headings (getByRole('heading', { name })). `unavailable` matches every denial page. */
export const headings = freeze({
  cases: 'Cases',
  riskReviews: 'Risk reviews',
  refunds: 'Refunds',
  staffAccess: 'Staff access',
  auditHistory: 'Audit history',
  recordDetails: 'Record details',
  refundAndSettlement: 'Refund and settlement',
  recordUnavailable: 'Record unavailable',
  unavailable: /unavailable/i,
  inviteStaff: 'Invite staff',
});

/** Link names the console words itself (getByRole('link', { name })). */
export const links = freeze({
  openAccessRequest: 'Open access request',
});

/**
 * Names that come from record data rather than console copy: queue-row link names (the record title) and the
 * audit record heading. The API sets the refund and risk titles (services/api/src/security/staff.mjs); audit
 * titles are action codes the console words (add_note -> "Add note"); "invitee" is the clean-check seed alias.
 */
export const records = freeze({
  refundRequest: 'Refund request',
  bookingReview: 'Booking review',
  invitee: 'invitee',
  addNote: 'Add note',
  inviteSuspendRevoke: 'Invite suspend revoke',
});

/** Feedback text the journeys wait for (role=status, or role=alert for errors). passkeyVerified is a prefix. */
export const messages = freeze({
  signingOut: 'Signing out…',
  passkeyRegistered: 'Passkey registered. Sign in to continue.',
  passkeyVerified: 'Passkey verified.',
  contactMasked: 'Contact details masked.',
  refundRequested: 'Refund request sent for review.',
  refundDecision: 'Refund decision recorded.',
  riskDecision: 'Risk decision recorded.',
  caseReassigned: 'Case reassigned.',
  caseNoteAdded: 'Case note added.',
  accessDecision: 'Access decision recorded.',
  staffAccountUpdated: 'Staff account updated.',
  staffInvited: 'Staff invitation created.',
  emptyQueue: 'No records in this queue.',
});

/** Inline validation messages outside the record action forms (role=alert under the field). */
export const validation = freeze({
  alias: 'Enter your staff alias.',
  recoveryCode: 'Enter the recovery code from your local operator.',
  inviteAlias: 'Enter the alias of the person you’re inviting.',
  inviteAliasFormat: 'Use 3–40 letters, numbers or underscores, starting with a letter.',
  refundAmountFormat: 'Enter an amount like 25 or 25.50.',
});

/**
 * Expected inline messages per record action form on an empty submit, keyed by the accessible name of its submit
 * button; "<name>:<kind>" when the same action shows a different form per access record kind (member or grant).
 */
export const actionForms = freeze({
  [buttons.reassignCase]: freeze(['Enter the alias of the team member taking this case.']),
  [buttons.addCaseNote]: freeze(['Write the note before adding it to the case.']),
  [buttons.requestRefund]: freeze(['Enter the refund amount.', 'Give a reason for the refund.']),
  [buttons.revealContact]: freeze(['Confirm you need the contact details for this case.']),
  [buttons.resolveHold]: freeze(['Choose whether to release the hold or decline the booking.', 'Give a reason for this decision.']),
  [buttons.reviewRefund]: freeze(['Choose whether to approve or reject the refund.']),
  [buttons.manageStaffAccount]: freeze(['Choose whether to suspend the account or revoke the grant.']),
  [buttons.reviewAccessGrant + ':member']: freeze(['Choose the role to request.']),
  [buttons.reviewAccessGrant + ':grant']: freeze(['Confirm you reviewed the role, account and expiry before approving.']),
});

/** Status chip text (getByText(..., { exact: true })). */
export const statuses = freeze({
  settled: 'Settled',
});

/** Record field labels (dt) the car journeys read from dl.details, and the field values (dd) they expect. */
export const recordFields = freeze({
  bookingType: 'Booking type',
  pickUp: 'Pick-up',
  dropOff: 'Drop-off',
  vehicleClass: 'Vehicle class',
  rentalCompany: 'Rental company',
  contactDetails: 'Contact details',
  processingStatus: 'Processing status',
});
export const fieldValues = freeze({
  carRental: 'Car rental',
  hotel: 'Hotel',
  masked: 'Masked',
  review: 'Review',
});
/** Labels the console must never show (the journeys assert their absence). */
export const forbiddenLabels = freeze({
  pickup: 'Pickup',
});

/** CSS hooks. routeAnnouncerId is mounted by Next.js, not by the staff console. */
export const hooks = freeze({
  protectedContent: '[data-staff-protected]',
  sessionReturn: '#session-return',
  retrySession: '#session-return [data-phase="offline"] button',
  resumeSession: '#session-return [data-phase="idle"] button',
  form: 'form',
  main: 'main',
  body: 'body',
  details: 'dl.details',
  actionOption: 'button[aria-pressed]',
  staffUser: '.staff-user',
  decisionSelect: 'select[name=decision]',
  roleSelect: 'select[name=role]',
  queueReference: '.queue-reference',
  recordReference: '.record-reference',
  queryInput: 'input[name="q"]',
  passwordInput: 'input[type=password]',
  routeAnnouncerId: '__next-route-announcer__',
});

/** An anchor to an exact path: queue rows ("/staff/<module>/<id>") and workspace modules ("/staff/<module>"). */
export const linkTo = (/** @type {string} */ path) => `a[href="${path}"]`;
export const moduleLink = (/** @type {string} */ module) => linkTo(`/staff/${module}`);
/** A control scoped to the open action form, e.g. "form select[name=decision]". */
export const inForm = (/** @type {string} */ selector) => `${hooks.form} ${selector}`;
/** The focused staff select (the decision or role select, the console's only selects): the paired viewer
 * (tests/browser/staff-view.mjs) picks an option in whichever one the operator focused. */
export const focusedSelect = [hooks.decisionSelect, hooks.roleSelect].map((selector) => `${selector}:focus`).join(', ');
/** The console's refusal of an approval against a record that changed (STALE_VERSION; the API words it "Refresh this
 * record and review the current version."). staff-refund-recovery.mjs waits for it after the first refund settles. */
export const staleRecordFeedback = /current|refresh|changed/i;
/** Opaque references (UUIDs) masked in screenshots. */
export const referencePattern = /[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}/i;
/** Reference fields hidden while painting a screenshot (clean-check staff.mjs, lib/staff-session.mjs). */
export const paintHidden = freeze({
  cleanCheck: `${hooks.queueReference},${hooks.recordReference},${hooks.queryInput} {visibility:hidden !important}`,
  session: `${hooks.queueReference},${hooks.recordReference},${hooks.queryInput},${hooks.passwordInput}{visibility:hidden !important}`,
});

/** The staff modules the journeys open (workspace links and queue routes). */
export const modules = freeze(['cases', 'support', 'risk', 'refunds', 'access', 'audit']);

/**
 * Where each entry must resolve, by screen. apps/staff/src/staff-selectors.test.tsx renders each screen and
 * fails for an entry missing here, for a screen it does not know, and for an entry that does not resolve with its
 * role and exact accessible name there.
 */
export const where = freeze({
  buttons: freeze({
    registerOrRecover: ['sign-in'], registerPasskey: ['enrol'], signIn: ['sign-in'], returnToSignIn: ['enrol'],
    signOut: ['header'], verifyPasskey: ['record:cases'], revealContact: ['record:cases'], maskContact: ['record:cases:revealed'],
    requestRefund: ['record:cases'], reviewRefund: ['record:refunds'], refreshStatus: ['record:refunds'], resolveHold: ['record:risk'],
    addCaseNote: ['record:cases'], reassignCase: ['record:cases'], reviewAccessGrant: ['record:access:member', 'record:access:grant'],
    manageStaffAccount: ['record:access:member'], verifyAndInvite: ['invite'], search: modules.map((module) => `queue:${module}`),
  }),
  labels: freeze({
    staffAlias: ['sign-in', 'enrol', 'invite'], recoveryCode: ['enrol'], refundAmount: ['form:request_refund'],
    refundReason: ['form:request_refund'], decisionReason: ['form:hold_release_or_decline'], caseNote: ['form:add_note'],
    teamMemberAlias: ['form:assign'], auditFilter: ['queue:audit'],
  }),
  headings: freeze({
    cases: ['queue:cases'], riskReviews: ['queue:risk'], refunds: ['queue:refunds'], staffAccess: ['queue:access'],
    auditHistory: ['queue:audit'], recordDetails: ['record:cases', 'record:risk', 'record:access:member', 'record:audit'],
    refundAndSettlement: ['record:refunds'], recordUnavailable: ['unavailable'], unavailable: ['unavailable', 'unavailable:workspace'],
    inviteStaff: ['invite'],
  }),
  links: freeze({ openAccessRequest: ['record:access:requested'] }),
  records: freeze({
    refundRequest: ['queue:refunds'], bookingReview: ['queue:risk'], invitee: ['queue:access'], addNote: ['queue:audit', 'record:audit'],
    inviteSuspendRevoke: ['queue:audit'],
  }),
  messages: freeze({
    signingOut: ['session:ending'],
    passkeyRegistered: ['enrol:registered'], passkeyVerified: ['record:cases:verified'], contactMasked: ['record:cases:masked'],
    refundRequested: ['done:request_refund'], refundDecision: ['done:approve_or_reject'], riskDecision: ['done:hold_release_or_decline'],
    caseReassigned: ['done:assign'], caseNoteAdded: ['done:add_note'], accessDecision: ['done:request_or_approve_grant'],
    staffAccountUpdated: ['done:invite_suspend_revoke'], staffInvited: ['invite:sent'], emptyQueue: ['queue:empty'],
  }),
  validation: freeze({
    alias: ['sign-in:empty'], recoveryCode: ['enrol:empty'], inviteAlias: ['invite:empty'], inviteAliasFormat: ['invite:bad-alias'],
    refundAmountFormat: ['form:request_refund:bad-amount'],
  }),
  statuses: freeze({ settled: ['record:refunds:settled'] }),
  recordFields: freeze({
    bookingType: ['fields:car-case', 'fields:hotel-case'], pickUp: ['fields:car-case'], dropOff: ['fields:car-case'],
    vehicleClass: ['fields:car-case'], rentalCompany: ['fields:car-case'], contactDetails: ['fields:car-case'],
    processingStatus: ['fields:car-refund'],
  }),
  fieldValues: freeze({
    carRental: ['fields:car-case'], hotel: ['fields:hotel-case'], masked: ['fields:car-case'], review: ['fields:car-refund'],
  }),
  hooks: freeze({
    protectedContent: ['session:verified'],
    sessionReturn: ['session:ending'], retrySession: ['session:ending'], resumeSession: ['session:ending'],
    form: ['form:add_note'], main: ['layout'], body: ['layout'], details: ['record:cases'], actionOption: ['record:cases'],
    staffUser: ['header'], decisionSelect: ['form:hold_release_or_decline', 'form:approve_or_reject'], roleSelect: ['form:request_or_approve_grant:member'],
    queueReference: ['queue:cases'], recordReference: ['record:cases'], queryInput: modules.map((module) => `queue:${module}`),
    passwordInput: ['enrol'], routeAnnouncerId: ['next.js'],
  }),
});
