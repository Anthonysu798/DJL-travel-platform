import type { Metadata } from "next";
import Link from "next/link";
import { requestCopy } from "@/i18n/server";
import { ArrowRight } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { JsonLd } from "@/components/json-ld";
import { Trail } from "@/components/trail";
import { demoNotice, guideDescription, guideSections, guideTitle } from "@/features/guide/content";
import { enabledProducts } from "@/lib/products";
import { breadcrumbLd, faqLd, pageMetadata } from "@/lib/seo";
import { guideBySlug } from "@/features/guide/guides";
import "@/features/guide/guide.css";

// The full guide behind each overview answer.
const guideFor: Record<string, string> = {
  hotels: "book-a-hotel", flights: "book-a-flight", cars: "rent-a-car", total: "total-price", cancellation: "cancellation-and-refunds",
};
const guideTitleFor = (slug: string) => guideBySlug(slug)?.title ?? "";

export async function generateMetadata(): Promise<Metadata> {
  const { tx, locale } = await requestCopy();
  return pageMetadata({ path: "/how-to-book", title: tx(guideTitle), description: tx(guideDescription), locale });
}

// A public, plain-language answer to "how do I book?": the steps, what the total includes, and cancellation.
// Search engines and AI assistants quote this page, so every sentence must stay true for the current build.
export default async function HowToBookPage() {
  const { tx, locale } = await requestCopy();
  const sections = guideSections();
  const faq = sections.map((section) => ({
    question: tx(section.question),
    answer: [...section.answer, ...(section.steps ?? [])].map((text) => tx(text)).join(" "),
  }));
  return <div className="wrap page legal-page">
    <JsonLd data={[
      breadcrumbLd([{ name: tx("Home"), path: "/" }, { name: tx(guideTitle), path: "/how-to-book" }], locale),
      faqLd(faq, locale),
    ]} />
    <Trail items={[{ label: "Home", href: "/" }, { label: guideTitle }]} />
    <div className="title-block">
      <h1 className="page-title">{tx(guideTitle)}</h1>
      <p className="lead">{tx(guideDescription)}</p>
      {demoNotice && <p className="caption">{tx(demoNotice)}</p>}
    </div>
    <nav aria-label={tx("On this page")} className="legal-toc">
      <ol>{sections.map((section) => <li key={section.id}><a href={`#${section.id}`}>{tx(section.question)}</a></li>)}</ol>
    </nav>
    <div className="legal-body">
      {sections.map((section) => <section key={section.id} id={section.id} aria-labelledby={`${section.id}-heading`}>
        <h2 id={`${section.id}-heading`}>{tx(section.question)}</h2>
        {section.answer.map((text) => <p key={text}>{tx(text)}</p>)}
        {section.steps && <ol className="guide-steps">{section.steps.map((step) => <li key={step}>{tx(step)}</li>)}</ol>}
        {guideFor[section.id] && <p><Link href={`/guides/${guideFor[section.id]}`}>{tx(guideTitleFor(guideFor[section.id]))}</Link></p>}
        {section.id === "help" && <p><Link href="/support">{tx("Travel support")}</Link> · <Link href="/guides">{tx("All travel guides")}</Link></p>}
      </section>)}
    </div>
    <div className="guide-actions">
      {enabledProducts().map((product, index) => <Button key={product.route} asChild variant={index === 0 ? "accent" : "outline"}>
        <Link href={`/${product.route}`}>{tx(product.copy.searchAction)} <ArrowRight data-icon="inline-end" aria-hidden /></Link>
      </Button>)}
    </div>
  </div>;
}
