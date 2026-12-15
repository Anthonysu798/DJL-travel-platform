import Link from "next/link";
import {
  ArrowRight,
  ArrowUpRight,
  ChevronDown,
  CreditCard,
  FileText,
  Headset,
  ShieldCheck,
} from "@/components/icons";
import { getSession } from "@/lib/server-http";
import { requestCopy } from "@/i18n/server";
import { responsiveImage } from "@/lib/images";
import { localWall, money } from "@/lib/format";
import type { PriceSample } from "./home-data";

const refundSteps = [
  {
    icon: FileText,
    title: "Check the cancellation terms",
    body: "Open your booking in My trips to see if you can cancel and what fees apply.",
  },
  {
    icon: ShieldCheck,
    title: "Review your refund",
    body: "For eligible bookings, review the refund amount before you confirm cancellation.",
  },
  {
    icon: CreditCard,
    title: "Follow the payment",
    body: "Check the status in My trips. Approved refunds go back to your original payment method.",
  },
];

export async function AfterBooking({ sample }: { sample?: PriceSample | null }) {
  const { tx } = await requestCopy();
  const session = await getSession().catch(() => null);
  return (
    <>
      <section className="wrap journey-care" aria-labelledby="features-heading">
        <div className="care-heading">
          <h2 id="features-heading">{tx("After you book")}</h2>
          <Link href="/support">
            <Headset size={18} aria-hidden />
            {tx("Help with a booking")}
            <ArrowUpRight size={16} aria-hidden />
          </Link>
        </div>
        <div className="care-pair">
          <article className="care-photo">
            <img
              {...responsiveImage("/images/home/business-lounge.webp", "(max-width: 760px) 100vw, 48vw")}
              alt=""
              loading="lazy"
            />
            <h3>{tx("Every trip in one place")}</h3>
            <p>{tx("Bookings, receipts and cancellations live in My trips, on the web, iOS and Android.")}</p>
            <Link className="voyage-action" href="/trips">
              {tx("Open My trips")}
              <ArrowRight size={18} aria-hidden />
            </Link>
          </article>
          <article className="refund-guide">
            <h3>{tx("How refunds work")}</h3>
            <div className="refund-path">
              {refundSteps.map(({ icon: Icon, title, body }, i) => (
                <details key={title} name="refund-guide" open={i === 0}>
                  <summary>
                    <span>
                      <Icon size={21} aria-hidden />
                    </span>
                    {tx(title)}
                    <ChevronDown size={18} aria-hidden />
                  </summary>
                  <p>{tx(body)}</p>
                </details>
              ))}
            </div>
          </article>
        </div>
        {sample && (
          <details className="sample-terms">
            <summary>
              {tx("The final price, before you pay")}
              <ChevronDown size={18} aria-hidden />
            </summary>
            <p>
              {sample.title} · {tx(sample.city)}
            </p>
            <dl>
              {[
                ["Room subtotal", sample.base],
                ["Taxes", sample.tax],
                ["Due at property", sample.propertyFee],
                ["Stay total", sample.total],
              ].map(([label, value]) => (
                <div key={label}>
                  <dt>{tx(String(label))}</dt>
                  <dd>{tx(money(Number(value), sample.currency))}</dd>
                </div>
              ))}
            </dl>
            {sample.deadline && (
              <p>
                {tx("Cancel by")} {tx(localWall(sample.deadline, sample.deadlineZone))}{" "}
                {tx("for a refund less the stated fee")}
              </p>
            )}
          </details>
        )}
      </section>
      <section className="wrap voyage-start" aria-labelledby="cta-heading">
        <div className="cta-band">
          <div className="cabin-windows" aria-hidden>
            <i />
            <i />
            <i />
          </div>
          <div className="boarding-copy">
            <h2 id="cta-heading">{tx("Where will you go next?")}</h2>
            <p>
              {tx(
                session
                  ? "Search for flights or pick up where you left off in My trips."
                  : "Create a free account to keep every booking, receipt and refund together.",
              )}
            </p>
            <div className="voyage-actions">
              <Link className="voyage-action" href="/flights">
                {tx("Search flights")} <ArrowRight size={18} aria-hidden />
              </Link>
              <Link className="voyage-text" href={session ? "/trips" : "/account?mode=create"}>
                {tx(session ? "Open My trips" : "Create free account")} <ArrowUpRight size={16} aria-hidden />
              </Link>
            </div>
          </div>
        </div>
      </section>
    </>
  );
}
