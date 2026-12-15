import {operations} from "./operations";
import { cache, use } from "react";
import { cookies, headers } from "next/headers";
import { resolveLocale, localeCookie, catalog, createCopy } from "../../../../packages/i18n/translate";
export const requestCopy = cache(async () => {
  const locale =
    process.env.NODE_ENV === "test"
      ? "en"
      : resolveLocale((await cookies()).get(localeCookie)?.value, (await headers()).get("accept-language") ?? "");
  const messages = {...await catalog(locale), ...operations(locale)};
  return { locale, messages, tx: createCopy(locale, messages) };
});
export function useCopy() {
  return use(requestCopy()).tx;
}
