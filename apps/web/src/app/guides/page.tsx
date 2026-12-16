import type { Metadata } from "next";
import Link from "next/link";
import { requestCopy } from "@/i18n/server";
import { JsonLd } from "@/components/json-ld";
import { Trail } from "@/components/trail";
import { guides, guidesDescription, guidesLead, guidesTitle } from "@/features/guide/guides";
import { breadcrumbLd, localizedUrl, pageMetadata } from "@/lib/seo";
import "@/features/guide/guide.css";

export async function generateMetadata(): Promise<Metadata> {
  const { tx, locale } = await requestCopy();
  return pageMetadata({ path: "/guides", title: tx(guidesTitle), description: tx(guidesDescription), locale });
}

export default async function GuidesPage() {
  const { tx, locale } = await requestCopy();
  const list = guides();
  return <div className="wrap page legal-page">
    <JsonLd data={[
      breadcrumbLd([{ name: tx("Home"), path: "/" }, { name: tx(guidesTitle), path: "/guides" }], locale),
      {
        "@context": "https://schema.org",
        "@type": "ItemList",
        name: tx(guidesTitle),
        itemListElement: list.map((guide, index) => ({
          "@type": "ListItem", position: index + 1, name: tx(guide.title), url: localizedUrl(`/guides/${guide.slug}`, locale),
        })),
      },
    ]} />
    <Trail items={[{ label: "Home", href: "/" }, { label: guidesTitle }]} />
    <div className="title-block">
      <h1 className="page-title">{tx(guidesTitle)}</h1>
      <p className="lead">{tx(guidesLead)}</p>
    </div>
    <ul className="guide-list">
      <li><Link href="/how-to-book"><strong>{tx("How to book with DJL Travel")}</strong><span>{tx("How booking works on DJL Travel, step by step: what the total includes, when you pay, and how cancellation and refunds work.")}</span></Link></li>
      {list.map((guide) => <li key={guide.slug}><Link href={`/guides/${guide.slug}`}><strong>{tx(guide.title)}</strong><span>{tx(guide.description)}</span></Link></li>)}
    </ul>
  </div>;
}
