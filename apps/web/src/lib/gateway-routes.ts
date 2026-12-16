// Traveler gateway allowlist and audience rules.
//
// Only these API routes can be reached through /backend/*. Paths are matched
// segment by segment: "{id}" is one opaque identifier segment, everything else
// is literal. Anything not listed returns 404 without reaching the API.
// Keep this list in step with packages/contracts/openapi.json; the security
// parity test (tests/security/unit/policy-parity.test.mjs) enforces it.

export type GatewayMethod = "GET" | "POST" | "PUT" | "DELETE";

export const gatewayRoutes: Readonly<Record<GatewayMethod, readonly string[]>> = {
  GET: [
    "v1/discovery/home",
    "v1/discovery/collections/{id}",
    "v1/discovery/weekend-drives",
    "v1/discovery/flight-deals",
    "v1/destinations",
    "v1/destinations/popular",
    "v1/destinations/{id}",
    "v1/favorites",
    "v1/preferences",
    "v1/search-history",
    "v1/notifications",
    "v1/notifications/unread-count",
    "v1/fare-watches",
    "v1/support/cases",
    "v1/support/cases/{id}",

    "v1/session",
    "v1/account",
    "v1/hotels",
    "v1/flights",
    "v1/cars",
    "v1/rentals",
    "v1/offers/{id}",
    "v1/trips",
    "v1/trips/{id}",
  ],
  POST: [
    "v1/guest-sessions",
    "v1/favorites/merge",
    "v1/search-history",
    "v1/notifications/read-all",
    "v1/fare-watches",
    "v1/support/cases",
    "v1/support/cases/{id}/messages",
    "v1/support/cases/{id}/close",
    "v1/support/assistant",

    "v1/session",
    "v1/session/password",
    "v1/travelers",
    "v1/quotes",
    "v1/bookings",
    "v1/rental-quotes",
    "v1/rentals",
    "v1/rentals/{id}/cancel",
    "v1/trips/{id}/cancellation-quote",
    "v1/trips/{id}/cancel",
  ],
  PUT: [
    "v1/favorites/{domain}/{type}/{id}",
    "v1/preferences",
    "v1/notifications/{id}/read",
"v1/account"],
  DELETE: [
    "v1/favorites/{domain}/{type}/{id}",
    "v1/search-history",
    "v1/search-history/{id}",
    "v1/notifications/{id}",
    "v1/fare-watches/{id}",
"v1/session"],
};

const segmentPattern = /^[A-Za-z0-9_-]{1,120}$/;
const maxSegments = 8;

function matches(template: string, segments: readonly string[]): boolean {
  const parts = template.split("/");
  return parts.length === segments.length && parts.every((part, index) => (part === "{domain}" ? segments[index] === "travel" : part === "{type}" ? segments[index] === "destination" : part === "{id}" || part === segments[index]));
}

// Segments arrive decoded from the catch-all route. Any segment holding a
// slash, a dot, an encoded character or other punctuation is refused, which
// rules out traversal and encoded-slash tricks before matching.
export function isAllowedRoute(method: string, segments: readonly string[]): boolean {
  if (!Object.hasOwn(gatewayRoutes, method)) return false;
  if (segments.length === 0 || segments.length > maxSegments || !segments.every((segment) => segmentPattern.test(segment))) return false;
  return gatewayRoutes[method as GatewayMethod].some((template) => matches(template, segments));
}

// Requests that open a session. The gateway keeps the bearer token in an
// HTTP-only cookie and returns only the session summary to the browser.
export function opensSession(path: string): boolean {
  return path === "v1/session" || path === "v1/session/password" || path === "v1/travelers";
}

export type RewriteResult = { ok: true; body: string } | { ok: false; message: string };

// Session requests are rebuilt from an allowlist of fields so the browser can
// never smuggle extra properties (for example a staff proof) upstream.
export function rewriteRequestBody(path: string, raw: string, audience: string): RewriteResult {
  if (!opensSession(path)) return { ok: true, body: raw };
  let payload: Record<string, unknown> | null;
  try {
    const parsed: unknown = JSON.parse(raw);
    payload = parsed && typeof parsed === "object" && !Array.isArray(parsed) ? (parsed as Record<string, unknown>) : null;
  } catch {
    return { ok: false, message: path === "v1/session" ? "Choose a local account." : "Enter an email and a password." };
  }
  if (path === "v1/session") return { ok: true, body: JSON.stringify({ alias: payload?.alias, audience }) };
  return { ok: true, body: JSON.stringify({ email: payload?.email, password: payload?.password, ...(path === "v1/session/password" && typeof payload?.code === "string" ? {code:payload.code} : {}) }) };
}

// The cookie is cleared on sign-out and whenever the API says the session is gone.
export function clearsSessionCookie(input: { path: string; method: string; status: number; hadToken: boolean }): boolean {
  return (input.path === "v1/session" && input.method === "DELETE") || input.status === 401;
}
