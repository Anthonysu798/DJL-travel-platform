import type { MetadataRoute } from "next";
import { publicRoutes, siteOrigin } from "@/lib/site";

// Read DJL_PUBLIC_WEB_ORIGIN per request: a static file would freeze the origin present at build time.
export const dynamic = "force-dynamic";

export default function sitemap(): MetadataRoute.Sitemap {
  const origin = siteOrigin();
  return publicRoutes().map((path) => ({
    url: origin + (path === "/" ? "" : path),
    changeFrequency: path === "/terms" || path === "/privacy" ? "yearly" : "weekly",
    priority: path === "/" ? 1 : 0.6,
  }));
}
