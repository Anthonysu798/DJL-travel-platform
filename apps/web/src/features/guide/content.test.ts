import { describe, expect, it } from "vitest";
import { catalog, type Locale } from "../../../../../packages/i18n/translate";
import { demoNotice, guideDescription, guideSections, guideSummary, guideTitle, homeHowTitle } from "./content";
import { llmsText } from "./llms";

const copy = () => [
  guideTitle, guideSummary, guideDescription, homeHowTitle,
  ...guideSections().flatMap((section) => [section.question, ...section.answer, ...(section.steps ?? [])]),
];

describe("booking guide", () => {
  it("answers each question first, in plain sentences, with an H2 phrased as a question", () => {
    const sections = guideSections();
    expect(sections.map((section) => section.id)).toEqual([
      "how-it-works", "hotels", "flights", "cars", "total", "cancellation", "account", "languages", "help",
    ]);
    for (const section of sections) {
      expect(section.question).toMatch(/\?$/);
      expect(section.answer[0].split(/\s+/).length).toBeLessThanOrEqual(60);
    }
  });

  it("makes no claim the product cannot back up", () => {
    const text = copy().join("\n");
    expect(text).not.toMatch(/cheapest|best|lowest price|guarantee|#1|number one|award|million|trusted by|beat/i);
  });

  it.each(["fr", "es", "zh-Hans", "zh-Hant"] as Locale[])("is fully translated in %s", async (locale) => {
    const messages = await catalog(locale);
    const missing = [...copy(), ...(demoNotice ? [demoNotice] : [])].filter((text) => !Object.hasOwn(messages, text));
    expect(missing).toEqual([]);
  });

  it("feeds llms.txt the same answers the page shows", () => {
    const text = llmsText("https://travel.example.test");
    for (const section of guideSections()) {
      expect(text).toContain(`### ${section.question}`);
      for (const answer of section.answer) expect(text).toContain(answer);
    }
    expect(text).toContain("- Français: https://travel.example.test/?lang=fr");
  });
});
