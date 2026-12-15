"use client";
import { usePathname } from "next/navigation";
import { useEffect, createContext, useContext, useMemo, type ReactNode } from "react";
import {
  createCopy,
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
export function Message({ value }: { value: string }) {
  const tx = useCopy();
  return tx(value);
}
