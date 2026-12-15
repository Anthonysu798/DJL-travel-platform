import { NextRequest, NextResponse } from "next/server";
import {
  bodyTooLarge, cookieOptions, cookieSecure, correlationHeader, correlationId, csrfAllowed, expectedOrigins, forwardedFor,
  isJsonRequest, maxQueryLength, originPolicy, readBoundedText, retryAfter, sessionCookieName, upstreamIsJson, type RequestFacts,
} from "@/lib/gateway";
import { clearsSessionCookie, isAllowedRoute, opensSession, rewriteRequestBody } from "@/lib/gateway-routes";
import { profileHeaders } from "@/lib/gateway";
import { audience, origin, sessionCookie, validSession } from "@/lib/server-http";

type Context = { params: Promise<{ path: string[] }> };
const noStore = { "Cache-Control": "private, no-store, max-age=0" };

function error(status: number, code: string, message: string, extra: Record<string, string> = {}) {
  return NextResponse.json({ error: { code, message } }, { status, headers: { ...noStore, ...extra } });
}

async function handle(request: NextRequest, { params }: Context, correlation: string) {
  const segments = (await params).path;
  const method = request.method;
  if (!isAllowedRoute(method, segments)) return error(404, "UNAVAILABLE", "This item is unavailable.");
  const path = segments.join("/");
  if (request.nextUrl.search.length > maxQueryLength) return error(400, "INVALID_REQUEST", "This request is too long.");

  const env = process.env;
  const policy = originPolicy(env);
  const facts: RequestFacts = {
    host: request.headers.get("host"),
    forwardedProto: request.headers.get("x-forwarded-proto"),
    forwardedHost: request.headers.get("x-forwarded-host"),
  };
  if (policy.kind === "unconfigured") return error(503, "UNAVAILABLE", "The service is not configured.");
  if (!csrfAllowed({ method, origin: request.headers.get("origin"), fetchSite: request.headers.get("sec-fetch-site"),
    expected: expectedOrigins(policy, facts) })) {
    return error(403, "FORBIDDEN", "This request could not be accepted.");
  }

  const cookieName = sessionCookieName(sessionCookie, env);
  const cookieSecurity = cookieOptions(cookieSecure(policy, facts));
  const token = request.cookies.get(cookieName)?.value;
  const headers = new Headers(profileHeaders());
  headers.set(correlationHeader, correlation);
  const guestName = sessionCookieName("djl_travel_guest", env);
  const guest = request.cookies.get(guestName)?.value;
  if (guest && (path.startsWith("v1/favorites") || path.startsWith("v1/notifications"))) headers.set("X-DJL-Guest", guest);
  if (token && path !== "v1/guest-sessions") headers.set("Authorization", "Bearer " + token);
  const attempt = request.headers.get("Idempotency-Key");
  if (attempt) headers.set("Idempotency-Key", attempt);
  const client = forwardedFor(env, request.headers.get("x-forwarded-for"));
  if (client) headers.set("X-Forwarded-For", client);

  let body: string | undefined;
  if (method === "POST" || method === "PUT") {
    if (!isJsonRequest(request.headers.get("content-type"))) return error(415, "INVALID_REQUEST", "Use a JSON request.");
    if (bodyTooLarge(request.headers.get("content-length"))) return error(413, "INVALID_REQUEST", "This request is too large.");
    const raw = await readBoundedText(request.body);
    if (raw === null) return error(413, "INVALID_REQUEST", "This request is too large.");
    const rewritten = rewriteRequestBody(path, raw, audience);
    if (!rewritten.ok) return error(400, "INVALID_REQUEST", rewritten.message);
    body = rewritten.body;
    headers.set("Content-Type", "application/json");
  }

  let upstream: Response;
  try {
    upstream = await fetch(origin() + "/" + path + request.nextUrl.search, {
      method, body, headers, cache: "no-store", redirect: "error", signal: AbortSignal.timeout(10_000),
    });
  } catch {
    if (method === "DELETE" && path === "v1/session") {
      const local = error(503, "UNAVAILABLE", "This device was signed out. The service could not be reached.");
      local.cookies.set(cookieName, "", { ...cookieSecurity, maxAge: 0 });
      return local;
    }
    return error(503, "UNAVAILABLE", "The service could not be reached. Try again.");
  }

  const mime = upstream.headers.get("Content-Type") ?? "";
  const wait = retryAfter(upstream.headers.get("Retry-After"));
  const passOn = { ...noStore, ...(wait ? { "Retry-After": wait } : {}) };
  if (!upstreamIsJson(upstream.status, mime)) {
    const rejected = error(502, "UNAVAILABLE", "The service returned an unavailable response.", passOn);
    if (method === "DELETE" && path === "v1/session") {
      rejected.cookies.set(cookieName, "", { ...cookieSecurity, maxAge: 0 });
    }
    return rejected;
  }
  if (path === "v1/guest-sessions" && method === "POST" && upstream.ok) {
    const data = await upstream.json().catch(() => null);
    if (typeof data?.token !== "string" || !/^[a-f0-9]{64}$/.test(data.token)) return error(502, "UNAVAILABLE", "Guest session unavailable.");
    const response = NextResponse.json({ expiresAt: data.expiresAt }, { status: 201, headers: noStore });
    response.cookies.set(guestName, data.token, { ...cookieSecurity, maxAge: 90*86400 });
    return response;
  }
  if (opensSession(path) && method === "POST" && upstream.ok) {
    let data: { alias?: unknown; role?: unknown; audience?: unknown; token?: unknown };
    try { data = await upstream.json(); } catch { return error(502, "UNAVAILABLE", "The session could not be opened."); }
    if (!validSession(data) || typeof data.token !== "string" || !/^[a-f0-9]{64}$/.test(data.token)) {
      return error(502, "UNAVAILABLE", "The session could not be opened.");
    }
    const local = NextResponse.json({ alias: data.alias, role: data.role, audience: data.audience }, { status: upstream.status, headers: noStore });
    local.cookies.set(cookieName, data.token, cookieSecurity);
    return local;
  }

  if (path === "v1/session" && method === "GET" && upstream.ok) {
    const data = await upstream.json().catch(() => null);
    if (!validSession(data)) return error(401, "SESSION_UNAVAILABLE", "Sign in again to continue.", passOn);
    return NextResponse.json({ alias: data.alias, role: data.role, audience: data.audience }, { headers: passOn });
  }
  const local = new NextResponse(upstream.body, {
    status: upstream.status, headers: { ...passOn, ...(mime ? { "Content-Type": mime } : {}) },
  });
  if (upstream.ok && path === "v1/favorites/merge") local.cookies.set(guestName, "", {...cookieSecurity, maxAge: 0});
  if (guest && !token && upstream.ok && headers.has("X-DJL-Guest")) {
    local.cookies.set(guestName, guest, {...cookieSecurity, maxAge: 90*86400});
  }
  // A stale guest can fail a merge even with a valid traveler session.
  if (path !== "v1/favorites/merge" && token && clearsSessionCookie({ path, method, status: upstream.status, hadToken: Boolean(token) })) {
    local.cookies.set(cookieName, "", { ...cookieSecurity, maxAge: 0 });
  }
  return local;
}

// Every response, including the gateway's own refusals, carries the correlation id sent to the API,
// so a traveler-facing error can be matched to the API's log line. An inbound id is kept only when a
// trusted proxy set it (DJL_TRUST_PROXY); a browser-sent id is replaced with a fresh one.
async function route(request: NextRequest, context: Context) {
  const correlation = correlationId(process.env, request.headers.get(correlationHeader));
  const response = await handle(request, context, correlation);
  response.headers.set(correlationHeader, correlation);
  return response;
}

export const GET = route;
export const POST = route;
export const PUT = route;
export const DELETE = route;
