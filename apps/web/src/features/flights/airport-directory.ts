import type { Copy } from "../../../../../packages/i18n/translate";

export type Airfield = {
  code: string;
  country: string;
  city: string;
  name: string;
  lat: number | null;
  lon: number | null;
};
export type Region = { country: string; label: string; total: number };
export type Choice = Airfield | Region;
const fold = (s: string) => s.toLowerCase().normalize("NFD").replace(/\p{M}/gu, "").trim();

export function directory(airports: Airfield[], tx: Copy) {
  const local = new Intl.DisplayNames(tx.locale, { type: "region" });
  const english = new Intl.DisplayNames("en", { type: "region" });
  const regions = new Map<string, Region>();
  // Duffel still reports the retired Netherlands Antilles code for Bonaire
  // and Sint Eustatius. Intl otherwise labels both airports as Curaçao.
  const indexed = airports.map((row) => {
    const airport = row.country === "AN" && (row.code === "BON" || row.code === "EUX")
      ? { ...row, country: "BQ" }
      : row;
    const { name, city, code, country } = airport;
    let region = regions.get(country);
    if (!region) {
      region = { country, label: local.of(country) || country, total: 0 };
      regions.set(country, region);
    }
    region.total++;
    return {
      airport,
      city: fold(city),
      code: fold(code),
      international: /international/i.test(name),
      secondary: /heliport|seaplane|air base|airfield|military|aerodrome/i.test(name),
      terms: fold([name, city, tx(city), code, region.label, english.of(country)].join(" ")),
    };
  });
  const countries = [...regions.values()].sort((a, b) => a.label.localeCompare(b.label, tx.locale));
  return {
    regions,
    search(query: string, selected: string, country?: string): Choice[] {
      const q = fold(query);
      if (!q && !country) {
        const match = indexed.find(({ airport }) => airport.code === selected.toUpperCase())?.airport;
        return match ? [match, ...countries] : countries;
      }
      const words = q.split(/\s+/);
      const matches = indexed.filter(
        (r) =>
          (!country || r.airport.country === country) &&
          (r.code.startsWith(q) || words.every((word) => r.terms.includes(word))),
      );
      const rank = (r: (typeof indexed)[number]) =>
        r.code === q
          ? 0
          : r.city === q
            ? 1
            : q && r.city.startsWith(q)
              ? 2
              : q && r.code.startsWith(q)
                ? 3
                : 4;
      const results = matches
        .sort(
          (a, b) =>
            rank(a) - rank(b) ||
            Number(a.secondary) - Number(b.secondary) ||
            Number(b.international) - Number(a.international) ||
            a.city.localeCompare(b.city),
        )
        .map((r) => r.airport);
      const groups =
        country || q.length < 2
          ? []
          : countries.filter(
              (r) =>
                fold(r.label).startsWith(q) ||
                fold(english.of(r.country) || "").startsWith(q) ||
                fold(r.country) === q,
            );
      return [...results.slice(0, 4), ...groups, ...results.slice(4)];
    },
  };
}
