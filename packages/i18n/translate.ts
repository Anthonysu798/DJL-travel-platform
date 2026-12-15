export const languages = {
  en: "English",
  "zh-Hans": "简体中文",
  "zh-Hant": "繁體中文",
  fr: "Français",
  es: "Español",
} as const;
export type Locale = keyof typeof languages;
export type Messages = Record<string, string>;
export const localeCookie = "djl_language";
export function resolveLocale(saved?: string, accept = ""): Locale {
  if (saved && Object.hasOwn(languages, saved)) return saved as Locale;
  const options = accept
    .split(",")
    .map((part) => {
      const [tag, q] = part.trim().toLowerCase().split(";q=");
      return { tag, weight: q === undefined ? 1 : Number(q) };
    })
    .filter((o) => o.weight > 0)
    .sort((a, b) => b.weight - a.weight);
  for (const { tag } of options) {
    const code = tag.split("-")[0];
    if (code === "zh") return /-(tw|hk|mo|hant)\b/.test(tag) ? "zh-Hant" : "zh-Hans";
    if (code === "fr" || code === "es" || code === "en") return code;
  }
  return "en";
}
export async function catalog(locale: Locale): Promise<Messages> {
  switch (locale) {
    case "fr":
      return (await import("./messages/fr.json")).default;
    case "es":
      return (await import("./messages/es.json")).default;
    case "zh-Hans":
      return (await import("./messages/zh-Hans.json")).default;
    case "zh-Hant":
      return (await import("./messages/zh-Hant.json")).default;
    default:
      return {};
  }
}
const months = "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split(" ");
const datePattern =
  /\b(?:(Mon|Tue|Wed|Thu|Fri|Sat|Sun), )?(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) (\d{1,2})(?:, (20\d\d))?\b/g;
// Only reformat canonical amounts. A localized decimal comma or a partial
// match inside a grouped figure must never be treated as thousands.
const pricePattern = /\b(USD|CAD|EUR|GBP|JPY|CNY|HKD|AUD|MXN|CHF|NZD|KRW|SGD)\s+((?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d{2})?)\b(?![,.]\d|\s\d{3}\b)/g;
const keyOf = (value: string) => value.trim().replace(/\s+/g, " ");
export function createCopy(locale: Locale, messages: Messages) {
  const lookup = (key: string) => (Object.hasOwn(messages, key) ? messages[key] : undefined);
  const day = new Intl.DateTimeFormat(locale, { month: "short", day: "numeric", timeZone: "UTC" });
  const human = new Intl.DateTimeFormat(locale, {
    weekday: "short",
    year: "numeric",
    month: "short",
    day: "numeric",
    timeZone: "UTC",
  });
  const date = new Intl.DateTimeFormat(locale, {
    year: "numeric",
    month: "short",
    day: "numeric",
    timeZone: "UTC",
  });
  const formats = new Map<string, Intl.NumberFormat>();
  function format(value: string) {
    return value
      .replace(/\(([A-Za-zÀ-ÿ -]+) time\)/g, (_, place) =>
        "(" + (place==="local"?lookup("local time") :msg("{0} time",place)) + ")")
      .replace(pricePattern, (src, code, num) => {
        const amount = Number(num.replaceAll(",", ""));
        if (!Number.isFinite(amount)) return src;
        if (!formats.has(code))
          formats.set(
            code,
            new Intl.NumberFormat(locale, { style: "currency", currency: code, currencyDisplay: "code" }),
          );
        return formats.get(code)!.format(amount);
      })
      .replace(datePattern, (_, w, m, d, y) =>
        (y ? (w ? human : date) : day).format(Date.UTC(Number(y || 2024), months.indexOf(m), +d, 12)),
      )
      .replace(/\b(\d+)h (\d+)m\b/g, (_, h, m) =>
        locale.startsWith("zh")
          ? h + (locale === "zh-Hant" ? "小時" : "小时") + m + (locale === "zh-Hant" ? "分鐘" : "分钟")
          : h + " h " + m + " min",
      );
  }
  function phrase(text: string): string {
    if (locale === "en" || !text.trim()) return text;
    const key = keyOf(text);
    const exact = lookup(key);
    if (exact)
      return text.slice(0, text.length - text.trimStart().length) + exact + text.slice(text.trimEnd().length);
    if (key.endsWith(" per night")) return msg("{0} per night", key.slice(0, -10));
    // Match complete terms, including hotel policies with a cancellation
    // fee and a separate charge due at the property.
    const prices: string[] = [];
    const priced = key.replace(pricePattern, amount => "{" + (prices.push(amount) - 1) + "}");
    if (prices.length && key !== prices[0] && lookup(priced)) {
      return msg(priced, ...prices);
    }
    // Routes are assembled from canonical airport names. Localize only the display name.
    if (key.startsWith("Stays in ")) return msg("Stays in {0}", key.slice(9));
    if (key.startsWith("Cars at ")) return msg("Cars at {0}", key.slice(8));
    if (key.startsWith("Cars in ")) return msg("Cars in {0}", key.slice(8));
    if (key.startsWith("Return in ")) return msg("Return in {0}", key.slice(10));
    const rental = /^One-way cars from (.+?) to (.+)$/.exec(key);
    if (rental) return msg("One-way cars from {0} to {1}", rental[1], rental[2]);
    const route = /^(Flights from )?([^,<>]+?) to ([^,<>]+)$/.exec(key);
    if (route && (route[1] || [route[2], route[3]].every((city) => lookup(city) || /^[A-Z]{3}$/.test(city)))) {
      return msg(route[1] ? "Flights from {0} to {1}" : "{0} to {1}", route[2], route[3]);
    }
    let translated: string;
    const numbers: string[] = [];
    const pattern = key.replace(/\b\d+\b/g, (n) => "{" + (numbers.push(n) - 1) + "}");
    const template = lookup(pattern);
    if (template) translated = template.replace(/\{(\d+)\}/g, (_, n) => numbers[n]);
    else
      translated = format(text.trim())
        .split(/( · | → | — | \| |, )/)
        .map((part) => lookup(part) ?? part)
        .join("");
    return text.slice(0, text.length - text.trimStart().length) + translated + text.slice(text.trimEnd().length);
  }
  function tx<T>(value: T): T extends string ? string : T;
  function tx(value: unknown) {
    return typeof value === "string" ? phrase(value) : value;
  }
  function msg(key: string, ...args: (string | number)[]) {
    return (lookup(key) ?? key).replace(/\{(\d+)\}/g, (_, n) =>
      args[n] === undefined ? "{" + n + "}" : phrase(String(args[n])),
    );
  }
  return Object.assign(tx, { locale, msg });
}
export type Copy = ReturnType<typeof createCopy>;
