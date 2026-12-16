import { afterEach, describe, expect, it, vi } from "vitest";
import {
  breadcrumbLd, faqLd, hasSearchInput, isLocale, jsonLdText, languageAlternates, localizedUrl, organizationLd,
  pageMetadata, shareImage, websiteLd,
} from "./seo";

afterEach(() => vi.unstubAllEnvs());

describe("language URLs", () => {
  it("keep English on the bare path and add ?lang= for the other four languages", () => {
    expect(localizedUrl("/", "en", "https://travel.example.test")).toBe("https://travel.example.test");
    expect(localizedUrl("/", "fr", "https://travel.example.test")).toBe("https://travel.example.test/?lang=fr");
    expect(localizedUrl("/hotels", "zh-Hant", "https://travel.example.test")).toBe("https://travel.example.test/hotels?lang=zh-Hant");
    expect(Object.keys(languageAlternates("/hotels"))).toEqual(["en", "zh-Hans", "zh-Hant", "fr", "es", "x-default"]);
    expect(isLocale("es")).toBe(true);
    expect(isLocale("de")).toBe(false);
  });
});

describe("page metadata", () => {
  it("gives an indexable page one self-referencing canonical, hreflang alternates and social cards", () => {
    vi.stubEnv("DJL_PUBLIC_WEB_ORIGIN", "https://travel.example.test");
    const metadata = pageMetadata({ path: "/how-to-book", title: "Comment réserver", description: "Étapes", locale: "fr" });
    expect(metadata.alternates?.canonical).toBe("https://travel.example.test/how-to-book?lang=fr");
    expect(metadata.alternates?.languages).toMatchObject({ en: "https://travel.example.test/how-to-book", "x-default": "https://travel.example.test/how-to-book" });
    expect(metadata.openGraph).toMatchObject({ url: "https://travel.example.test/how-to-book?lang=fr", locale: "fr_CA", title: "Comment réserver" });
    expect(metadata.twitter).toMatchObject({ card: "summary_large_image", images: [shareImage] });
    // A page's own openGraph replaces the inherited one, so the share image must be named on every page.
    expect(metadata.openGraph).toMatchObject({ images: [shareImage] });
    expect(metadata.title).toBe("Comment réserver");
    expect(metadata.robots).toBeUndefined();
  });

  it("does not repeat the brand when the title already names it", () => {
    expect(pageMetadata({ path: "/guides/book-a-hotel", title: "How to book a hotel on DJL Travel", description: "…", locale: "en" }).title)
      .toEqual({ absolute: "How to book a hotel on DJL Travel" });
  });

  it("marks search result pages noindex, follow with no canonical", () => {
    const metadata = pageMetadata({ path: "/hotels", title: "Stays in Toronto", description: "…", locale: "en", indexable: false });
    expect(metadata.robots).toEqual({ index: false, follow: true });
    expect(metadata.alternates).toBeUndefined();
    expect(hasSearchInput({ destination: "Toronto", startDate: "2027-01-10" })).toBe(true);
    expect(hasSearchInput({ lang: "fr" })).toBe(false);
    expect(hasSearchInput({ destination: "" })).toBe(false);
  });
});

describe("JSON-LD", () => {
  it("cannot close its script element, whatever the text", () => {
    const text = jsonLdText({ name: "</script><script>alert(1)</script>" });
    expect(text).not.toContain("<");
    expect(JSON.parse(text).name).toBe("</script><script>alert(1)</script>");
  });

  it("describes the organization and website with no ratings, prices or invented profiles", () => {
    const organization = organizationLd("https://travel.example.test");
    expect(organization).toMatchObject({ "@type": "Organization", name: "DJL Travel", url: "https://travel.example.test/" });
    const website = websiteLd("en", "https://travel.example.test");
    expect(website).toMatchObject({
      "@type": "WebSite",
      potentialAction: { target: { urlTemplate: "https://travel.example.test/hotels?destination={search_term_string}" } },
    });
    const text = JSON.stringify([organization, website]);
    expect(text).not.toMatch(/aggregateRating|review|offers|price|sameAs|award/i);
  });

  it("builds breadcrumbs and FAQ entries from the page's own words", () => {
    expect(breadcrumbLd([{ name: "Accueil", path: "/" }, { name: "Guide", path: "/how-to-book" }], "fr", "https://t.example.test")).toEqual({
      "@context": "https://schema.org",
      "@type": "BreadcrumbList",
      itemListElement: [
        { "@type": "ListItem", position: 1, name: "Accueil", item: "https://t.example.test/?lang=fr" },
        { "@type": "ListItem", position: 2, name: "Guide", item: "https://t.example.test/how-to-book?lang=fr" },
      ],
    });
    expect(faqLd([{ question: "Q?", answer: "A." }], "en").mainEntity).toEqual([
      { "@type": "Question", name: "Q?", acceptedAnswer: { "@type": "Answer", text: "A." } },
    ]);
  });
});
