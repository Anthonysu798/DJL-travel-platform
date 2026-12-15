import { useCopy } from "#copy";
import type { Metadata } from "next";
import Link from "next/link";
import { ArrowRight } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { BookingQuestions } from "@/features/trips/booking-help";

export const metadata: Metadata = {
  title: "Support",
  description: "Help with receipts, pending payments, cancellation fees, refunds, check-in and rental returns.",
};

export default function SupportPage() {
  const tx=useCopy();
  return <div className="wrap page">
    <div className="title-block">
      <h1 className="page-title">{tx("Travel support")}</h1>
      <p className="lead">{tx("Help with an existing booking starts from the trip itself.")}</p>
    </div>
    <section aria-label={tx("Help topics")}>
      <BookingQuestions />
      <Button asChild variant="accent" className="mt-6">
        <Link href="/trips">{tx("Open my trips")} <ArrowRight data-icon="inline-end" aria-hidden /></Link>
      </Button>
    </section>
  </div>;
}
