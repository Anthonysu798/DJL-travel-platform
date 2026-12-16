// Pure staff module rules: which roles see which module, how records link and how values read.
// No icon or React import, so these run in unit tests and server code alike. The API stays the
// authority for every permission; the client only uses these to decide what to show.
import type { DjlClient, StaffItem } from "@contract";

export const moduleRules = {
  cases: { label: "Cases", roles: ["support", "manager"], list: "listCases", get: "getCases", act: "actCases" },
  support: { label: "Support inbox", roles: ["support", "manager"], list: "listSupport", get: "getSupport", act: "actSupport" },
  risk: { label: "Risk reviews", roles: ["risk_analyst"], list: "listRisk", get: "getRisk", act: "actRisk" },
  refunds: { label: "Refunds", roles: ["finance"], list: "listRefunds", get: "getRefunds", act: "actRefunds" },
  access: { label: "Staff access", roles: ["admin"], list: "listAccess", get: "getAccess", act: "actAccess" },
  audit: { label: "Audit history", roles: ["auditor"], list: "listAudit", get: "getAudit", act: null },
} as const satisfies Record<string, {
  label: string; roles: readonly string[];
  list: keyof DjlClient; get: keyof DjlClient; act: keyof DjlClient | null;
}>;

export type Module = keyof typeof moduleRules;

export const moduleOrder = Object.keys(moduleRules) as Module[];

export function isModule(value: string): value is Module {
  return Object.prototype.hasOwnProperty.call(moduleRules, value);
}

export function allowed(module: Module, role: string) {
  return (moduleRules[module].roles as readonly string[]).includes(role);
}

export function itemHref(module: Module, item: Pick<StaffItem, "id" | "fields">) {
  const prefix = module === "access" && item.fields.type === "grant" ? "/staff/access/requests" : `/staff/${module}`;
  return `${prefix}/${encodeURIComponent(item.id)}`;
}

// Codes whose sentence-case form reads wrong. Everything else falls back to the generic rule, so
// an unknown code still renders as readable text instead of disappearing.
const knownLabels: Readonly<Record<string, string>> = {
  hotel: "Hotel", flight: "Flight", car: "Car rental",
  awaiting_traveler: "Waiting for traveler", checkIn: "Flight check-in", carReturn: "Car return",
  economy: "Economy", compact: "Compact", midsize: "Midsize", fullsize: "Full-size",
  suv: "SUV", premium: "Premium", minivan: "Minivan",
};

// Internal safe codes (UPPER_SNAKE) that staff and operations views can show: audit reason codes,
// risk review reasons and worker events. Each gets a sentence an operator can act on.
export const safeCodeLabels: Readonly<Record<string, string>> = {
  PAYMENT_BINDING_CHANGED: "Payment amount or currency changed; needs review",
  PAYMENT_OUTCOME_UNKNOWN: "Payment result unknown; reconciling",
  PAYMENT_METHOD_UNVERIFIED: "No verified payment method; needs a new payment",
  WORKER_RETRY_EXHAUSTED: "Automatic retries used up; needs manual follow-up",
  OPERATION_REDRIVEN: "Operation queued again by staff",
  REFUND_APPROVAL_REVOKED: "Refund approval withdrawn",
  OUTCOME_UNKNOWN: "Result unknown; reconciling",
  SUPPLIER_OUTCOME_UNKNOWN: "Supplier result unknown; reconciling",
  RISK_UNAVAILABLE: "Risk check unavailable; held for review",
  ACCESS_DENIED: "Access denied",
  ACTION_DENIED: "Action not allowed for this role",
  APPROVAL_DENIED: "Approval not allowed for this account",
  BINDING_CHANGED: "Request changed since approval; needs fresh approval",
  STALE_VERSION: "Record changed; reload before acting",
  CONTACT_UNAVAILABLE: "Contact details unavailable",
  DECISION_REQUIRED: "Decision and reason required",
  PURPOSE_REQUIRED: "Purpose required",
  GRANT_CONFLICT: "Conflicting access grant",
  GRANT_DENIED: "Access grant not allowed",
  LAST_ADMIN: "Last administrator cannot be removed",
  INVALID_ALIAS: "Staff account not recognized",
  INVALID_COMMAND: "Request not recognized",
  INVALID_NOTE: "Note not accepted",
  INVALID_QUERY: "Search not accepted",
  INVALID_REFUND: "Refund amount or currency not accepted",
  LOOKUP_LIMIT: "Lookup limit reached",
  METHOD_UNAVAILABLE: "Action unavailable",
  STEP_UP_REQUIRED: "Fresh passkey check required",
  UNAVAILABLE: "Record unavailable",
  // Further reason codes the API audit allowlist accepts (services/api/src/security/core.mjs). Staff
  // actions can be refused by deeper services (refund approval, servicing) or by sign-in checks, and
  // the auditor must be able to tell these apart rather than see the generic fallback.
  REFUND_LIMIT: "Refund exceeds the remaining refundable amount",
  REFUND_APPROVAL_REQUIRED: "Current refund approval required",
  STALE_REQUEST: "Request out of date; review the current version",
  TRIP_NOT_SERVICEABLE: "Trip cannot be serviced in its current state",
  PROVIDER_UNAVAILABLE: "Provider unavailable; try again later",
  MOCK_PROVIDER_OUTAGE: "Provider outage (test drill)",
  SESSION_UNAVAILABLE: "Session ended or not recognized",
  SIGN_IN_REQUIRED: "Not signed in",
  ACCOUNT_LOCKED: "Account temporarily locked after repeated attempts",
  EMAIL_UNAVAILABLE: "Email address already in use",
  INVALID_DETAILS: "Details not accepted",
};

// Shown for any UPPER_SNAKE code the console does not know yet. It never echoes the code itself.
export const unknownSafeCodeLabel = "Unrecognized system status; needs review";

const safeCodePattern = /^[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+$/;
const has = (map: Readonly<Record<string, string>>, key: string) => Object.prototype.hasOwnProperty.call(map, key);

export function label(value: string) {
  if (has(knownLabels, value)) return knownLabels[value];
  if (has(safeCodeLabels, value)) return safeCodeLabels[value];
  if (safeCodePattern.test(value)) return unknownSafeCodeLabel;
  return value.replaceAll("_", " ").replace(/^./, (letter) => letter.toUpperCase());
}

export function money(amount: number, currency: string) {
  const formatter = new Intl.NumberFormat("en-CA", { style: "currency", currency, currencyDisplay: "code" });
  return formatter.format(amount / 10 ** (formatter.resolvedOptions().maximumFractionDigits ?? 2));
}

// Two-letter initials for the header avatar, from an alias such as "risk_analyst" or "admin_A".
export function initials(alias: string) {
  const parts = alias.split(/[_\s.-]+/).filter(Boolean);
  const letters = parts.length > 1 ? parts[0][0] + parts[1][0] : alias.slice(0, 2);
  return letters.toUpperCase();
}
