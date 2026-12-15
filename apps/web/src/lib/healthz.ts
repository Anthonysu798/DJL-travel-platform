// GET /healthz for container and load-balancer probes. The app is healthy when it can reach the
// API's readiness endpoint within the budget; the body never carries upstream detail.
// This file is identical in apps/web and apps/staff.

export const readinessPath = "/readyz";
export const readinessBudgetMs = 1_500;

export type Health = { status: 200 | 503; body: { status: "ok" | "unavailable" } };

export async function checkHealth(apiOrigin: string, fetcher: typeof fetch = fetch, budgetMs = readinessBudgetMs): Promise<Health> {
  try {
    const response = await fetcher(apiOrigin + readinessPath, {
      method: "GET", cache: "no-store", redirect: "error", signal: AbortSignal.timeout(budgetMs),
    });
    await response.body?.cancel().catch(() => undefined);
    if (response.ok) return { status: 200, body: { status: "ok" } };
  } catch {
    // Timeout, refused connection or redirect: fall through to unavailable.
  }
  return { status: 503, body: { status: "unavailable" } };
}

export const healthHeaders = { "Cache-Control": "no-store, max-age=0", "X-Robots-Tag": "noindex" } as const;
