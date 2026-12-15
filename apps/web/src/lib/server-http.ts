import { cache } from "react";
import { cookies } from "next/headers";
import { DjlClient, type SessionInfo, type Transport } from "@contract";
import { apiOrigin, profileHeaders, sessionCookieName, type GatewayEnv } from "./gateway";
import { ApiError, decodeResponse } from "./http";

export const origin = () => apiOrigin(process.env);
export const audience = "traveler";
export const sessionCookie = "djl_traveler_session";

export function validSession<T>(value: T): value is T & SessionInfo {
  if (!value || typeof value !== "object") return false;
  const { audience: target, role, alias } = value as Partial<SessionInfo>;
  return target === audience && typeof role === "string" && role === "traveler" &&
    typeof alias === "string" && alias.length > 0 && alias.trim() === alias;
}

type CookieJar = { get(name: string): { value: string } | undefined };

// The gateway names the cookie with sessionCookieName (__Host-djl_traveler_session in production), so
// server rendering reads it under the same name or it would never find the session.
export function sessionToken(jar: CookieJar, env: GatewayEnv = process.env): string | undefined {
  return jar.get(sessionCookieName(sessionCookie, env))?.value;
}

export async function serverClient(anonymous = false) {
  const token = anonymous ? undefined : sessionToken(await cookies(), process.env);
  const transport: Transport = async (method, path, body, headers) => {
    const response = await fetch(origin() + path, {
      method,
      headers: { ...headers, ...profileHeaders(), ...(token ? { Authorization: "Bearer " + token } : {}),
        ...(body === undefined ? {} : { "Content-Type": "application/json" }) },
      body: body === undefined ? undefined : JSON.stringify(body),
      cache: "no-store",
      redirect: "error",
      signal: AbortSignal.timeout(path.startsWith("/v1/flights?") || path.startsWith("/v1/hotels?") || path.startsWith("/v1/car-rates?") ? 65_000 : 20_000),
    });
    return decodeResponse(response);
  };
  return new DjlClient(transport);
}

// Memoized per server request, so a page and its generateMetadata ask the API once.
export const getSession = cache(async (): Promise<SessionInfo | null> => {
  try {
    const session = await (await serverClient()).currentSession();
    return validSession(session) ? session : null;
  } catch (error) {
    if (error instanceof ApiError && [401, 403, 404].includes(error.status)) return null;
    throw error;
  }
});
