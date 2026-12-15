import { useCopy } from "#copy";
import {Plane} from "@/components/icons";
import { airportTime, count, dateOnly, duration, text } from "@/lib/format";

function localDate(value: string) {
  return dateOnly(value);
}

function localTime(value: string) {
  return airportTime(value).split(" · ")[1] ?? "";
}

export function FlightSegments({ details }: { details: Record<string, unknown> }) {
  const tx=useCopy();
  if (!Array.isArray(details.segments)) return null;
  const segments = details.segments.filter((item): item is Record<string, unknown> => item && typeof item === "object");
  return <ol className="flight-segments">
    {segments.map((segment, index) => {
      const stops = count(segment, "stops");
      const legDuration = count(segment, "durationMinutes");
      const layover = count(segment, "layoverMinutes");
      const departure = text(segment, "departureLocal");
      const arrival = text(segment, "arrivalLocal");
      const stopLabel = stops === undefined ? "" : stops === 0 ? "Nonstop" : `${stops} stop${stops > 1 ? "s" : ""}`;
      return <li key={departure + index}>
        <div className="flight-end">
          <span className="flight-date">{tx(localDate(departure))}</span>
          <span className="flight-time">{tx(localTime(departure))}</span>
          <span><b className="flight-airport">{tx(text(segment, "origin"))}</b> <span className="flight-place">{tx(text(segment, "originLabel"))}</span></span>
        </div>
        <div className="flight-path" aria-hidden="true">
          <span>{tx(legDuration === undefined ? "" : duration(legDuration))}</span>
          <span className="flight-line"><Plane className="segment-plane" size={20} aria-hidden/>{!!stops && <span className="stop-dot" />}</span>
          <span>{tx(stopLabel)}</span>
        </div>
        <div className="flight-end arrival">
          <span className="flight-date">{tx(localDate(arrival))}</span>
          <span className="flight-time">{tx(localTime(arrival))}</span>
          <span><b className="flight-airport">{tx(text(segment, "destination"))}</b> <span className="flight-place">{tx(text(segment, "destinationLabel"))}</span></span>
          {count(segment, "dayOffset") === 1 && <span className="next-day">{tx("Next day (+1)")}</span>}
        </div>
        <p className="flight-summary">
          {tx([index === 0 ? "Outbound" : "Return", legDuration === undefined ? "" : duration(legDuration), stopLabel,
            layover === undefined ? "" : `${duration(layover)} in ${text(segment, "layover")}`].filter(Boolean).join(" · "))}
        </p>
      </li>;
    })}
  </ol>;
}
