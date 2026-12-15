import { photoPath } from "../home/platform";
import { requestCopy } from "@/i18n/server";
import Link from "next/link";
import { ArrowUpRight } from "@/components/icons";
import { LocalRouteMap } from "../flights/local-route-map";
import { AirportMap } from "../flights/airport-map";
import airports from "../flights/duffel-airports.json";
import { dateOnly, money } from "@/lib/format";
import { loadHome } from "@/features/home/home-data";

const points = new Map(airports.map((a) => [a.code, a]));
export function airportCity(code: string) {
  return points.get(code.toUpperCase())?.city || code;
}
export function routePhoto(code: string) {
  const name: Record<string, string> = {
    YVR: "vancouver",
    JFK: "new-york",
    LGA: "new-york",
    HND: "tokyo",
    LHR: "london",
    YYZ: "toronto",
    CDG: "paris",
  };
  return Object.hasOwn(name, code)
    ? `/images/destinations/${name[code]}.webp`
    : "/images/home/wing-clouds.webp";
}
export function RouteMap({ from, to }: { from: string; to: string }) {
  const a = points.get(from.toUpperCase()),
    b = points.get(to.toUpperCase());
  if (!a || !b || a === b || a.lat == null || b.lat == null || a.lon == null || b.lon == null) return null;
  const MapView = process.env.DJL_REQUIRE_PROFILE === "mock" ? LocalRouteMap : AirportMap;
  return (
    <MapView
      key={a.code + b.code}
      from={{ code: a.code, lat: a.lat, lon: a.lon }}
      to={{ code: b.code, lat: b.lat, lon: b.lon }}
    />
  );
}

export async function FeaturedFlights() {
  const { tx } = await requestCopy();
  const { flights, feed } = await loadHome();
  if (!flights.length)
    return <p className="lead">{tx("Choose your airports and departure date to search for flights.")}</p>;
  return (
    <section className="route-board">
      <div className="journey-heading">
        <div>
          <h2>{tx("Popular routes")}</h2>
          <p>
            {tx("One-way economy fares for")} {tx(dateOnly(flights[0].departs))}
            {tx(", including taxes.")}
          </p>
        </div>
      </div>
      <div className="route-catalog">
        {flights.map((f) => (
          <Link prefetch={false} key={f.href} href={f.href} className="route-option">
            {feed ? <img src={photoPath(feed.routes.find(r=>r.destination===f.destination)?.image.url??"")} alt="" /> :
              <img src={routePhoto(f.destination)} alt="" />}
            <span>
              <strong>{tx(f.destinationCity)}</strong>
              <small>
                {tx("From")} {tx(f.originCity)}
              </small>
            </span>
            <b>{tx(money(f.price, f.currency))}</b>
            <ArrowUpRight size={18} aria-hidden />
          </Link>
        ))}
      </div>
    </section>
  );
}
