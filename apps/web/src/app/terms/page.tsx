import { useCopy } from "#copy";
import { Message } from "@/i18n/client";
import type { Metadata } from "next";
import Link from "next/link";
import { LegalPage, type LegalSection } from "@/components/legal-page";
import { legalRobots } from "@/lib/site";

export const metadata: Metadata = {
  title: "Terms of service",
  description: "Draft booking terms for DJL Travel, pending review by counsel.",
  robots: legalRobots(),
};

const sections: LegalSection[] = [
  { id: "about", title: "Who we are", body: <p><Message value={"[Counsel to confirm] DJL Travel is a Canadian travel company that lets travelers search and book hotels and flights supplied by third-party travel providers. Legal entity name, registered address and provincial travel-seller registration to be inserted."}/></p> },
  { id: "bookings", title: "Bookings and the final price", body: <>
    <p><Message value={"Before you pay, checkout shows the final online total, any amount due at the property, and the cancellation terms for the option you chose. The total you accept is the amount charged online."}/></p>
    <p><Message value={"[Counsel to confirm] When a booking is created, which party is the merchant of record, and how supplier terms are incorporated."}/></p>
  </> },
  { id: "prices", title: "Price changes before payment", body: <p><Message value={"Prices are checked with the supplier again before you pay. If the total changes, you see the new amount and choose whether to accept it. [Counsel to confirm wording on currency, taxes and fees.]"}/></p> },
  { id: "cancellations", title: "Cancellations and refunds", body: <>
    <p><Message value={"Each option states whether it can be cancelled, the deadline in the destination's local time, and any fee. Refunds go back to the original payment method after our team approves them."}/></p>
    <p><Message value={"[Counsel to confirm] Statutory cancellation rights, chargeback handling and refund timelines."}/></p>
  </> },
  { id: "travelers", title: "Traveler responsibilities", body: <p><Message value={"[Counsel to draft] Accuracy of traveler names, travel documents, visas and health requirements, and supplier rules such as check-in times and baggage allowances."}/></p> },
  { id: "liability", title: "Liability", body: <p><Message value={"[Counsel to draft] Limits of liability, supplier failures, events outside our control and applicable consumer-protection law."}/></p> },
  { id: "law", title: "Governing law and disputes", body: <p><Message value={"[Counsel to draft] Governing law, venue and complaint process."}/></p> },
  { id: "contact", title: "Contact", body: <p><Message value={"Questions about a booking start from the trip itself in"}/> <Link href="/trips"><Message value={"My trips"}/></Link> <Message value={"or on the"}/> <Link href="/support"><Message value={"support page"}/></Link><Message value={". [Counsel to insert a postal and email contact.]"}/></p> },
];

export default function TermsPage() {
  const tx=useCopy();
  return <LegalPage title={tx("Terms of service")} summary="How booking, payment, changes and cancellations work on DJL Travel." sections={sections} />;
}
