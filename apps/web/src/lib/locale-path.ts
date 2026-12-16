import { languages, type Locale } from "../../../../packages/i18n/translate";

// Language folders: every public page has one URL per language, for hreflang and the sitemap.
// English, the source locale, is the bare path (/hotels); the others live in a folder (/fr/hotels).
// src/proxy.ts serves a folder URL by rewriting it to the bare route with the language attached,
// so the app's routes stay unprefixed. Dependency-free so client components can use it.

export const localeFolders: Record<Locale, string> = {
  en: "",
  fr: "fr",
  es: "es",
  "zh-Hans": "zh-hans",
  "zh-Hant": "zh-hant",
};

const byFolder = new Map(
  (Object.keys(languages) as Locale[]).filter((locale) => localeFolders[locale]).map((locale) => [localeFolders[locale], locale]),
);
const folderPattern = /^\/([a-z]{2}(?:-[a-z]{4})?)(?=\/|$)/i;

/** Splits a pathname into its language folder (if any) and the route path below it. */
export function splitLocalePath(pathname: string): { locale?: Locale; folder?: string; path: string } {
  const match = folderPattern.exec(pathname);
  const locale = match ? byFolder.get(match[1].toLowerCase()) : undefined;
  if (!match || !locale) return { path: pathname };
  return { locale, folder: match[1], path: pathname.slice(match[0].length) || "/" };
}

/** A route path in one language: /hotels, /fr/hotels, /fr for the home page. */
export function localizePath(path: string, locale: Locale): string {
  const folder = localeFolders[locale];
  if (!folder) return path;
  return path === "/" ? `/${folder}` : `/${folder}${path}`;
}
