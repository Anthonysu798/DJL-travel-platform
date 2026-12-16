"use client";

import { Check, ChevronDown, Globe } from "@/components/icons";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItemIndicator,
  DropdownMenuLabel,
  DropdownMenuRadioGroup,
  DropdownMenuRadioItem,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { languages, localeCookie } from "../../../../packages/i18n/translate";
import { useCopy } from "./client";
import { useReady } from "@/lib/use-ready";

export function LanguagePicker() {
  const tx = useCopy();
  const ready = useReady();
  const current = tx.locale;
  const label = tx("Language");
  const names = new Intl.DisplayNames([current], { type: "language" });

  function selectLanguage(code: string) {
    if (code === current || !Object.hasOwn(languages, code)) return;
    document.cookie =
      localeCookie +
      "=" +
      code +
      "; Path=/; Max-Age=31536000; SameSite=Lax" +
      (location.protocol === "https:" ? "; Secure" : "");
    // A language URL (?lang=) would override the new choice: drop it, otherwise reload in place.
    const url = new URL(window.location.href);
    if (url.searchParams.has("lang")) {
      url.searchParams.delete("lang");
      window.location.replace(url);
    } else window.location.reload();
  }

  return (
    <DropdownMenu modal={false}>
      <DropdownMenuTrigger
        className="language-picker"
        disabled={!ready}
        aria-label={label}
        aria-description={languages[current]}
      >
        <Globe size={19} aria-hidden />
        <span>{current === "zh-Hans" ? "简" : current === "zh-Hant" ? "繁" : current.toUpperCase()}</span>
        <ChevronDown className="language-caret" size={13} aria-hidden />
      </DropdownMenuTrigger>
      <DropdownMenuContent className="language-menu" sideOffset={9} collisionPadding={12} aria-label={label}>
        <DropdownMenuLabel className="language-heading">
          {label}
          <svg width="84" height="28" viewBox="0 0 84 28" aria-hidden fill="none">
            <path
              d="M2 22C23 22 46 3 34 4S28 37 66 10"
              stroke="currentColor"
              strokeWidth="1.4"
              strokeDasharray="3 4"
              strokeLinecap="round"
            />
            <path fill="currentColor" d="m62 7 20-5-10 19-1.6-8.6L78 5l-9.8 6.1z" />
          </svg>
        </DropdownMenuLabel>
        <DropdownMenuRadioGroup value={current} onValueChange={selectLanguage}>
          {Object.entries(languages).map(([code, name]) => (
            <DropdownMenuRadioItem key={code} value={code} className="language-choice" textValue={name}>
              <span lang={code}>{name}</span>
              {code !== current && <span className="language-translation">{names.of(code)}</span>}
              <DropdownMenuItemIndicator className="language-check">
                <Check size={15} weight="bold" aria-hidden />
              </DropdownMenuItemIndicator>
            </DropdownMenuRadioItem>
          ))}
        </DropdownMenuRadioGroup>
      </DropdownMenuContent>
    </DropdownMenu>
  );
}
