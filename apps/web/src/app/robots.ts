import type { MetadataRoute } from "next";
import { aiCrawlers, privateRoutes, siteOrigin } from "@/lib/site";

// Read DJL_PUBLIC_WEB_ORIGIN per request: a static file would freeze the origin present at build time.
export const dynamic = "force-dynamic";

// Search engines and AI assistants get the same public pages and the same private exclusions. AI crawlers are
// named in their own group so the welcome is explicit (a crawler that finds its own group ignores "*", so the
// group repeats the exclusions). Removing a crawler from aiCrawlers does not block it; add a Disallow group.
export default function robots(): MetadataRoute.Robots {
  const access = { allow: "/", disallow: [...privateRoutes] };
  return {
    rules: [
      { userAgent: "*", ...access },
      { userAgent: [...aiCrawlers], ...access },
    ],
    sitemap: `${siteOrigin()}/sitemap.xml`,
  };
}
