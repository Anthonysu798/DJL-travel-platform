import type { Metadata } from "next";
import { enabledProducts } from "./products";
import { guides } from "@/features/guide/guides";

// The traveler site's public origin, used for canonical metadata, robots.txt and the sitemap.
// Production sets DJL_PUBLIC_WEB_ORIGIN; local builds fall back to the loopback web origin.
export const localWebOrigin = "http://localhost:3000";

export function siteOrigin(value = process.env.DJL_PUBLIC_WEB_ORIGIN) {
  if (!value) return localWebOrigin;
  try {
    const url = new URL(value);
    return url.protocol === "https:" || url.protocol === "http:" ? url.origin : localWebOrigin;
  } catch {
    return localWebOrigin;
  }
}

/**
 * The terms and privacy pages hold placeholder copy until counsel approves it. While this is true
 * they carry robots noindex and stay out of the sitemap. They remain crawlable (not in robots.txt
 * disallow) so search engines can read the noindex. Set to false only with counsel's sign-off.
 */
export const legalReviewPending = true;
export const legalRoutes = ["/terms", "/privacy"] as const;

/** Robots metadata for the legal pages: noindex (links still followed) while review is pending. */
export function legalRobots(pending = legalReviewPending): Metadata["robots"] {
  return pending ? { index: false, follow: true } : undefined;
}

/** Public, indexable pages. Account, checkout, trips and the API proxy are never listed. */
export function publicRoutes(pending = legalReviewPending) {
  return [
    "/",
    ...enabledProducts().map((product) => `/${product.route}`),
    "/how-to-book",
    "/guides",
    ...guides().map((guide) => `/guides/${guide.slug}`),
    "/support",
    ...(pending ? [] : legalRoutes),
  ];
}

/** Paths crawlers must not visit: signed-in and transactional pages, and the API proxy. */
export const privateRoutes = ["/account", "/checkout", "/trips", "/backend/"] as const;

/**
 * AI assistants' crawlers, welcome on public pages (robots.ts). Retrieval agents fetch pages to answer a
 * question or cite a source; training crawlers collect pages for model training. The owner decides on the
 * training crawlers (docs/operations/seo-geo.md); blocking them does not remove the site from AI answers.
 */
export const aiCrawlers = [
  // Answers and citations
  "OAI-SearchBot", "ChatGPT-User", "Claude-SearchBot", "Claude-User", "PerplexityBot", "Perplexity-User",
  "DuckAssistBot", "MistralAI-User",
  // Training and grounding
  "GPTBot", "ClaudeBot", "Google-Extended", "Applebot-Extended", "Amazonbot", "meta-externalagent", "CCBot",
] as const;
