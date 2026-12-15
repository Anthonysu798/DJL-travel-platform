import { useCopy } from "#copy";
import { BedDouble, CalendarCheck, CalendarX, Users } from "@/components/icons";
import { count, humanDate, text } from "@/lib/format";

export function HotelFacts({ details, className = "fact-grid", showRoom = true }: {details: Record<string, unknown>; className?: string; showRoom?: boolean}) {
  const tx=useCopy();
  return <dl className={className}>
    <div><dt><CalendarCheck size={14} aria-hidden /> {tx("Check-in")}</dt><dd>{tx([humanDate(text(details, "checkIn")), text(details, "localCheckInTime")].filter(Boolean).join(" · "))}</dd></div>
    <div><dt><CalendarX size={14} aria-hidden /> {tx("Check-out")}</dt><dd>{tx([humanDate(text(details, "checkOut")), text(details, "localCheckOutTime")].filter(Boolean).join(" · "))}</dd></div>
    {count(details, "guests") !== undefined && <div><dt><Users size={14} aria-hidden /> {tx("Guests")}</dt><dd>{count(details, "guests")}</dd></div>}
    {showRoom && text(details, "room") && <div><dt><BedDouble size={14} aria-hidden /> {tx("Room")}</dt><dd>{tx(text(details, "room"))}</dd></div>}
  </dl>;
}
