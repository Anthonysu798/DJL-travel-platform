import { DjlClient, type Transport } from "@contract";

export class ApiError extends Error {
  constructor(readonly status: number, readonly code: string, message: string) {
    super(message);
  }
}

/**
 * What a 429 RATE_LIMITED refusal reads wherever the staff app shows one, as on the web and mobile (PM decisions 53,
 * 129 (17) and 130 (7)). The staff app shows no Retry-After countdown, so a Retry-After does not change it.
 */
export const rateLimitedMessage = "Too many attempts. Wait a few minutes, then try again.";

export async function decodeResponse(response: Response): Promise<unknown> {
  if (response.status === 204) return {};
  const data = await response.json().catch(() => ({}));
  if (!response.ok) {
    // A 429 that names no code is the throttle, as on the web (apps/web/src/lib/http.ts).
    throw new ApiError(response.status, data?.error?.code ?? (response.status === 429 ? "RATE_LIMITED" : "UNAVAILABLE"),
      data?.error?.message ?? "This service is temporarily unavailable. Try again.");
  }
  return data;
}

const browserTransport: Transport = async (method, path, body, headers) => {
  const response = await fetch("/backend" + path, {
    method,
    headers: { ...headers, ...(body === undefined ? {} : { "Content-Type": "application/json" }) },
    body: body === undefined ? undefined : JSON.stringify(body),
    credentials: "same-origin",
    cache: "no-store",
    ...(method === "DELETE" && path === "/v1/session" ? { signal: AbortSignal.timeout(12_000) } : {}),
  });
  return decodeResponse(response);
};

export const client = new DjlClient(browserTransport);

export function message(error: unknown) {
  if (error instanceof ApiError && error.code === "RATE_LIMITED") return rateLimitedMessage;
  return error instanceof ApiError
    ? error.message
    : "The service could not be reached. Check your connection and try again.";
}
