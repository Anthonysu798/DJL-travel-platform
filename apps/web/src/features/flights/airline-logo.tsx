"use client";

import { useEffect, useRef, useState } from "react";
import { Plane } from "@/components/icons";

// Match the offer owner, not the first operating leg of a codeshare.
// Local Duffel symbols keep the browser off third-party hosts.
const symbols = new Set([
  "9C", "AI", "BR", "CA", "CI", "CZ", "ET", "EY", "HO", "KE", "KQ", "MH", "MS", "MU", "NZ", "PR", "QF", "SA", "TG", "TR", "VJ", "VN",
  "AA", "AC", "AF", "AM", "AS", "AT", "AV", "AY", "B6", "BA", "CM", "CX", "DL",
  "EI", "EK", "FI", "FR", "IB", "JL", "KL", "LA", "LH", "LO", "LX", "NH", "OS",
  "PD", "QR", "SK", "SN", "SQ", "TK", "TP", "TS", "UA", "VS", "WS", "ZZ",
]);

// Give long wordmarks and horizontal symbols more room within the same frame.
const wide = new Set(["AI", "EY", "PR", "VJ", "VN", "AS", "AT", "AY", "B6", "BA", "KL", "LO", "NH", "OS", "PD", "TP", "VS"]);

export function AirlineLogo({ code }: { code?: string }) {
  const iata = code?.trim().toUpperCase() ?? "";
  const image = useRef<HTMLImageElement>(null);
  const [loaded, setLoaded] = useState<string>();
  const [failed, setFailed] = useState<string>();

  useEffect(() => {
    // A server-rendered image may have failed before hydration.
    const element = image.current;
    if (element?.complete) {
      if (element.naturalWidth) setLoaded(iata);
      else setFailed(iata);
    }
  }, [iata]);

  return (
    <span className="carrier-logo" aria-hidden="true">
      {symbols.has(iata) && failed !== iata ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img
          key={iata}
          ref={image}
          src={`/images/airlines/${iata}.svg`}
          alt=""
          width={40}
          height={40}
          data-wide={wide.has(iata) || undefined}
          data-loading={loaded !== iata || undefined}
          onLoad={() => setLoaded(iata)}
          onError={() => setFailed(iata)}
        />
      ) : (
        <Plane size={21} aria-hidden />
      )}
    </span>
  );
}
