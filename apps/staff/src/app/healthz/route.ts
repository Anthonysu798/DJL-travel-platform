import { NextResponse } from "next/server";
import { origin } from "@/lib/server-http";

// GET /healthz for container and load-balancer health checks. 200 {status:"ok"} when the staff app
// can reach the API's readiness endpoint within 1.5s, otherwise 503. The body never carries the
// API's own answer, addresses or error detail. No session is read.
export const dynamic = "force-dynamic";
const readinessTimeoutMs = 1_500;
const noStore = { "Cache-Control": "no-store, max-age=0" };

export async function GET() {
  let ready = false;
  try {
    const upstream = await fetch(origin() + "/readyz", {
      method: "GET", cache: "no-store", redirect: "error", signal: AbortSignal.timeout(readinessTimeoutMs),
    });
    ready = upstream.ok;
    await upstream.body?.cancel().catch(() => undefined);
  } catch {
    ready = false;
  }
  return NextResponse.json({ status: ready ? "ok" : "unavailable" }, { status: ready ? 200 : 503, headers: noStore });
}
