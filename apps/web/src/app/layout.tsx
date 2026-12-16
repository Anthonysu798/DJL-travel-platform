import "@/features/home/platform.css";
import { CopyProvider } from "@/i18n/client";
import { requestCopy } from "@/i18n/server";
import type { Metadata, Viewport } from "next";
import localFont from "next/font/local";
import tokens from "../../../../packages/design-tokens/traveler-colors.json";
import Link from "next/link";
import { SiteHeader } from "@/components/site-header";
import { SignOutCover } from "@/components/sign-out-cover";
import { ArrowRight, ArrowUpRight } from "@/components/icons";
import { BrandMark } from "@/components/brand-mark";
import { FooterCta } from "@/components/footer-cta";
import { duffel, enabledProducts } from "@/lib/products";
import { sampleRentalHref } from "@/features/cars/sample";
import { siteOrigin } from "@/lib/site";
import "./globals.css";
import "./journey.css";
import "./navigation.css";
import "./voyage.css";

const geist = localFont({
  src: [
    {
      path: "../../../../packages/design-tokens/fonts/geist/geist-latin.woff2",
      weight: "100 900",
      style: "normal",
    },
    {
      path: "../../../../packages/design-tokens/fonts/geist/geist-latin-ext.woff2",
      weight: "100 900",
      style: "normal",
    },
  ],
  variable: "--font-interface",
  display: "swap",
  fallback: ["ui-sans-serif", "system-ui", "sans-serif"],
});

export const viewport: Viewport = { themeColor: tokens.paper };

export const metadata: Metadata = {
  metadataBase: new URL(siteOrigin()),
  title: { default: "DJL Travel", template: "%s | DJL Travel" },
  description: duffel
    ? "Search flights, compare fares and manage bookings with DJL Travel."
    : "Search hotels, flights and rental cars, see the final price before you pay, and manage your trips.",
  applicationName: "DJL Travel",
  openGraph: { type: "website", siteName: "DJL Travel", locale: "en_CA" },
  twitter: { card: "summary_large_image" },
  // Full snippets and large image previews: snippet limits also limit what AI Overviews can quote.
  robots: { index: true, follow: true, googleBot: { "max-snippet": -1, "max-image-preview": "large", "max-video-preview": -1 } },
};

export default async function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  const { locale, messages, tx } = await requestCopy();
  return (
    <html lang={locale} className={geist.variable}>
      <body id="page-top">
        <CopyProvider locale={locale} messages={messages}>
          <SignOutCover />
          <a
            href="#main"
            className="sr-only focus:not-sr-only focus:absolute focus:z-50 focus:bg-background focus:p-3"
          >
            {tx("Skip to content")}
          </a>
          {process.env.DJL_REQUIRE_PROFILE === "mock" && (
            <div role="note" className="internal-run">{tx("Internal test · Mock bookings · No charges")}</div>
          )}
          {process.env.DJL_REQUIRE_PROFILE === "sandbox" && (
            <div role="note" className="internal-run">{tx("Supplier sandbox · Test payments only")}</div>
          )}
          <SiteHeader />
          <main id="main">{children}</main>
          <footer className="foot">
            <div className="wrap foot-top">
              <div className="foot-intro">
                <Link href="/" className="wordmark" aria-label={tx("DJL Travel home")}>
                  <BrandMark />
                  <span className="wordmark-text">
                    <b>DJL</b> Travel
                  </span>
                </Link>
                <p className="foot-note">{tx("Travel planning from Canada to the world.")}</p>
                <FooterCta />
              </div>
              <nav aria-labelledby="foot-book" className="foot-col">
                <h2 id="foot-book">{tx("Book")}</h2>
                <ul>
                  {enabledProducts().map(({ route, label }) => (
                    <li key={route}>
                      <Link href={`/${route}`}>{tx(label)}</Link>
                    </li>
                  ))}
                  {duffel && (
                    <li>
                      <Link href="/cars">{tx("Car rates")}</Link>
                    </li>
                  )}
                  {!duffel && (
                    <>
                      <li>
                        <Link href={sampleRentalHref({ code: "YYZ" })}>{tx("Cars at Toronto Pearson")}</Link>
                      </li>
                      <li>
                        <Link href="/hotels?category=city">{tx("City stays")}</Link>
                      </li>
                      <li>
                        <Link href="/hotels?category=mountain">{tx("Mountain stays")}</Link>
                      </li>
                    </>
                  )}
                </ul>
              </nav>
              <nav aria-labelledby="foot-places" className="foot-col">
                <h2 id="foot-places">{tx(duffel ? "Popular routes" : "Cities")}</h2>
                {duffel ? (
                  <ul>
                    {[
                      ["YYZ", "YVR"],
                      ["YVR", "YYC"],
                      ["YYZ", "LHR"],
                    ].map(([from, to]) => (
                      <li key={to}>
                        <Link href={`/flights?origin=${from}&destination=${to}`}>
                          {from} <ArrowRight size={15} aria-hidden />
                          <span className="sr-only">{tx("to")}</span> {to}
                        </Link>
                      </li>
                    ))}
                  </ul>
                ) : (
                  <ul>
                    <li>
                      <Link href="/hotels?destination=Toronto">{tx("Toronto")}</Link>
                    </li>
                    <li>
                      <Link href="/hotels?destination=Vancouver">{tx("Vancouver")}</Link>
                    </li>
                    <li>
                      <Link href="/hotels?destination=Banff">{tx("Banff")}</Link>
                    </li>
                    <li>
                      <Link href="/hotels?destination=New+York">{tx("New York")}</Link>
                    </li>
                    <li>
                      <Link href="/hotels?destination=London">{tx("London")}</Link>
                    </li>
                  </ul>
                )}
              </nav>
              <nav aria-labelledby="foot-manage" className="foot-col">
                <h2 id="foot-manage">{tx("Manage")}</h2>
                <ul>
                  <li>
                    <Link href="/trips">{tx("My trips")}</Link>
                  </li>
                  <li>
                    <Link href="/account">{tx("Account")}</Link>
                    {process.env.NEXT_PUBLIC_DJL_PLATFORM==="1"&&<Link href="/saved">{tx("Saved destinations")} · {tx("Notifications")}</Link>}
                  </li>
                  <li>
                    <Link href="/how-to-book">{tx("How booking works")}</Link>
                  </li>
                  <li>
                    <Link href="/guides">{tx("Travel guides")}</Link>
                  </li>
                  <li>
                    <Link href="/support">{tx("Support")}</Link>
                  </li>
                </ul>
              </nav>
              <a className="foot-up" href="#page-top" aria-label={tx("Back to top")}>
                <ArrowUpRight size={21} aria-hidden />
              </a>
            </div>

            <div className="wrap foot-base">
              <span>© 2026 DJL Travel</span>
              <nav aria-label={tx("Legal")} className="foot-legal">
                <Link href="/terms">{tx("Terms of service")}</Link>
                <Link href="/privacy">{tx("Privacy notice")}</Link>
              </nav>
              {!duffel && (
                <span>
                  {tx("Local demonstration build. All inventory, prices and payments are synthetic.")}
                </span>
              )}
            </div>
          </footer>
        </CopyProvider>
      </body>
    </html>
  );
}
