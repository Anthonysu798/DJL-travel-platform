import { NextResponse, type NextRequest } from "next/server";
import { languages, localeCookie } from "../../../packages/i18n/translate";

// Language URLs (src/lib/seo.ts): ?lang=<code> selects the language for that request, so each language
// has its own crawlable URL for hreflang. The choice is passed to the server render in a request header,
// and saved in the language cookie so links followed from the page stay in the same language.
// Any x-djl-locale header sent by the client is dropped; only the query can set it.
const localeHeader = "x-djl-locale";

export function proxy(request: NextRequest) {
  const headers = new Headers(request.headers);
  headers.delete(localeHeader);
  const lang = request.nextUrl.searchParams.get("lang");
  const valid = lang !== null && Object.hasOwn(languages, lang);
  if (valid) headers.set(localeHeader, lang);
  const response = NextResponse.next({ request: { headers } });
  if (valid && request.cookies.get(localeCookie)?.value !== lang) {
    response.cookies.set(localeCookie, lang, {
      path: "/",
      maxAge: 31536000,
      sameSite: "lax",
      secure: request.nextUrl.protocol === "https:",
    });
  }
  return response;
}

export const config = {
  // Pages only: never the API proxy, media, Next assets or files with an extension.
  matcher: ["/((?!backend/|media/|_next/|healthz|.*\\.[a-z0-9]+$).*)"],
};
