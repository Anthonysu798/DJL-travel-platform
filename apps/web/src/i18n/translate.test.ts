import { describe, it, expect } from "vitest";
import { catalog, createCopy, resolveLocale, languages, type Locale } from "../../../../packages/i18n/translate";

describe("traveler and staff catalogs", () => {
  it.each(["fr", "es", "zh-Hans", "zh-Hant"] as const)("localizes rental locations without changing codes in %s", async locale => {
    const tx = createCopy(locale, await catalog(locale));
    expect(tx("Cars at Toronto Pearson Airport")).toEqual(tx.msg("Cars at {0}", "Toronto Pearson Airport"));
    expect(tx("One-way cars from YYZ to YUL")).toEqual(tx.msg("One-way cars from {0} to {1}", "YYZ", "YUL"));
    expect(tx("One-way cars from YYZ to YUL")).not.toMatch(/One-way cars/);
    expect(tx("Return in Canada")).toEqual(tx.msg("Return in {0}", "Canada"));
    expect(tx("Drop-off location")).not.toMatch(/弃机|棄機|décrochage/);
    expect(tx("Drop-off time")).not.toMatch(/弃机|棄機|décrochage/);
  });
  it("respects the saved language, weights and script variants", () => {
    expect(resolveLocale("fr", "es")).toBe("fr");
    expect(resolveLocale(undefined, "es;q=0.5,zh-TW;q=0.9")).toBe("zh-Hant");
    expect(resolveLocale("bogus", "ko,zh-CN")).toBe("zh-Hans");
    expect(resolveLocale(undefined, "ar,en;q=0.7")).toBe("en");
  });
  it("preserves every placeholder and offers matching catalogs", async () => {
    const reference = await catalog("fr");
    const slots = (s: string) => (s.match(/\{\d+\}/g) ?? []).sort();
    for (const code of Object.keys(languages) as Locale[]) {
      if (code === "en") continue;
      const messages = await catalog(code);
      expect(Object.keys(messages).sort()).toEqual(Object.keys(reference).sort());
      const issues = Object.keys(messages).filter(
        (key) => !messages[key].trim() || slots(messages[key]).join() !== slots(key).join(),
      );
      expect(issues).toEqual([]);
    }
  });
  it("keeps route identifiers and currency intact", async () => {
    const tx = createCopy("zh-Hans", await catalog("zh-Hans"));
    expect(tx("Where to next?")).toBe("下一站，去哪儿？");
    expect(tx("Nonrefundable once booked.")).toContain("不可退款");
    expect(tx("Refundable before departure less a USD 20.00 airline fee.")).toMatch(/可退款.*USD\s20.00/);
    expect(tx("Nonstop")).toBe("直飞");
    expect(tx("YYZ")).toBe("YYZ");
    expect(tx("Flights from YYZ to YVR")).toBe("从YYZ飞往YVR的航班");
    expect(tx("20 flights")).toBe("20 个航班");
    expect(tx("Jan 17, 2027")).toContain("2027年1月17日");
    expect(tx("USD 141.26")).toContain("141.26");
    const fr = createCopy("fr", await catalog("fr"));
    expect(fr("USD 141.26")).toMatch(/141,26\sUSD/);
    expect(fr("USD 141.26 · CAD 24.02")).toMatch(/141,26\sUSD · 24,02\sCAD/);
  });
});

describe("localized transaction amounts", () => {
  it.each(["fr", "es", "zh-Hans", "zh-Hant"] as const)("keeps each amount distinct and localizes the full terms in %s", async locale => {
    const tx = createCopy(locale, await catalog(locale));
    const policy = "Cancel before the deadline for a refund less a USD 75.00 fee.";
    for (const terms of [
      policy,
      policy + " Pay USD 21.50 separately at the property.",
      "This rate is nonrefundable. Pay USD 21.50 separately at the property.",
      "Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs USD 75.00. The deposit is held at the counter and is not charged online.",
    ]) {
      const display = tx(terms);
      expect(display).not.toMatch(/deadline|separately|property|nonrefundable|before pick-up|deposit is held/);
      for (const amount of ["USD 75.00", "USD 21.50"]) {
        expect(display.split(tx(amount)).length).toEqual(terms.includes(amount) ? 2 : 1);
      }
      expect(tx(display)).toBe(display);
    }
    for (const amount of ["USD 75.00", "CAD 1,234.56", "EUR 12,345.60", "JPY 121,001"]) {
      const display = tx("Pay " + amount);
      expect(tx(display)).toBe(display);
    }
  });
});
