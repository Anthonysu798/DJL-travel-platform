"use client";
import { usePathname } from "next/navigation";
import { useEffect, createContext, useContext, useMemo, type ReactNode } from "react";
import {
  createCopy,
  languages,
  localeCookie,
  type Locale,
  type Messages,
} from "../../../../packages/i18n/translate";
const Context = createContext(createCopy("en", {}));
export function CopyProvider({
  locale,
  messages,
  children,
}: {
  locale: Locale;
  messages: Messages;
  children: ReactNode;
}) {
  const copy = useMemo(() => createCopy(locale, messages), [locale, messages]);
  const path = usePathname();
  useEffect(() => {
    if (locale === "en") return;
    function update() {
      const title = document.title;
      const next = title
        .split(" | ")
        .map((part) => copy(part))
        .join(" | ");
      if (title !== next) document.title = next;
    }
    update();
    const observer = new MutationObserver(update);
    observer.observe(document.head, { subtree: true, childList: true, characterData: true });
    return () => observer.disconnect();
  }, [path, locale, copy]);
  return <Context.Provider value={copy}>{children}</Context.Provider>;
}
export function useCopy() {
  return useContext(Context);
}
export function LanguagePicker() {
  const tx = useCopy();
  return (
    <label className="language-picker">
      <svg
        aria-hidden
        width="19"
        height="19"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth="1.65"
      >
        <circle cx="12" cy="12" r="9.5" />
        <ellipse cx="12" cy="12" rx="4" ry="9.5" />
        <path d="M3 12h18" />
      </svg>
      <span aria-hidden>
        {tx.locale === "zh-Hans" ? "简" : tx.locale === "zh-Hant" ? "繁" : tx.locale.toUpperCase()}
      </span>
      <select
        aria-label={tx("Language")}
        value={tx.locale}
        onChange={(event) => {
          const lang = event.target.value;
          if (!Object.hasOwn(languages, lang)) return;
          document.cookie =
            localeCookie +
            "=" +
            lang +
            "; Path=/; Max-Age=31536000; SameSite=Lax" +
            (location.protocol === "https:" ? "; Secure" : "");
          window.location.reload();
        }}
      >
        {Object.entries(languages).map(([code, name]) => (
          <option key={code} value={code} lang={code}>
            {name}
          </option>
        ))}
      </select>
    </label>
  );
}
export function Message({ value }: { value: string }) {
  const tx = useCopy();
  return tx(value);
}
