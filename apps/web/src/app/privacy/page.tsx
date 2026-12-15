import { useCopy } from "#copy";
import { Message } from "@/i18n/client";
import type { Metadata } from "next";
import Link from "next/link";
import { LegalPage, type LegalSection } from "@/components/legal-page";
import { legalRobots } from "@/lib/site";

export const metadata: Metadata = {
  title: "Privacy notice",
  description: "Draft privacy notice for DJL Travel, pending review by counsel.",
  robots: legalRobots(),
};

const sections: LegalSection[] = [
  { id: "collect", title: "What we collect", body: <ul>
    <li><Message value={"Account details: your email address and a password or passkey. Passwords are never stored in readable form."}/></li>
    <li><Message value={"Booking details: the trip you book, the traveler name you enter at checkout, an optional contact email, and the payment status. Card numbers are handled by the payment provider, not stored by us."}/></li>
    <li><Message value={"Saved traveler details, only if you tick the box to keep them for future checkouts. You can clear them at any time from your account."}/></li>
  </ul> },
  { id: "use", title: "How we use it", body: <p><Message value={"To search and book travel, show your trips and receipts, process cancellations and refunds, prevent fraud, and meet legal obligations. Search terms such as destinations and dates are not tied to your name in page addresses. [Counsel to confirm the legal bases and any analytics.]"}/></p> },
  { id: "share", title: "Who we share it with", body: <p><Message value={"The travel supplier that fulfils your booking and the payment provider that processes it receive what they need for that booking. [Counsel to list categories of service providers and any cross-border transfers.]"}/></p> },
  { id: "keep", title: "How long we keep it", body: <p><Message value={"[Counsel to confirm] Retention periods for bookings, payment records and support history, and how data is deleted or anonymized afterwards."}/></p> },
  { id: "rights", title: "Your choices and rights", body: <p><Message value={"You can view and clear saved traveler details in your"}/> <Link href="/account"><Message value={"account"}/></Link><Message value={". [Counsel to describe access, correction and complaint rights under PIPEDA and applicable provincial law, and how to exercise them.]"}/></p> },
  { id: "security", title: "Security", body: <p><Message value={"Sessions use secure, HTTP-only cookies, prices and authorization are decided on our servers, and staff access to customer details is limited and logged. [Counsel and security to confirm final wording.]"}/></p> },
  { id: "contact", title: "Contact", body: <p><Message value={"[Counsel to insert the privacy officer's contact details.] For help with a booking, visit the"}/> <Link href="/support"><Message value={"support page"}/></Link>.</p> },
];

export default function PrivacyPage() {
  const tx=useCopy();
  return <LegalPage title={tx("Privacy notice")} summary="What DJL Travel collects when you search and book, why, and the choices you have." sections={sections} />;
}
