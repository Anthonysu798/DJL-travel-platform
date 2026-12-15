import { requestCopy } from "@/i18n/server";
import type { Metadata } from "next";
import Link from "next/link";
import { Button } from "@/components/ui/button";
import { TravelerNotice } from "@/components/traveler-notice";
import { TripReceipt } from "@/features/trips/trip-receipt";
import { Trail } from "@/components/trail";
import { getSession, serverClient } from "@/lib/server-http";
import { ApiError, message } from "@/lib/http";

export const dynamic = "force-dynamic";
// A fixed title: trip names and ids never go into the document title.
export const metadata: Metadata = { title: "Trip details", robots: { index: false, follow: false } };

export default async function TripPage({params}: {params: Promise<{id: string}>}) {
  const {tx}=await requestCopy();
  const {id} = await params;
  const session = await getSession();
  const signIn = `/account?next=${encodeURIComponent("/trips/" + encodeURIComponent(id))}`;
  if (!session) return <div className="logbook journal-detail wrap page"><div className="empty-state"><h1 className="page-title">{tx("Sign in to view your trip")}</h1><p>{tx("Your receipt and cancellation options appear after you sign in.")}</p><Button asChild variant="accent"><Link href={signIn}>{tx("Sign in")}</Link></Button></div></div>;
  try {
    const trip = await (await serverClient()).trip(id);
    return <div className="logbook journal-detail wrap page"><div className="page-top"><Trail items={[{ label: "My trips", href: "/trips" }, { label: trip.title }]} /></div><TripReceipt key={trip.id} initial={trip}/></div>;
  } catch (error) {
    const unavailable = error instanceof ApiError && [401, 403, 404].includes(error.status);
    return <div className="logbook journal-detail wrap page stack"><h1 className="page-title">{tx("Trip unavailable")}</h1><TravelerNotice role="alert">{tx(unavailable ? "This trip is unavailable." : message(error))}</TravelerNotice><Link href="/trips">{tx("Return to My Trips")}</Link></div>;
  }
}
