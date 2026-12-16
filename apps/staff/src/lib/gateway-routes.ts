// Staff gateway allowlist and audience rules.
//
// Only these API routes can be reached through /backend/*. Paths are matched
// segment by segment: "{id}" is one opaque identifier segment, everything else
// is literal. Anything not listed returns 404 without reaching the API.
// Keep this list in step with packages/contracts/openapi.json; the security
// parity test (tests/security/unit/policy-parity.test.mjs) enforces it.

export type GatewayMethod = "GET" | "POST" | "DELETE";

export const gatewayRoutes: Readonly<Record<GatewayMethod, readonly string[]>> = {
  GET: [
    "v1/session",
    "v1/staff",
    "v1/staff/cases",
    "v1/staff/cases/{id}",
    "v1/staff/risk",
    "v1/staff/risk/{id}",
    "v1/staff/refunds",
    "v1/staff/refunds/{id}",
    "v1/staff/access",
    "v1/staff/access/{id}",
    "v1/staff/audit",
    "v1/staff/audit/{id}",
    "v1/staff/support",
    "v1/staff/support/{id}",
  ],
  POST: [
    "v1/session",
    "v1/session/step-up",
    "v1/session/challenge",
    "v1/session/enroll",
    "v1/staff/access",
    "v1/staff/cases/{id}",
    "v1/staff/risk/{id}",
    "v1/staff/refunds/{id}",
    "v1/staff/access/{id}",
    "v1/staff/support/{id}",
  ],
  DELETE: ["v1/session"],
};

const segmentPattern = /^[A-Za-z0-9_-]{1,120}$/;
const maxSegments = 8;

function matches(template: string, segments: readonly string[]): boolean {
  const parts = template.split("/");
  return parts.length === segments.length && parts.every((part, index) => part === "{id}" || part === segments[index]);
}

// Segments arrive decoded from the catch-all route. Any segment holding a
// slash, a dot, an encoded character or other punctuation is refused, which
// rules out traversal and encoded-slash tricks before matching.
export function isAllowedRoute(method: string, segments: readonly string[]): boolean {
  if (!Object.hasOwn(gatewayRoutes, method)) return false;
  if (segments.length === 0 || segments.length > maxSegments || !segments.every((segment) => segmentPattern.test(segment))) return false;
  return gatewayRoutes[method as GatewayMethod].some((template) => matches(template, segments));
}

// Only passkey sign-in opens a staff session through the gateway.
export function opensSession(path: string): boolean {
  return path === "v1/session";
}

export type RewriteResult = { ok: true; body: string } | { ok: false; message: string };

// The sign-in body is rebuilt from an allowlist: alias, the fixed staff
// audience and the passkey proof. Other requests pass through unchanged.
export function rewriteRequestBody(path: string, raw: string, audience: string): RewriteResult {
  if (!opensSession(path)) return { ok: true, body: raw };
  try {
    const parsed: unknown = JSON.parse(raw);
    const payload = parsed && typeof parsed === "object" && !Array.isArray(parsed) ? (parsed as Record<string, unknown>) : null;
    return { ok: true, body: JSON.stringify({ alias: payload?.alias, audience, proof: payload?.proof }) };
  } catch {
    return { ok: false, message: "Choose a local account." };
  }
}

// Passkey challenge and enrolment answer 401 for a wrong proof without ending
// an existing session, so only other 401s clear the cookie.
const keepsSessionOn401 = new Set(["v1/session/challenge", "v1/session/enroll"]);

export function clearsSessionCookie(input: { path: string; method: string; status: number; hadToken: boolean }): boolean {
  if (input.path === "v1/session" && input.method === "DELETE") return true;
  return input.hadToken && input.status === 401 && !keepsSessionOn401.has(input.path);
}
