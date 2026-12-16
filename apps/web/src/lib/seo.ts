import type { Metadata } from "next";
import { languages, type Locale } from "../../../../packages/i18n/translate";
import { localizePath } from "./locale-path";
import { isSearchKind } from "./products";
import { siteOrigin } from "./site";

// Search metadata shared by the public pages: one canonical per page, hreflang alternates for the five
// languages, Open Graph and Twitter cards, and JSON-LD builders that only describe what the page shows.
//
// Language URLs: the site picks a language from the djl_language cookie or Accept-Language, so one path
// serves every language. Crawlers send neither, so each language also has its own URL in a language
// folder, /fr/hotels (src/lib/locale-path.ts; src/proxy.ts serves it). English, the source locale, is
// the bare path and x-default.

export const siteName = "DJL Travel";
export const langParam = "lang";
export const locales = Object.keys(languages) as Locale[];

const ogLocales: Record<Locale, string> = {
  en: "en_CA",
  fr: "fr_CA",
  es: "es_ES",
  "zh-Hans": "zh_CN",
  "zh-Hant": "zh_TW",
};

export function isLocale(value: unknown): value is Locale {
  return typeof value === "string" && Object.hasOwn(languages, value);
}

/** The absolute URL of a public path in one language. English is the bare path, others a folder. */
export function localizedUrl(path: string, locale: Locale = "en", origin = siteOrigin()) {
  const url = new URL(localizePath(path, locale), origin);
  return url.toString().replace(/\/$/, "") || origin;
}

/** hreflang alternates for a path: every language plus x-default (English). */
export function languageAlternates(path: string, origin = siteOrigin()): Record<string, string> {
  const entries = locales.map((locale) => [locale, localizedUrl(path, locale, origin)]);
  return Object.fromEntries([...entries, ["x-default", localizedUrl(path, "en", origin)]]);
}

type PageInput = {
  /** The page's path without a query, e.g. "/hotels". */
  path: string;
  /** The translated page title, without the brand (the layout template adds it). */
  title: string;
  /** The translated meta description: one or two plain sentences about what the page offers. */
  description: string;
  locale: Locale;
  /** False for pages that should be crawled but not indexed, such as dated searches. */
  indexable?: boolean;
};

/**
 * The share image (src/app/opengraph-image.jpg). A page that sets its own openGraph replaces the inherited one
 * entirely, so every page names the image again.
 */
export const shareImage = {
  url: "/opengraph-image.jpg",
  width: 1200,
  height: 630,
  type: "image/jpeg",
  alt: "A misty turquoise cove with a boathouse, the DJL Travel home page photograph",
};

/** Metadata for a public page: canonical, hreflang, Open Graph and Twitter in the request's language. */
export function pageMetadata({ path, title, description, locale, indexable = true }: PageInput): Metadata {
  const url = localizedUrl(path, locale);
  // The layout's template appends " | DJL Travel"; a title that already names the brand is used as is.
  const pageTitle = title.includes(siteName) ? { absolute: title } : title;
  if (!indexable) return { title: pageTitle, description, robots: { index: false, follow: true } };
  return {
    title: pageTitle,
    description,
    alternates: { canonical: url, languages: languageAlternates(path) },
    openGraph: {
      type: "website",
      siteName,
      url,
      title,
      description,
      locale: ogLocales[locale],
      alternateLocale: locales.filter((code) => code !== locale).map((code) => ogLocales[code]),
      images: [shareImage],
    },
    twitter: { card: "summary_large_image", title, description, images: [shareImage] },
  };
}

/** True when a collection URL carries search input beyond the language, so it is a search result page. */
export function hasSearchInput(query: Record<string, string | string[] | undefined>) {
  return Object.entries(query).some(([key, value]) => key !== langParam && value !== undefined && value !== "");
}

// ---------- JSON-LD ----------

type JsonLd = Record<string, unknown>;

/** Serialize JSON-LD for a <script> element. "<" is escaped so no value can close the element. */
export function jsonLdText(data: JsonLd | JsonLd[]) {
  return JSON.stringify(data).replace(/</g, "\\u003c");
}

/** The organization behind the site. Only facts the site itself shows: name, address of the site and logo. */
export function organizationLd(origin = siteOrigin()): JsonLd {
  return {
    "@context": "https://schema.org",
    "@type": "Organization",
    "@id": `${origin}/#organization`,
    name: siteName,
    url: `${origin}/`,
    logo: { "@type": "ImageObject", url: `${origin}/logo.png`, width: 512, height: 512 },
  };
}

/**
 * The website, in the visitor's language. The search action points at hotel search, which accepts a free-text
 * destination; it is left out when hotels are not offered (the flight search takes airport codes).
 */
export function websiteLd(locale: Locale, origin = siteOrigin()): JsonLd {
  const hotels = isSearchKind("hotels");
  return {
    "@context": "https://schema.org",
    "@type": "WebSite",
    "@id": `${origin}/#website`,
    name: siteName,
    url: `${origin}/`,
    inLanguage: locale,
    publisher: { "@id": `${origin}/#organization` },
    ...(hotels && {
      potentialAction: {
        "@type": "SearchAction",
        target: { "@type": "EntryPoint", urlTemplate: `${origin}/hotels?destination={search_term_string}` },
        "query-input": "required name=search_term_string",
      },
    }),
  };
}

/** Breadcrumbs that match the visible trail. Each item is a translated label and a path. */
export function breadcrumbLd(items: { name: string; path: string }[], locale: Locale, origin = siteOrigin()): JsonLd {
  return {
    "@context": "https://schema.org",
    "@type": "BreadcrumbList",
    itemListElement: items.map((item, index) => ({
      "@type": "ListItem",
      position: index + 1,
      name: item.name,
      item: localizedUrl(item.path, locale, origin),
    })),
  };
}

/** Questions and answers exactly as the page shows them. */
export function faqLd(questions: { question: string; answer: string }[], locale: Locale): JsonLd {
  return {
    "@context": "https://schema.org",
    "@type": "FAQPage",
    inLanguage: locale,
    mainEntity: questions.map(({ question, answer }) => ({
      "@type": "Question",
      name: question,
      acceptedAnswer: { "@type": "Answer", text: answer },
    })),
  };
}
