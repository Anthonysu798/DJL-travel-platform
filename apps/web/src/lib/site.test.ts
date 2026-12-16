import { describe, expect, it } from "vitest";
import robots from "@/app/robots";
import sitemap from "@/app/sitemap";
import { splitLocalePath } from "./locale-path";
import { legalReviewPending, legalRobots, localWebOrigin, privateRoutes, publicRoutes, siteOrigin } from "./site";

describe("site origin", () => {
  it("uses a configured http(s) origin and falls back to loopback otherwise", () => {
    expect(siteOrigin("https://travel.example.test/some/path")).toBe("https://travel.example.test");
    expect(siteOrigin(undefined)).toBe(localWebOrigin);
    expect(siteOrigin("javascript:alert(1)")).toBe(localWebOrigin);
    expect(siteOrigin("not a url")).toBe(localWebOrigin);
  });
});

describe("robots and sitemap", () => {
  it("lists only public pages; account, checkout and trips stay out", () => {
    const entries = sitemap().map((entry) => new URL(entry.url));
    const urls = [...new Set(entries.map((url) => splitLocalePath(url.pathname).path))];
    expect(urls).toEqual([
      "/", "/hotels", "/flights", "/cars", "/how-to-book",
      "/guides", "/guides/book-a-hotel", "/guides/book-a-flight", "/guides/rent-a-car", "/guides/total-price",
      "/guides/cancellation-and-refunds", "/guides/refundable-or-nonrefundable", "/guides/hotel-property-fees",
      "/guides/car-rental-deposit", "/guides/young-driver-and-one-way-fees", "/guides/booking-status",
      "/support",
    ]);
    for (const path of ["/account", "/checkout", "/trips"]) expect(urls).not.toContain(path);
    // Only collections are listed: no search (places, dates, counters or age band) ever reaches the sitemap.
    // Languages are folders, so no URL carries a query.
    expect(entries.every((url) => url.search === "")).toBe(true);
  });

  it("keeps the draft legal pages out of the sitemap until counsel approves them", () => {
    expect(legalReviewPending).toBe(true);
    expect(publicRoutes()).not.toContain("/terms");
    expect(publicRoutes()).not.toContain("/privacy");
    expect(publicRoutes(false).slice(-3)).toEqual(["/support", "/terms", "/privacy"]);
    expect(legalRobots()).toEqual({ index: false, follow: true });
    expect(legalRobots(false)).toBeUndefined();
  });

  it("leaves the legal pages crawlable so search engines can read their noindex", () => {
    const disallow = robots().rules;
    expect(JSON.stringify(disallow)).not.toMatch(/terms|privacy/);
  });

  it("disallows private routes and points at the sitemap", () => {
    const rules = robots();
    expect(rules.rules).toContainEqual({ userAgent: "*", allow: "/", disallow: [...privateRoutes] });
    expect(rules.sitemap).toBe(`${localWebOrigin}/sitemap.xml`);
  });
});
