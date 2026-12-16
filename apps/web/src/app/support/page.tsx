import { requestCopy } from "@/i18n/server";
import type { Metadata } from "next";
import Link from "next/link";
import type { SupportCase } from "@contract";
import { ArrowRight } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { BookingQuestions } from "@/features/trips/booking-help";
import { SupportDesk } from "@/features/support/support-desk";
import type { BookingChoice } from "@/features/support/case-panel";
import { getSession, serverClient } from "@/lib/server-http";
import { text } from "@/lib/format";
import { queryValue, type SearchQuery } from "@/lib/search";
import "./support.css";

export const dynamic = "force-dynamic";
export const metadata: Metadata = {
  title: "Support",
  description: "Chat with the travel assistant, open a support case, or find help with receipts, cancellations and refunds.",
};

function profileName(alias: string) {
  const name = alias.replace("_", " ");
  return name.charAt(0).toUpperCase() + name.slice(1);
}

export default async function SupportPage({ searchParams }: { searchParams: Promise<SearchQuery> }) {
  const { tx, locale } = await requestCopy();
  const ask = queryValue(await searchParams, "ask").slice(0, 2000);
  const session = await getSession().catch(() => null);
  let cases: SupportCase[] = [];
  let bookings: BookingChoice[] = [];
  if (session) {
    const api = await serverClient();
    const [caseList, trips] = await Promise.allSettled([api.supportCases(), api.trips()]);
    if (caseList.status === "fulfilled") cases = caseList.value.items;
    if (trips.status === "fulfilled") {
      bookings = trips.value.items.map((trip) => {
        const from = text(trip.details, "origin"), to = text(trip.details, "destination");
        const start = text(trip.details, "startDate").slice(0, 10);
        const day = start ? new Intl.DateTimeFormat(locale, { month: "short", day: "numeric", timeZone: "UTC" }).format(new Date(start + "T00:00:00Z")) : "";
        const name = from && to ? `${from} → ${to} · ${trip.title}` : trip.title;
        return { id: trip.id, title: day ? `${name} · ${day}` : name };
      });
    }
  }
  return (
    <div className="wrap page sd-page">
      <div className="title-block sd-title">
        <h1 className="page-title">{tx("Travel support")}</h1>
        <p className="lead">{tx("Ask the assistant, follow your cases, or find a quick answer. Help with a booking starts from the trip itself.")}</p>
      </div>
      <SupportDesk
        signedIn={!!session}
        name={session ? profileName(session.alias) : ""}
        cases={cases}
        bookings={bookings}
        ask={ask || undefined}
      />
      <section aria-label={tx("Help topics")} className="sd-faq">
        <div className="sd-faq-head">
          <h2>{tx("Quick answers")}</h2>
          <p>{tx("The same guidance the assistant uses, one tap away.")}</p>
        </div>
        <BookingQuestions />
        <Button asChild variant="accent" className="mt-6">
          <Link href="/trips">{tx("Open my trips")} <ArrowRight data-icon="inline-end" aria-hidden /></Link>
        </Button>
      </section>
    </div>
  );
}
