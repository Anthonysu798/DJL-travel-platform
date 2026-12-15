import { requestCopy } from "@/i18n/server";
import Link from "next/link";
import { ArrowUpRight } from "@/components/icons";
import { getSession } from "@/lib/server-http";

/** The footer's call to action: "Create a free account" for visitors, "My trips" once a traveler is signed in. */
export async function FooterCta() {
  const {tx}=await requestCopy();
  let signedIn = false;
  try { signedIn = Boolean(await getSession()); } catch { signedIn = false; }
  return signedIn
    ? <Link href="/trips" className="foot-cta">{tx("My trips")} <ArrowUpRight size={16} aria-hidden /></Link>
    : <Link href="/account?mode=create" className="foot-cta">{tx("Create a free account")} <ArrowUpRight size={16} aria-hidden /></Link>;
}
