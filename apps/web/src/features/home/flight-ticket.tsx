import Link from "next/link";
import { AirlineLogo } from "@/features/flights/airline-logo";
import { ArrowUpRight, Plane } from "@/components/icons";
import { duration, money } from "@/lib/format";
import type { RouteCard } from "./home-data";
import { useCopy } from "#copy";

export function FlightTicket({ route }: { route: RouteCard }) {
  const tx = useCopy();
  const departure = route.departs.slice(11, 16),
    arrival = route.arrives.slice(11, 16);
  return (
    <Link prefetch={false} href={route.href} className="ticket fare-pass">
      <span className="pass-head">
        <span className="pass-carrier">
          <AirlineLogo code={route.carrierCode} />
          {route.carrier}
        </span>
        <span className="pass-badge">
          {route.stops ? tx.msg(route.stops === 1 ? "{0} stop" : "{0} stops", route.stops) : tx("Nonstop")}
        </span>
      </span>
      <span className="pass-route">
        <span>
          <b>{route.origin}</b>
          <small>{tx(route.originCity)}</small>
        </span>
        <span className="pass-arc">
          <svg
            data-route-line
            width="120"
            height="36"
            viewBox="0 0 120 36"
            preserveAspectRatio="none"
            aria-hidden
            fill="none"
            stroke="currentColor"
            strokeWidth="1.5"
          >
            <path d="M5 28 Q60 -10 115 28" strokeDasharray="3 4" />
            <circle cx="4" cy="28" r="3" />
            <circle cx="116" cy="28" r="3" />
          </svg>
          <Plane size={20} aria-hidden />
          <small>{tx(duration(route.minutes))}</small>
        </span>
        <span>
          <b>{route.destination}</b>
          <small>{tx(route.destinationCity)}</small>
        </span>
      </span>
      <span className="pass-footer">
        <span>
          {departure} <span aria-hidden>→</span> {arrival}
          {route.dayOffset > 0 && <sup> +{route.dayOffset}</sup>}
        </span>
        <strong>{tx(money(route.price, route.currency))}</strong>
        <span className="pass-action">
          <ArrowUpRight aria-hidden size={17} />
        </span>
      </span>
    </Link>
  );
}
