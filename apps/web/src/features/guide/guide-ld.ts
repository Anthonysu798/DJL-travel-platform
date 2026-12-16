import type { Locale } from "../../../../../packages/i18n/translate";
import { localizedUrl } from "@/lib/seo";
import { siteOrigin } from "@/lib/site";
import { guidesUpdated } from "./guides";

/** An Article for a guide page: its translated headline and summary, the organization as author, the check date. */
export function guideArticleLd(input: { path: string; headline: string; description: string; locale: Locale }, origin = siteOrigin()) {
  const url = localizedUrl(input.path, input.locale, origin);
  return {
    "@context": "https://schema.org",
    "@type": "Article",
    headline: input.headline,
    description: input.description,
    inLanguage: input.locale,
    url,
    mainEntityOfPage: url,
    image: `${origin}/opengraph-image.jpg`,
    datePublished: guidesUpdated,
    dateModified: guidesUpdated,
    author: { "@type": "Organization", "@id": `${origin}/#organization`, name: "DJL Travel", url: `${origin}/` },
    publisher: { "@id": `${origin}/#organization` },
  };
}
