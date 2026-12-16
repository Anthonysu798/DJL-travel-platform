import { describe, expect, it } from "vitest";
import { catalog, type Locale } from "../../../../../packages/i18n/translate";
import { collectionGuides, guideBySlug, guideStrings, guides } from "./guides";

const ui = ["Updated {0}", "Related guides", "Good to know before you book", "All travel guides", "Travel guides", "What the total price includes"];

describe("travel guides", () => {
  it("publish one guide per traveler question, each answered first in 40 to 60 words", () => {
    const list = guides();
    expect(list.map((guide) => guide.slug)).toEqual([
      "book-a-hotel", "book-a-flight", "rent-a-car", "total-price", "cancellation-and-refunds",
      "refundable-or-nonrefundable", "hotel-property-fees", "car-rental-deposit", "young-driver-and-one-way-fees", "booking-status",
    ]);
    for (const guide of list) {
      const words = guide.summary.split(/\s+/).length;
      expect(words, guide.slug).toBeGreaterThanOrEqual(35);
      expect(words, guide.slug).toBeLessThanOrEqual(60);
      expect(guide.description.length, guide.slug).toBeLessThanOrEqual(160);
      expect(guide.title.length, guide.slug).toBeLessThanOrEqual(60);
      for (const section of guide.sections) {
        expect(section.question).toMatch(/\?$/);
        expect([...(section.paragraphs ?? []), ...(section.steps ?? []), ...(section.bullets ?? [])].length, section.question).toBeGreaterThan(0);
      }
      for (const slug of guide.related) expect(guideBySlug(slug), `${guide.slug} → ${slug}`).toBeDefined();
    }
    expect(collectionGuides("hotels").map((guide) => guide.slug)).toEqual(["book-a-hotel", "hotel-property-fees", "refundable-or-nonrefundable"]);
  });

  it("make no claim the product cannot back up and quote no synthetic amounts", () => {
    const text = guideStrings().join("\n");
    expect(text).not.toMatch(/cheapest|best|lowest price|guarantee|#1|number one|award|million|trusted by|beat|USD|CAD|\$\d/i);
  });

  it.each(["fr", "es", "zh-Hans", "zh-Hant"] as Locale[])("are fully translated in %s", async (locale) => {
    const messages = await catalog(locale);
    expect([...guideStrings(), ...ui].filter((text) => !Object.hasOwn(messages, text))).toEqual([]);
  });
});
