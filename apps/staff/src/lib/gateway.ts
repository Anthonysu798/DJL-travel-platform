// Pure decisions for the browser gateway (/backend/*): which origin a
// state-changing request must come from, cookie flags and name, and how
// upstream responses are passed on. Route handlers stay thin and call these.
//
// Environment (read by the route handler, never by the browser):
//   DJL_ENVIRONMENT=production  strict mode: an explicit https public origin is
//                               required, the cookie is Secure and uses __Host-.
//   DJL_PUBLIC_ORIGIN           comma-separated allowlist of public origins,
//                               e.g. https://www.example.test. Wins over everything else.
//   DJL_TRUST_PROXY=1           outside production, derive the origin from
//                               X-Forwarded-Proto/Host set by a trusted proxy,
//                               and forward X-Forwarded-For and a valid
//                               X-Correlation-ID to the API.
// With none of these set (local development) the expected origin is
// http://<Host> and only loopback hosts are accepted.
//
// This file is identical in apps/web and apps/staff; audience rules live in gateway-routes.ts.

export type GatewayEnv = {
  readonly [name: string]: string | undefined;
  DJL_ENVIRONMENT?: string;
  DJL_PUBLIC_ORIGIN?: string;
  DJL_TRUST_PROXY?: string;
};

export type OriginPolicy =
  | { kind: "configured"; origins: string[]; secure: boolean }
  | { kind: "proxy" }
  | { kind: "local" }
  | { kind: "unconfigured" };

export type RequestFacts = {
  host: string | null;
  forwardedProto: string | null;
  forwardedHost: string | null;
};

export type CookieOptions = { httpOnly: true; sameSite: "strict"; secure: boolean; path: "/" };

const hostPattern = /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)*|\[[0-9a-f:.]+\])(?::[0-9]{1,5})?$/i;
const loopbackHost = /^(?:127\.0\.0\.1|localhost|\[::1\]|[a-z0-9-]+\.localhost)(?::[0-9]{1,5})?$/i;
const maxOrigins = 10;

export const isProduction = (env: GatewayEnv) => env.DJL_ENVIRONMENT === "production";
export const trustsProxy = (env: GatewayEnv) => env.DJL_TRUST_PROXY === "1" || env.DJL_TRUST_PROXY === "true";

function parseOrigin(value: string, production: boolean): string | null {
  let url: URL;
  try { url = new URL(value); } catch { return null; }
  if (url.origin !== value) return null;
  if (url.protocol === "https:") return value;
  return url.protocol === "http:" && !production ? value : null;
}

export function originPolicy(env: GatewayEnv): OriginPolicy {
  const production = isProduction(env);
  const configured = env.DJL_PUBLIC_ORIGIN?.trim();
  if (configured) {
    const entries = configured.split(",").map((entry) => entry.trim()).filter(Boolean);
    const origins = entries.map((entry) => parseOrigin(entry, production));
    if (!entries.length || entries.length > maxOrigins || origins.some((origin) => origin === null)) return { kind: "unconfigured" };
    const valid = origins as string[];
    return { kind: "configured", origins: [...new Set(valid)], secure: production || valid.some((origin) => origin.startsWith("https:")) };
  }
  if (production) return { kind: "unconfigured" };
  if (trustsProxy(env)) return { kind: "proxy" };
  return { kind: "local" };
}

const firstValue = (value: string | null) => value?.split(",")[0]?.trim().toLowerCase() || null;

export function expectedOrigins(policy: OriginPolicy, facts: RequestFacts): string[] {
  switch (policy.kind) {
    case "configured":
      return policy.origins;
    case "proxy": {
      const proto = firstValue(facts.forwardedProto);
      const host = firstValue(facts.forwardedHost) ?? facts.host?.trim().toLowerCase() ?? null;
      if ((proto !== "http" && proto !== "https") || !host || !hostPattern.test(host)) return [];
      return [proto + "://" + host];
    }
    case "local": {
      const host = facts.host?.trim().toLowerCase();
      return host && loopbackHost.test(host) ? ["http://" + host] : [];
    }
    default:
      return [];
  }
}

const safeMethods = new Set(["GET", "HEAD"]);

// State-changing requests must name an allowed Origin and, when the browser
// sends Sec-Fetch-Site, come from the same origin. A missing Origin is refused.
export function csrfAllowed(input: { method: string; origin: string | null; fetchSite: string | null; expected: string[] }): boolean {
  // An unrecognized local Host or invalid proxy origin cannot serve reads.
  if (!input.expected.length) return false;
  if (safeMethods.has(input.method)) return true;
  if (!input.origin || !input.expected.includes(input.origin)) return false;
  return input.fetchSite === null || input.fetchSite === "same-origin";
}

export function cookieSecure(policy: OriginPolicy, facts: RequestFacts): boolean {
  switch (policy.kind) {
    case "configured": return policy.secure;
    case "proxy": return firstValue(facts.forwardedProto) === "https";
    case "local": return false;
    default: return true;
  }
}

export function cookieOptions(secure: boolean): CookieOptions {
  return { httpOnly: true, sameSite: "strict", secure, path: "/" };
}

// __Host- binds the cookie to the exact origin over HTTPS (no Domain, Path=/).
export function sessionCookieName(base: string, env: GatewayEnv): string {
  return isProduction(env) ? "__Host-" + base : base;
}

// A client address chain is forwarded only when a trusted proxy produced it.
export function forwardedFor(env: GatewayEnv, value: string | null): string | null {
  if (!trustsProxy(env) || !value || value.length > 512 || !/^[0-9a-fA-F:.,\s[\]]+$/.test(value)) return null;
  return value;
}

// X-Correlation-ID ties one browser request to the API's log line. The pattern matches the API's
// correlationIdFrom (services/api/src/observability/logger.mjs): opaque, log-safe, 8-64 chars.
export const correlationHeader = "X-Correlation-ID";
const correlationPattern = /^[A-Za-z0-9][A-Za-z0-9._-]{7,63}$/;

export function validCorrelationId(value: string | null | undefined): string | null {
  return typeof value === "string" && correlationPattern.test(value) ? value : null;
}

// An inbound id is reused only when a trusted proxy set it (the same trust as X-Forwarded-For);
// otherwise, including every id a browser sends directly, the gateway mints a fresh one.
export function correlationId(env: GatewayEnv, inbound: string | null, mint: () => string = () => crypto.randomUUID()): string {
  return (trustsProxy(env) ? validCorrelationId(inbound) : null) ?? mint();
}

export function upstreamIsJson(status: number, mime: string): boolean {
  return status === 204 || isJsonRequest(mime);
}

export function retryAfter(value: string | null): string | null {
  return value && /^[0-9]{1,5}$/.test(value) ? value : null;
}

export const maxBodyBytes = 16_384;
export const maxQueryLength = 2_048;

export function bodyTooLarge(declaredLength: string | null, actualLength?: number): boolean {
  const declared = Number(declaredLength);
  return (Number.isFinite(declared) && declared > maxBodyBytes) || (actualLength !== undefined && actualLength > maxBodyBytes);
}

// Reads a request body while counting bytes, so a body without Content-Length
// (chunked) is cut off at the limit instead of being buffered in full.
// Returns null when the body is larger than the limit.
export async function readBoundedText(stream: ReadableStream<Uint8Array> | null, limit = maxBodyBytes): Promise<string | null> {
  if (!stream) return "";
  const reader = stream.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > limit) {
      await reader.cancel().catch(() => undefined);
      return null;
    }
    chunks.push(value);
  }
  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder().decode(bytes);
}

export function isJsonRequest(contentType: string | null): boolean {
  return Boolean(contentType && /^application\/json(?:\s*;|$)/i.test(contentType));
}


// Restrict builds from the local launcher to their paired test services.
// The browser cannot choose the environment or grant access with this header.
export function profileHeaders(env: GatewayEnv = process.env): Record<string, string> {
  const pin = env.DJL_REQUIRE_PROFILE;
  if (!pin) return {};
  const valid = !isProduction(env) && (pin === "mock" || pin === "sandbox");
  return { "X-DJL-Require-Profile": valid ? pin : "unavailable" };
}

/** The launcher's profile restriction is enforced by our own API. Keep
 * internal credentials on the local hop even if the origin is misconfigured.
 * Other environments retain their separately provisioned private API origin. */
export function apiOrigin(env: GatewayEnv): string {
  const raw = env.API_ORIGIN ?? "http://127.0.0.1:4300";
  let url: URL;
  try { url = new URL(raw); } catch { throw new Error("Invalid API origin."); }
  if (env.DJL_REQUIRE_PROFILE && (
    profileHeaders(env)["X-DJL-Require-Profile"] === "unavailable" ||
    !["http:", "https:"].includes(url.protocol) ||
    !["localhost", "127.0.0.1", "[::1]"].includes(url.hostname) ||
    (raw !== url.origin && raw !== url.origin + "/")
  )) throw new Error("Invalid internal API origin.");
  return url.origin;
}
