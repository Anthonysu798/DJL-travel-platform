import {CopyProvider} from "@/i18n/client";
import {requestCopy} from "@/i18n/server";
import type { Metadata, Viewport } from "next";
import localFont from "next/font/local";
import tokens from "../../../../packages/design-tokens/traveler-colors.json";
import "./globals.css";
import { historyGuard } from "@/features/workspace/history-guard";
import { StaffSessionCover } from "@/features/workspace/session-controls";

// The same Geist files as the traveler site (apps/web/src/app/layout.tsx).
const geist = localFont({
  src: [
    { path: "../../../../packages/design-tokens/fonts/geist/geist-latin.woff2", weight: "100 900", style: "normal" },
    { path: "../../../../packages/design-tokens/fonts/geist/geist-latin-ext.woff2", weight: "100 900", style: "normal" },
  ],
  variable: "--font-interface", display: "swap", fallback: ["ui-sans-serif", "system-ui", "sans-serif"],
});

export const viewport: Viewport = { themeColor: tokens.paper };

export const metadata: Metadata = {
  title: { default: "DJL Travel Staff", template: "%s | DJL Travel Staff" },
  robots: { index: false, follow: false },
};

export default async function Layout({ children }: { children: React.ReactNode }) {
  const {locale,messages,tx}=await requestCopy();
  return <html lang={locale} className={geist.variable} suppressHydrationWarning><head><script dangerouslySetInnerHTML={{__html:historyGuard}} /></head><body><CopyProvider locale={locale} messages={messages}>
    <StaffSessionCover />
    <a href="#staff-main" className="skip">{tx("Skip to workspace")}</a>
    {children}
  </CopyProvider></body></html>;
}
