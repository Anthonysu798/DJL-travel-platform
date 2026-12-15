import { NextResponse } from "next/server";
import { checkHealth, healthHeaders } from "@/lib/healthz";
import { origin } from "@/lib/server-http";

export const dynamic = "force-dynamic";

export async function GET() {
  try {
    const health = await checkHealth(origin());
    return NextResponse.json(health.body, { status: health.status, headers: healthHeaders });
  } catch {
    return NextResponse.json({ status: "unavailable" }, { status: 503, headers: healthHeaders });
  }
}
