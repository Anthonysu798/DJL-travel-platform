import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { requestCopy } from "@/i18n/server";
import { ArrowRight } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { JsonLd } from "@/components/json-ld";
import { Trail } from "@/components/trail";
import { guideBySlug, guidesTitle, guidesUpdated, relatedGuides } from "@/features/guide/guides";
import { guideArticleLd } from "@/features/guide/guide-ld";
import { productForRoute } from "@/lib/products";
import { breadcrumbLd, pageMetadata } from "@/lib/seo";
import "@/features/guide/guide.css";

type Props = { params: Promise<{ slug: string }> };

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const guide = guideBySlug((await params).slug);
  if (!guide) return { title: "Page not found", robots: { index: false } };
  const { tx, locale } = await requestCopy();
  return pageMetadata({ path: `/guides/${guide.slug}`, title: tx(guide.title), description: tx(guide.description), locale });
}

// One traveler question per page, answered in the first paragraph, then the follow-up questions as H2s.
export default async function GuidePage({ params }: Props) {
  const guide = guideBySlug((await params).slug);
  if (!guide) notFound();
  const { tx, locale } = await requestCopy();
  const path = `/guides/${guide.slug}`;
  const product = guide.product ? productForRoute(guide.product) : undefined;
  const updated = new Intl.DateTimeFormat(locale, { dateStyle: "long", timeZone: "UTC" }).format(new Date(guidesUpdated));
  const related = relatedGuides(guide);
  return <article className="wrap page legal-page">
    <JsonLd data={[
      breadcrumbLd([{ name: tx("Home"), path: "/" }, { name: tx(guidesTitle), path: "/guides" }, { name: tx(guide.title), path }], locale),
      guideArticleLd({ path, headline: tx(guide.title), description: tx(guide.summary), locale }),
    ]} />
    <Trail items={[{ label: "Home", href: "/" }, { label: guidesTitle, href: "/guides" }, { label: guide.title }]} />
    <header className="title-block">
      <h1 className="page-title">{tx(guide.title)}</h1>
      <p className="lead">{tx(guide.summary)}</p>
      <p className="caption guide-updated"><time dateTime={guidesUpdated}>{tx.msg("Updated {0}", updated)}</time></p>
    </header>
    <div className="legal-body">
      {guide.sections.map((section, index) => <section key={section.question} id={`q${index + 1}`} aria-labelledby={`q${index + 1}-heading`}>
        <h2 id={`q${index + 1}-heading`}>{tx(section.question)}</h2>
        {section.paragraphs?.map((text) => <p key={text}>{tx(text)}</p>)}
        {section.steps && <ol className="guide-steps">{section.steps.map((step) => <li key={step}>{tx(step)}</li>)}</ol>}
        {section.bullets && <ul className="guide-bullets">{section.bullets.map((item) => <li key={item}>{tx(item)}</li>)}</ul>}
      </section>)}
    </div>
    <div className="guide-actions">
      {product?.enabled && <Button asChild variant="accent">
        <Link href={`/${product.route}`}>{tx(product.copy.searchAction)} <ArrowRight data-icon="inline-end" aria-hidden /></Link>
      </Button>}
      <Button asChild variant="outline"><Link href="/how-to-book">{tx("How to book with DJL Travel")}</Link></Button>
    </div>
    {related.length > 0 && <nav className="guide-related" aria-labelledby="related-heading">
      <h2 id="related-heading">{tx("Related guides")}</h2>
      <ul className="guide-list">
        {related.map((item) => <li key={item.slug}><Link href={`/guides/${item.slug}`}><strong>{tx(item.title)}</strong><span>{tx(item.description)}</span></Link></li>)}
      </ul>
    </nav>}
  </article>;
}
