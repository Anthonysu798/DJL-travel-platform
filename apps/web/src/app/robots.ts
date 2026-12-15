import type { MetadataRoute } from "next";
import { privateRoutes, siteOrigin } from "@/lib/site";

// Read DJL_PUBLIC_WEB_ORIGIN per request: a static file would freeze the origin present at build time.
export const dynamic = "force-dynamic";

export default function robots(): MetadataRoute.Robots {
  return {
    rules: { userAgent: "*", allow: "/", disallow: [...privateRoutes] },
    sitemap: `${siteOrigin()}/sitemap.xml`,
  };
}
