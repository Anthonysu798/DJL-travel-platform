import { useCopy } from "#copy";
import type { Metadata } from "next";
import Link from "next/link";
import { ArrowRight } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { BookingQuestions } from "@/features/trips/booking-help";
import { JsonLd } from "@/components/json-ld";
import { requestCopy } from "@/i18n/server";
import { faqLd, pageMetadata } from "@/lib/seo";
import topics from "../../../../../packages/i18n/booking-help.json";

export async function generateMetadata(): Promise<Metadata> {
  const { tx, locale } = await requestCopy();
  return pageMetadata({
    path: "/support",
    title: tx("Travel support"),
    description: tx("Help with receipts, pending payments, cancellation fees, refunds, check-in and rental returns."),
    locale,
  });
}

/** The help topics as FAQ structured data, in the same words and order as the page shows them. */
async function SupportFaq() {
  const { tx, locale } = await requestCopy();
  return <JsonLd data={faqLd(Object.values(topics).map((topic) => ({ question: tx(topic.title), answer: tx(topic.body) })), locale)} />;
}

export default function SupportPage() {
  const tx=useCopy();
  return <div className="wrap page">
    <SupportFaq />
    <div className="title-block">
      <h1 className="page-title">{tx("Travel support")}</h1>
      <p className="lead">{tx("Help with an existing booking starts from the trip itself.")}</p>
    </div>
    <section aria-label={tx("Help topics")}>
      <BookingQuestions />
      <div className="mt-6 flex flex-wrap gap-2.5">
        <Button asChild variant="accent">
          <Link href="/trips">{tx("Open my trips")} <ArrowRight data-icon="inline-end" aria-hidden /></Link>
        </Button>
        <Button asChild variant="outline"><Link href="/how-to-book">{tx("How to book with DJL Travel")}</Link></Button>
        <Button asChild variant="outline"><Link href="/guides">{tx("All travel guides")}</Link></Button>
      </div>
    </section>
  </div>;
}
