import { useCopy } from "#copy";
import { Plane } from "@/components/icons";
import { airportTime, count, dateOnly, duration, text } from "@/lib/format";

type Fields = Record<string, unknown>;
function records(value: unknown): Fields[] {
  return Array.isArray(value) ? value.filter((v): v is Fields => v !== null && typeof v === "object") : [];
}

function localClock(value: string) {
  return airportTime(value).split(" · ")[1] ?? "";
}

function Endpoint({ code, at, offset = 0 }: { code: string; at: string; offset?: number }) {
  const tx = useCopy();
  const change = offset > 0 ? "+" + offset : String(offset);
  return (
    <div className="fare-endpoint">
      <div>
        <time dateTime={at}>{localClock(at)}</time>
        {offset !== 0 && (
          <sup>
            <span aria-hidden>{change}</span>
            <span className="sr-only">{offset === 1 ? tx("Next day (+1)") : change}</span>
          </sup>
        )}
        <b>{code}</b>
      </div>
      <span>{tx(dateOnly(at))}</span>
    </div>
  );
}

export function FareItinerary({ details }: { details: Fields }) {
  const tx = useCopy();
  const legs = records(details.segments);
  if (!legs.length) return null;
  return (
    <ol className="fare-itinerary">
      {legs.map((leg, i) => {
        const minutes = count(leg, "durationMinutes");
        const stops = count(leg, "stops");
        const flightParts = records(leg.flights);
        const via = flightParts
          .slice(0, -1)
          .map((part) => text(part, "destination"))
          .filter(Boolean);
        const connection = via.join(", ") || text(leg, "layover");
        return (
          <li key={i} aria-label={tx(i === 0 ? "Outbound" : "Return")}>
            <Endpoint code={text(leg, "origin")} at={text(leg, "departureLocal")} />
            <div className="fare-track">
              <span>{minutes !== undefined && tx(duration(minutes))}</span>
              <span className="fare-line" aria-hidden>
                <i />
                <span className="fare-aircraft"><Plane size={18} /></span>
                <i />
              </span>
              {stops !== undefined && (
                <span className="fare-stops">
                  {stops === 0 ? tx("Nonstop") : tx.msg(stops === 1 ? "{0} stop" : "{0} stops", stops)}
                  {!!stops && connection && <> · {connection}</>}
                </span>
              )}
            </div>
            <Endpoint
              code={text(leg, "destination")}
              at={text(leg, "arrivalLocal")}
              offset={count(leg, "dayOffset")}
            />
          </li>
        );
      })}
    </ol>
  );
}

// Airport names and marketing flight numbers stay attached to the corresponding leg.
export function LegDetails({ details }: { details: Fields }) {
  const tx = useCopy();
  return (
    <>
      {records(details.segments).map((leg, index) => {
        const layover = count(leg, "layoverMinutes");
        const names = ["origin", "destination"].map((key) => text(leg, key + "Label") || text(leg, key));
        const parts = records(leg.flights);
        return (
          <div key={index}>
            <dt>{tx(index === 0 ? "Outbound" : "Return")}</dt>
            <dd>
              {names
                .filter(Boolean)
                .map((name) => tx(name))
                .join(" → ")}
              {parts.length > 0 && (
                <ul>
                  {parts.map((part, i) => {
                    const flight = [text(part, "carrier"), text(part, "number")].filter(Boolean).join(" ");
                    const time = [
                      localClock(text(part, "departureLocal")),
                      localClock(text(part, "arrivalLocal")),
                    ]
                      .filter(Boolean)
                      .join(" – ");
                    const route = [text(part, "origin"), text(part, "destination")]
                      .filter(Boolean)
                      .join(" → ");
                    return <li key={i}>{[flight, route, time].filter(Boolean).join(" · ")}</li>;
                  })}
                </ul>
              )}
              {layover !== undefined && (
                <p>{tx.msg("Layover in {0} · {1}", text(leg, "layover"), duration(layover))}</p>
              )}
            </dd>
          </div>
        );
      })}
    </>
  );
}
