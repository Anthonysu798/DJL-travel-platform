import { useCopy } from "#copy";
import type { Metadata } from "next";
import Link from "next/link";
import { ArrowRight, Compass } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { enabledProducts } from "@/lib/products";

// Next adds `robots: noindex` to every not-found response itself. `null` drops the layout's
// index tag so that noindex is the only robots tag on the page.
export const metadata: Metadata = { title: "Page not found", robots: null };

export default function NotFound() {
  const tx=useCopy();
  return <div className="wrap page">
    <div className="empty-state not-found">
      <span className="trip-icon"><Compass size={28} aria-hidden /></span>
      <p className="not-found-code" aria-hidden="true">404</p>
      <h1 className="page-title">{tx("This page took a different route")}</h1>
      <p>{tx("The link may be out of date, or the page has moved. Start a new search or open your trips.")}</p>
      <div className="not-found-actions">
        {enabledProducts().map(({ route, label, icon: Icon }) => <Button key={route} asChild variant="outline"><Link href={`/${route}`}><Icon data-icon="inline-start" aria-hidden /> {tx(label)}</Link></Button>)}
        <Button asChild variant="accent"><Link href="/">{tx("Back to home")} <ArrowRight data-icon="inline-end" aria-hidden /></Link></Button>
      </div>
    </div>
  </div>;
}
