import { NextResponse, type NextRequest } from "next/server";
import { languages, localeCookie } from "../../../packages/i18n/translate";
import { localeFolders, localizePath, splitLocalePath } from "@/lib/locale-path";

// Language URLs (src/lib/locale-path.ts): /fr/hotels serves /hotels in French, so each language has its
// own crawlable URL for hreflang. The folder is rewritten away, the language is passed to the server
// render in a request header, and it is saved in the language cookie so links followed from the page
// stay in the same language. Next sends the rewritten request through the proxy a second time with the
// header already set, so a valid x-djl-locale is kept; anything else is dropped. A client sending the
// header itself can only choose a language, which the language cookie already lets it do.
// The earlier query form (?lang=fr) and folders in another case (/FR/) redirect to the folder URL.
const localeHeader = "x-djl-locale";

export function proxy(request: NextRequest) {
  const headers = new Headers(request.headers);
  const sent = headers.get(localeHeader);
  if (sent !== null && !Object.hasOwn(languages, sent)) headers.delete(localeHeader);
  const url = request.nextUrl;
  const { locale, folder, path } = splitLocalePath(url.pathname);

  const lang = url.searchParams.get("lang");
  if (lang !== null || (locale && folder !== localeFolders[locale])) {
    const target = url.clone();
    target.searchParams.delete("lang");
    const chosen = lang !== null && Object.hasOwn(languages, lang) ? (lang as keyof typeof languages) : locale;
    target.pathname = chosen ? localizePath(path, chosen) : path;
    return NextResponse.redirect(target, 308);
  }
  if (!locale) return NextResponse.next({ request: { headers } });

  headers.set(localeHeader, locale);
  const target = url.clone();
  target.pathname = path;
  const response = NextResponse.rewrite(target, { request: { headers } });
  if (request.cookies.get(localeCookie)?.value !== locale) {
    response.cookies.set(localeCookie, locale, {
      path: "/",
      maxAge: 31536000,
      sameSite: "lax",
      secure: url.protocol === "https:",
    });
  }
  return response;
}

export const config = {
  // Pages only: never the API proxy, media, Next assets or files with an extension.
  matcher: ["/((?!backend/|media/|_next/|healthz|.*\\.[a-z0-9]+$).*)"],
};
