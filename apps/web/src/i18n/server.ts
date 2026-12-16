import { cache, use } from "react";
import { cookies, headers } from "next/headers";
import { resolveLocale, localeCookie, catalog, createCopy } from "../../../../packages/i18n/translate";
// A language URL (?lang=, applied by src/proxy.ts as x-djl-locale) wins over the cookie and Accept-Language.
export const requestCopy = cache(async () => {
  const locale =
    process.env.NODE_ENV === "test"
      ? "en"
      : await (async () => {
          const head = await headers();
          return resolveLocale(
            head.get("x-djl-locale") ?? (await cookies()).get(localeCookie)?.value,
            head.get("accept-language") ?? "",
          );
        })();
  const messages = await catalog(locale);
  return { locale, messages, tx: createCopy(locale, messages) };
});
export function useCopy() {
  return use(requestCopy()).tx;
}
