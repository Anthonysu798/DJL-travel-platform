import { useCopy } from "#copy";
import { requestCopy } from "@/i18n/server";
import type { Metadata } from "next";
import Link from "next/link";
import { ArrowRight, ArrowUpRight, Headset, Plane, CalendarDays, Plus } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { Pagination, PaginationContent, PaginationItem } from "@/components/ui/pagination";
import { TravelerNotice } from "@/components/traveler-notice";
import { TripStatus, tripLinkName } from "@/features/trips/trip-status";
import { TripLibrary } from "@/features/trips/trip-library";
import { ReserveRental } from "@/features/cars/reserve-rental";
import { Postcards } from "@/features/trips/postcards";
import { TripHelp } from "@/features/trips/trip-help";
import { TravelCalendar } from "@/features/account/travel-widgets";
import { itinerary } from "@/features/account/itinerary";
import { AirlineLogo } from "@/features/flights/airline-logo";
import { tripStatusLabel } from "@/features/trips/trip-status";

import { airportCity, routePhoto } from "@/features/journey/route-board";
import { humanDate, money, text } from "@/lib/format";
import { message } from "@/lib/http";
import { duffel, productForKind } from "@/lib/products";
import { queryValue, type SearchQuery } from "@/lib/search";
import { getSession, serverClient } from "@/lib/server-http";

export const dynamic = "force-dynamic";
export const metadata: Metadata = { title: "My trips", robots: { index: false, follow: false } };

function GuestTrips() {
  const tx = useCopy();
  return (
    <div className="logbook">
      <div className="journal-guest">
        <Postcards>
          <h1>
            {tx("My trips")}
            <svg className="journal-trail" viewBox="0 0 164 80" fill="none" aria-hidden>
              <path
                d="M2 64C44 64 87 18 64 20C43 22 59 94 134 26"
                stroke="currentColor"
                strokeWidth="1.7"
                strokeDasharray="5 5"
                strokeLinecap="round"
              />
              <path
                fill="currentColor"
                d="M0 -18Q3 -18 3 -10L3 -4 17 5V8L3 3 2 12 7 16V18L0 16 -7 18V16L-2 12 -3 3 -17 8V5L-3 -4 -3 -10Q-3 -18 0 -18Z"
                transform="translate(148 15) rotate(48) scale(.83)"
              />
            </svg>
          </h1>
          <p>{tx("Sign in to view your bookings, check departure times and manage cancellations.")}</p>
          <div className="voyage-actions">
            <Link className="voyage-action" href="/account?next=/trips">
              {tx("Sign in")} <ArrowRight size={18} aria-hidden />
            </Link>
            <Link className="voyage-text" href="/account?mode=create&next=/trips">
              {tx("Create account")}
            </Link>
          </div>
        </Postcards>
      </div>
      <div className="wrap">
        <TripHelp />
      </div>
    </div>
  );
}

const closedState = (state: string, date: string, today: string) =>
  ["cancelled", "failed", "declined"].includes(state) ||
  (["confirmed", "ticketed"].includes(state) && /^\d{4}-\d{2}-\d{2}$/.test(date) && date < today);
export default async function TripsPage({ searchParams }: { searchParams: Promise<SearchQuery> }) {
  const { tx } = await requestCopy();
  const session = await getSession();
  if (!session) return <GuestTrips />;
  const params = await searchParams;
  const cursor = queryValue(params, "cursor");
  const selected = queryValue(params, "rental");
  try {
    const api = await serverClient();
    const page = await api.trips(cursor ? { cursor } : {});
    const rentals = duffel && !cursor ? await api.rentals().catch(() => null) : { items: [] };
    const today = new Date().toISOString().slice(0, 10);
    const entries = page.items.map((trip) => {
      const product = productForKind(trip.kind),
        Icon = product.icon;
      const from = text(trip.details, "origin"),
        to = text(trip.details, "destination");
      const date = text(trip.details, "startDate");
      const flying = !!from && !!to;
      const image = flying ? routePhoto(to) : text(trip.details, "photoPath");
      const end = text(trip.details, "endDate");
      const firstLeg = Array.isArray(trip.details.segments) ? trip.details.segments[0] : undefined;
      const leg = firstLeg && typeof firstLeg === "object" ? firstLeg : {};
      const time = text(leg, "departureLocal").slice(11, 16);
      const search = [
        trip.title,
        tx(product.tripLabel),
        from,
        to,
        airportCity(from),
        airportCity(to),
        tx(airportCity(from)),
        tx(airportCity(to)),
        date,
        tx(humanDate(date)),
        end,
        time,
        tx(humanDate(end)),
        tx(tripStatusLabel(trip.status)),
      ].join(" ");
      return {
        key: trip.id,
        date,
        search,
        closed: closedState(trip.status, text(trip.details, "endDate") || date, today),
        content: (
          <article className="trip-card journal-record" data-status={trip.status}>
            {image?.startsWith("/images/") ? (
              <img className="trip-photo" src={image} alt="" />
            ) : (
              <span className="trip-icon">
                <Icon size={24} />
              </span>
            )}
            <div className="journal-info">
              <div className="trip-meta">
                <span>
                  <Icon size={16} />
                  {tx(product.tripLabel)}
                </span>
                <TripStatus trip={trip} />
              </div>
              {flying && (
                <div className="journal-route">
                  <strong>{tx(airportCity(from))}</strong>
                  <Plane size={19} aria-hidden />
                  <strong>{tx(airportCity(to))}</strong>
                </div>
              )}
              <h2 className="record-name">
                {flying && <AirlineLogo code={text(trip.details, "carrierCode")} />}
                {trip.title}
              </h2>
              {date && (
                <p>
                  <CalendarDays size={16} aria-hidden />
                  {tx(humanDate(date))}
                  {time && " · " + time}
                  {end && end !== date && " – " + tx(humanDate(end))}
                </p>
              )}
            </div>
            <div className="ticket-amount">
              <small>{tx("Trip total")}</small>
              <b>{tx(money(trip.totalMinor, trip.currency))}</b>
              <Button variant="outline" asChild>
                <Link
                  href={`/trips/${encodeURIComponent(trip.id)}`}
                  prefetch={false}
                  aria-label={tx(tripLinkName(trip))}
                >
                  {tx("View trip")} <ArrowRight data-icon="inline-end" aria-hidden />
                </Link>
              </Button>
            </div>
          </article>
        ),
      };
    });
    const cars = (rentals?.items || []).map((item) => ({
      key: item.id,
      date: item.pickupDate,
      search: [
        item.vehicle,
        item.supplier,
        tx("Car rental"),
        item.pickupDate,
        item.dropoffDate,
        tx(humanDate(item.pickupDate)),
        tx(item.status),
        tx(humanDate(item.dropoffDate)),
        item.location,
      ].join(" "),
      closed: closedState(item.status, item.dropoffDate, today),
      content: (
        <section className="journal-rental">
          <ReserveRental initial={item} expanded={item.id === selected} />
        </section>
      ),
    }));
    const all = [...entries, ...cars].sort(
      (a, b) =>
        Number(b.key === selected) - Number(a.key === selected) ||
        Number(a.closed) - Number(b.closed) ||
        (a.closed ? b.date.localeCompare(a.date) : a.date.localeCompare(b.date)),
    );
    const { rows } = itinerary(page.items, rentals?.items ?? [], today);
    const firstMonth = rows.find((r) => r.upcoming)?.date.slice(0, 7);
    return (
      <div className="logbook">
        <div className="wrap journal-content">
          <div className="journal-heading">
            <div>
              <h1>{tx("My trips")}</h1>
              <p>{tx("Itineraries, receipts and reservation details.")}</p>
            </div>
            <Link href="/" className="voyage-action">
              <Plus size={18} aria-hidden />
              {tx("Plan a trip")}
            </Link>
          </div>
          {rentals === null && (
            <p role="alert">{tx("Car reservations could not be loaded. Refresh to try again.")}</p>
          )}
          {all.length ? (
            <div className="journal-grid">
              <TripLibrary key={selected + ":" + cursor} entries={all} />
              <aside className="journal-aside">
                <TravelCalendar rows={rows} today={today} initialMonth={firstMonth} />
                <Link className="journal-support" href="/support">
                  <Headset size={22} aria-hidden />
                  <span>{tx("Help with a booking")}</span>
                  <ArrowUpRight size={18} aria-hidden />
                </Link>
              </aside>
            </div>
          ) : (
            <Postcards>
              <h2>{tx("No bookings yet")}</h2>
              <p>{tx("When you book a trip, it will appear here with its receipt.")}</p>
              <Link className="voyage-action" href="/">
                {tx("Explore destinations")}
                <ArrowRight size={18} aria-hidden />
              </Link>
            </Postcards>
          )}
          {page.nextCursor && (
            <Pagination className="traveler-pagination" aria-label={tx("Trip pages")}>
              <PaginationContent>
                <PaginationItem>
                  <Button variant="outline" asChild>
                    <Link href={`/trips?cursor=${encodeURIComponent(page.nextCursor)}`}>
                      {tx("Next trips")}
                    </Link>
                  </Button>
                </PaginationItem>
              </PaginationContent>
            </Pagination>
          )}
          <TripHelp />
        </div>
      </div>
    );
  } catch (error) {
    return (
      <div className="wrap page stack">
        <h1 className="page-title">{tx("My trips")}</h1>
        <TravelerNotice role="alert">{tx(message(error))}</TravelerNotice>
        <Link href="/trips">{tx("Return to My Trips")}</Link>
      </div>
    );
  }
}
