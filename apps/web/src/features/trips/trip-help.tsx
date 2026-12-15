import Link from "next/link";
import { useCopy } from "#copy";
import { ArrowUpRight } from "@/components/icons";
import { BookingQuestions } from "./booking-help";

export function TripHelp() {
  const tx = useCopy();
  return (
    <section className="trip-help">
      <div className="journal-assistance">
        <div>
          <h2>{tx("Help with a booking")}</h2>
          <Link href="/support" className="voyage-text">
            {tx("Travel support")} <ArrowUpRight size={16} aria-hidden />
          </Link>
        </div>
        <img src="/images/journal/help.webp" width={576} height={384} alt="" />
      </div>
      <BookingQuestions />
    </section>
  );
}
