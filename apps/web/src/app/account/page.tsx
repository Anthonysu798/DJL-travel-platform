import { requestCopy } from "@/i18n/server";
import "./workspace.css";
import type { Metadata } from "next";
import { JourneyMotion } from "@/features/journey/motion";
import type { Trip, RentalReservation } from "@contract";
import { AuthScreen, TravelerDetailsForm } from "@/features/account/account-panel";
import { AccountDashboard } from "@/features/account/account-dashboard";
import { itinerary } from "@/features/account/itinerary";
import { duffel } from "@/lib/products";
import { accountTitles, accountView, authMode } from "@/features/account/account-title";
import { message } from "@/lib/http";
import { getSession, serverClient } from "@/lib/server-http";
import { responsiveImage } from "@/lib/images";

import { queryValue, type SearchQuery } from "@/lib/search";

export const dynamic = "force-dynamic";

// Signed in, sign in and create account each get their own title (WCAG 2.4.2). getSession is
// memoized per request, so the page reuses this lookup. If the API is unreachable the page itself
// shows the error; the title falls back to the signed-out state instead of failing first.
export async function generateMetadata({
  searchParams,
}: {
  searchParams: Promise<SearchQuery>;
}): Promise<Metadata> {
  const mode = queryValue(await searchParams, "mode");
  const signedIn = await getSession().then(Boolean, () => false);
  return { title: accountTitles[accountView(signedIn, mode)], robots: { index: false, follow: false } };
}

function profileName(alias: string) {
  const name = alias.replace("_", " ");
  return name.charAt(0).toUpperCase() + name.slice(1);
}

export default async function AccountPage({ searchParams }: { searchParams: Promise<SearchQuery> }) {
  const {tx}=await requestCopy();
  const query = await searchParams;
  const url = queryValue(query, "next");
  const next = /^\/(saved$|checkout\?|cars(?:\?|$)|trips(?:\/|$))/.test(url) ? url : null;
  const session = await getSession();

  if (!session)
    return (
      <JourneyMotion className="auth-page">
        <div className="wrap auth-layout">
          <AuthScreen
            allowFixtures={process.env.DJL_REQUIRE_PROFILE === "mock" && process.env.DJL_ENVIRONMENT !== "production"}
            next={next}
            initialMode={authMode(queryValue(query, "mode"))}
            key={authMode(queryValue(query, "mode"))}
          />
          <figure className="auth-visual">
            <img
              data-photo
              {...responsiveImage("/images/destinations/banff.webp", "(max-width: 760px) 100vw, 50vw")}
              alt={tx("The turquoise lake and mountains at Banff")}
            />
            <img
              className="auth-switch-photo"
              {...responsiveImage("/images/destinations/paris.webp", "(max-width: 760px) 100vw, 50vw")}
              alt={tx("The Paris skyline at dusk")}
            />
            <figcaption data-arrival>
              <span>{tx("Alberta, Canada")}</span>
              <strong>{tx("Banff")}</strong>
            </figcaption>
            <figcaption className="auth-switch-caption">
              <span>{tx("Île-de-France, France")}</span>
              <strong>{tx("Paris")}</strong>
            </figcaption>
          </figure>
        </div>
      </JourneyMotion>
    );

  const welcome = queryValue(query, "welcome") === "1";
  const api = await serverClient();
  const saved = await api.account();
  let trips: Trip[] = [];
  let tripsError = "";
  try {
    let cursor = "";
    for (let pageCount = 0; pageCount < 20; pageCount++) {
      const page = await api.trips(cursor ? { cursor } : {});
      trips = trips.concat(page.items);
      if (!page.nextCursor) break;
      if (pageCount === 19) tripsError = "Only part of your history is shown. Open My trips for older bookings.";
      cursor = page.nextCursor;
    }
  } catch (error) {
    tripsError = message(error);
  }

  const today = new Date().toISOString().slice(0, 10);
  let rentals: RentalReservation[] = [];
  if (duffel) {
    try {
      rentals = (await api.rentals()).items;
    } catch {
      tripsError += " Car reservations could not be loaded.";
    }
  }
  return (
    <AccountDashboard
      {...itinerary(trips, rentals, today)}
      name={profileName(session.alias)}
      saved={!!saved?.saved}
      today={today}
      welcome={welcome}
      warning={tripsError}
      test={duffel && process.env.NEXT_PUBLIC_DJL_SANDBOX === "1"}
    >
      <TravelerDetailsForm saved={saved} />
    </AccountDashboard>
  );
}
