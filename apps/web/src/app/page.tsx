import {Discover} from "@/features/home/platform-controls";
import {platformEnabled} from "@/features/home/platform";
import {getSession} from "@/lib/server-http";
import {AfterBooking} from "@/features/home/after-booking";
import {FlightTicket} from "@/features/home/flight-ticket";
import {requestCopy} from "@/i18n/server";
import Link from "next/link";
import { duffel, flightsOnly } from "@/lib/products";
import { ArrowRight, ArrowUpRight, Car, Clock, DepositHold, PlaneTakeoff, ShieldCheck } from "@/components/icons";
import { SearchForm } from "@/features/hotels/search-form";
import { CategoryRail } from "@/features/home/category-rail";
import { FeaturedStays } from "@/features/home/featured-stays";
import { HomeMotion } from "@/features/home/home-motion";
import { loadHome, sampleNights, sampleStay } from "@/features/home/home-data";
import { CounterCard } from "@/features/cars/car-listing";
import { counterReservationsAvailable } from "@/features/cars/counter-access";
import { rentalCounters } from "@/lib/rental-locations";
import { dateOnly, money } from "@/lib/format";
import { responsiveImage } from "@/lib/images";
import type { Metadata } from "next";
import { JsonLd } from "@/components/json-ld";
import { guideSummary, homeHowTitle } from "@/features/guide/content";
import { organizationLd, pageMetadata, siteName, websiteLd } from "@/lib/seo";

export const dynamic = "force-dynamic";

// The home page title names what this build sells; the description is the layout's, translated.
const homeTitle = flightsOnly ? "Book flights from Canada" : duffel ? "Book hotels and flights" : "Book hotels, flights and rental cars";
const homeDescription = duffel
  ? "Search flights, compare fares and manage bookings with DJL Travel."
  : "Search hotels, flights and rental cars, see the final price before you pay, and manage your trips.";

export async function generateMetadata(): Promise<Metadata> {
  const { tx, locale } = await requestCopy();
  const metadata = pageMetadata({ path: "/", title: `${siteName}: ${tx(homeTitle)}`, description: tx(homeDescription), locale });
  return { ...metadata, title: { absolute: `${siteName}: ${tx(homeTitle)}` } };
}



export default async function Home() {
  const {tx,locale}=await requestCopy();
  const heroWords=tx("Where to next?").split(/ (?=[^?])/);
  const [home, reservable] = await Promise.all([loadHome(locale), counterReservationsAvailable()]);
  const session = platformEnabled ? await getSession().catch(() => null) : null;
  const d=home.feed?.defaults;
  const dates=d?{startDate:d.stayStart,endDate:d.stayEnd,guests:String(d.guests)}:sampleStay;
  const bento = home.destinations.slice(0, 5);
  const allStays = `/hotels?${new URLSearchParams(dates)}`;

  return <HomeMotion>
    <JsonLd data={[organizationLd(), websiteLd(locale)]} />
    <section className="hero" data-hero aria-labelledby="booking-heading">
      <div className="hero-media" aria-hidden="true">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img className="hero-image" data-hero-image {...responsiveImage("/images/journey/sail.webp")} alt="" fetchPriority="high" />
      </div>
      <div className="hero-copy" data-hero-copy>
        <h1 className="hero-title" id="booking-heading">
          {heroWords.map((word) => <span className="word-mask" key={word}><span data-hero-word>{word}</span></span>)}
        </h1>
        <p className="hero-sub" data-hero-sub>{tx(duffel?"Find flights from Canada and a car for the road ahead.":"Search stays, flights and rental cars for your next trip.")}</p>
        {(home.feed || home.destinations.length>0) && <a data-hero-float href="#destinations" className="home-destination-link">{tx("Explore destinations")} <ArrowUpRight size={17}/></a>}
      </div>
    </section>

    <div className="wrap hero-search" data-hero-search>
      {duffel && <div className="home-modes"><Link href="/flights"><PlaneTakeoff size={18}/> {tx("Flights")}</Link><Link href="/cars"><Car size={18}/> {tx("Car rates")}</Link></div>}
      <SearchForm query={d?(duffel?{origin:d.origin,destination:d.destination,startDate:d.flightDate}:dates):{}} initialMode={duffel ? "flights" : "hotels"} allowModeSwitch={!flightsOnly} />
    </div>

    {home.feed && <Discover key={session?.alias ?? "guest"} feed={home.feed} signed={!!session}/>}
    {home.failed && <div className="wrap"><p className="home-offline">{tx("Featured prices are unavailable. Try a search for your dates.")}</p></div>}

    {home.categories.length > 0 && <section className="wrap home-section" aria-labelledby="category-heading">
      <div className="home-head">
        <div>
          <h2 className="home-title" id="category-heading">{tx("Browse by stay type")}</h2>
          <p className="home-lead">{tx("From Tofino surf to downtown Toronto, pick the kind of base the trip needs.")}</p>
        </div>
      </div>
      <CategoryRail categories={home.categories} query={dates} allHref={allStays} />
    </section>}

    {home.stays.length > 0 && <section className="wrap home-section" aria-labelledby="stays-heading">
      <div className="home-head">
        <div>
          <h2 className="home-title" id="stays-heading">{tx("Stays worth the trip")}</h2>
          <p className="home-lead">{tx("Totals for")} {tx(dateOnly(dates.startDate))} {tx("to")} {tx(dateOnly(dates.endDate))}{tx(", two guests, taxes included.")}</p>
        </div>
        <Link className="pill-link" href={allStays}>{tx("See all stays")} <ArrowRight size={18} aria-hidden /></Link>
      </div>
      <FeaturedStays stays={home.stays} countries={home.countries} nights={sampleNights} />
    </section>}

    {!platformEnabled && bento.length > 0 && <section className="wrap home-section" id="destinations" aria-labelledby="places-heading">
      <div className="home-head">
        <div>
          <h2 className="home-title" id="places-heading">{tx("Coast to coast, and beyond")}</h2>
          <p className="home-lead">{tx.msg("{0} cities in {1} countries.",home.destinations.length,home.countries.length)} {tx(duffel ? "One-way fares for one traveler, including taxes." : "Prices are per night for the same sample dates.")}</p>
        </div>
      </div>
      <ul className="place-bento">
        {bento.map((destination, index) => <li key={destination.city} className={index === 0 ? "large" : undefined} data-reveal>
          <Link prefetch={false} href={destination.href} className="place-tile">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img {...responsiveImage(destination.photo, index === 0 ? "(max-width: 1080px) 100vw, 50vw" : "(max-width: 720px) 100vw, (max-width: 1080px) 50vw, 25vw")} alt={tx(`${destination.city}, ${destination.country}`)} loading="lazy" data-parallax />
            <span className="place-go" aria-hidden="true"><ArrowUpRight size={20} /></span>
            <span className="place-text">
              <strong>{tx(destination.city)}</strong>
              <small>{destination.flight ? tx.msg("From {0} · {1}",destination.flight.originCity,money(destination.flight.price,destination.currency)) :
                tx.msg("{0} · from {1} a night",tx.msg(destination.stays===1?"{0} stay":"{0} stays",destination.stays),money(destination.fromPerNight,destination.currency))}</small>
            </span>
          </Link>
        </li>)}
      </ul>
      <ul className="place-chips">
        {home.destinations.slice(5).map((destination) => <li key={destination.city}>
          <Link prefetch={false} href={destination.href}>{tx(destination.city)}<span>{tx(destination.country)}</span></Link>
        </li>)}
      </ul>
    </section>}

    {home.flights.length > 0 && <section className="wrap home-section flights-band" aria-labelledby="flights-heading">
      <div className="flights-intro">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img {...responsiveImage("/images/home/wing-clouds.webp", "(max-width: 1080px) 100vw, 40vw")} alt={tx("An aircraft wing above a sea of clouds")} loading="lazy" data-parallax />
        <div className="flights-intro-copy">
          <h2 className="home-title" id="flights-heading">{tx("Fly from Canada")}</h2>
          <p>{tx.msg("One-way economy fares on {0} for one traveler, taxes included.",dateOnly(home.flights[0].departs))}</p>
          <Link className="pill-link light" href="/flights">{tx("Search all flights")} <ArrowRight size={18} aria-hidden /></Link>
        </div>
      </div>
      <ul className="ticket-grid">
        {home.flights.map((route) => <li key={route.origin + route.destination} data-reveal>
          <FlightTicket route={route} />
        </li>)}
      </ul>
    </section>}

    {duffel && <section className="wrap home-section" aria-labelledby="car-rates-heading">
      <div className="home-head"><div>
        <h2 className="home-title" id="car-rates-heading">{tx("Compare car rental rates")}</h2>
        <p className="home-lead">{reservable
          ? tx("Check rates near your arrival airport. Reserve eligible cars and pay at the counter.")
          : tx("Select an airport to search with your dates.")}</p>
      </div><Link href="/cars" className="pill-link">{tx("Search car rates")} <ArrowRight size={18} aria-hidden /></Link></div>
    </section>}
    {!duffel && !platformEnabled && <section className="wrap home-section cars-band" aria-labelledby="cars-heading">
      <div className="cars-intro">
        <h2 className="home-title" id="cars-heading">{tx("Pick up a car where you land")}</h2>
        <p>{tx("Eight airport counters in four countries. One driver, the whole rental priced up front, and the deposit held at the counter, never charged online.")}</p>
        <ul className="cars-points">
          <li><Clock size={16} aria-hidden /> {tx("Counters open 07:00–23:00 local time")}</li>
          <li><DepositHold size={16} aria-hidden /> {tx("Deposit held at pick-up, not online")}</li>
          <li><ShieldCheck size={16} aria-hidden /> {tx("Free cancellation up to 24 hours before on flexible rates")}</li>
        </ul>
        <Link className="pill-link" href="/cars">{tx("Search all cars")} <ArrowRight size={18} aria-hidden /></Link>
      </div>
      <ul className="counter-grid home" aria-label={tx("Rental counters")}>
        {rentalCounters.map((counter) => <li key={counter.code} data-reveal><CounterCard counter={counter} /></li>)}
      </ul>
    </section>}

    <section className="wrap home-section" aria-labelledby="how-heading">
      <div className="home-head">
        <div>
          <h2 className="home-title" id="how-heading">{tx(homeHowTitle)}</h2>
          <p className="home-lead">{tx(guideSummary)}</p>
        </div>
        <Link className="pill-link" href="/how-to-book">{tx("Read the booking guide")} <ArrowRight size={18} aria-hidden /></Link>
      </div>
    </section>

    <AfterBooking sample={home.sample}/>
  </HomeMotion>;
}
