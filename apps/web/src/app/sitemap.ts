import type { MetadataRoute } from "next";
import { publicRoutes, siteOrigin } from "@/lib/site";
import { languageAlternates, localizedUrl, locales } from "@/lib/seo";

// Read DJL_PUBLIC_WEB_ORIGIN per request: a static file would freeze the origin present at build time.
export const dynamic = "force-dynamic";

// Every public page in every language. Each entry lists all its language versions (hreflang), as Google
// asks for sitemaps that declare alternates. English comes first and is the bare path.
export default function sitemap(): MetadataRoute.Sitemap {
  const origin = siteOrigin();
  return publicRoutes().flatMap((path) => {
    const languages = languageAlternates(path, origin);
    return locales.map((locale) => ({
      url: localizedUrl(path, locale, origin),
      changeFrequency: path === "/terms" || path === "/privacy" || path === "/how-to-book" || path.startsWith("/guides") ? "monthly" : "weekly",
      priority: path === "/" ? 1 : 0.6,
      alternates: { languages },
    }));
  });
}
