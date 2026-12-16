import Link from "next/link";
import { requestCopy } from "@/i18n/server";
import { collectionGuides } from "./guides";
import "./guide.css";

/** Plain answers under a collection's results, linking to the full guides. Shown on the bare collection only. */
export async function GuideLinks({ route }: { route: "hotels" | "flights" | "cars" }) {
  const { tx } = await requestCopy();
  const items = collectionGuides(route);
  if (!items.length) return null;
  return <section className="wrap home-section guide-related" aria-labelledby="guides-heading">
    <h2 id="guides-heading">{tx("Good to know before you book")}</h2>
    <ul className="guide-list">
      {items.map((guide) => <li key={guide.slug}><Link href={`/guides/${guide.slug}`}><strong>{tx(guide.title)}</strong><span>{tx(guide.summary)}</span></Link></li>)}
    </ul>
    <p className="mt-4"><Link className="underline underline-offset-4" href="/guides">{tx("All travel guides")}</Link></p>
  </section>;
}
