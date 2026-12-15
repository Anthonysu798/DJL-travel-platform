import { useCopy } from "#copy";
import Link from "next/link";
import type { Offer } from "@contract";
import { Clock, Coins, SlidersHorizontal } from "@/components/icons";
import { count, duration, money } from "@/lib/format";
import { queryValue, searchKeys, searchParams, type SearchQuery } from "@/lib/search";

export function FareChoices({ offers, query }: { offers: Offer[]; query: SearchQuery }) {
  const tx=useCopy();
  const first = offers[0];
  if (!first || offers.length < 2 || !offers.every((o) => o.currency === first.currency)) return null;
  const timed = offers.filter((o) => !!count(o.details, "durationMinutes"));
  if (!timed.length) return null;
  const minutes = (offer: Offer) => count(offer.details, "durationMinutes")!;
  const fast = timed.reduce((a, b) => (minutes(a) <= minutes(b) ? a : b));
  const low = offers.reduce((a, b) => (a.totalMinor <= b.totalMinor ? a : b));
  const sort = queryValue(query, "sort") || "recommended";
  const options = [
    { sort: "recommended", title: "Recommended", detail: "Supplier order", icon: SlidersHorizontal },
    { sort: "price", title: "Cheapest", detail: money(low.totalMinor, low.currency), icon: Coins },
    { sort: "duration", title: "Fastest", detail: duration(minutes(fast)), icon: Clock },
  ];
  return (
    <nav className="fare-choices" aria-label={tx("Compare these results")}>
      {options.map(({ sort: value, title, detail, icon: Icon }) => {
        const args = searchParams(query, searchKeys);
        args.delete("cursor");
        args.set("sort", value);
        return (
          <Link
            key={value}
            href={`/flights?${args}`}
            prefetch={false}
            aria-current={value === sort ? "page" : undefined}
          >
            <Icon size={19} aria-hidden />
            <span>
              <b>{tx(title)}</b>
              <small>{tx(detail)}</small>
            </span>
          </Link>
        );
      })}
    </nav>
  );
}
