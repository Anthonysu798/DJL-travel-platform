import { useCopy } from "#copy";
import type { ReactNode } from "react";
import { ShieldAlert } from "@/components/icons";

export type LegalSection = { id: string; title: string; body: ReactNode };

// Layout for the terms and privacy pages. Every page built on it carries the review banner until
// counsel supplies approved text; the banner is part of the page, not a dismissible notice.
export function LegalPage({ title, summary, sections }: { title: string; summary: string; sections: LegalSection[] }) {
  const tx=useCopy();
  return <div className="wrap page legal-page">
    <div className="title-block">
      <h1 className="page-title">{tx(title)}</h1>
      <p className="lead">{tx(summary)}</p>
    </div>
    <aside className="legal-draft" aria-labelledby="legal-draft-heading">
      <ShieldAlert size={20} aria-hidden />
      <div>
        <h2 id="legal-draft-heading">{tx("Placeholder text for counsel review")}</h2>
        <p>{tx("This page is a draft outline for DJL Travel's legal counsel. It is not in force, it is not legal advice, and it does not describe a final agreement. This build sells no real travel: all inventory, prices and payments are synthetic.")}</p>
      </div>
    </aside>
    <nav aria-label={tx("On this page")} className="legal-toc">
      <ol>{sections.map((section) => <li key={section.id}><a href={`#${section.id}`}>{tx(section.title)}</a></li>)}</ol>
    </nav>
    <div className="legal-body">
      {sections.map((section) => <section key={section.id} id={section.id} aria-labelledby={`${section.id}-heading`}>
        <h2 id={`${section.id}-heading`}>{tx(section.title)}</h2>
        {tx(section.body)}
      </section>)}
    </div>
  </div>;
}
