import { SiteNav } from "./site-nav";
import { getSession } from "@/lib/server-http";

// Server shell for the navbar: reads the traveler session so the account menu reflects it.
export async function SiteHeader() {
  let alias: string | null = null;
  try { alias = (await getSession())?.alias ?? null; } catch { alias = null; }
  return <SiteNav alias={alias} />;
}
