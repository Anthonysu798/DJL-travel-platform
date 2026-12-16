import { useCopy } from "#copy";
import type { StaffItem } from "@contract";
import { label, money, type Module } from "@/lib/modules";

const fields = {
  cases: { kind: "Booking type", assignee: "Assignee", team: "Team", contact: "Contact details", bookingId: "Trip reference", amountMinor: "Booking total", remainingMinor: "Remaining refundable", notes: "Notes", pickup: "Pick-up", dropoff: "Drop-off", vehicleClass: "Vehicle class", supplier: "Rental company" },
  risk: { signal: "Review reason", kind: "Booking type", amountMinor: "Booking total", decision: "Decision", pickup: "Pick-up", dropoff: "Drop-off", vehicleClass: "Vehicle class", supplier: "Rental company" },
  refunds: { kind: "Booking type", execution: "Processing status", attempts: "Processing attempts", nextAttempt: "Next check", amountMinor: "Refund amount", beneficiary: "Payment destination", bookingId: "Trip reference", reason: "Reason", remainingMinor: "Remaining refundable", pickup: "Pick-up", dropoff: "Drop-off", vehicleClass: "Vehicle class", supplier: "Rental company" },
  access: { type: "Record type", role: "Role", team: "Team", target: "Staff account", expiresAt: "Expires" },
  audit: { actor: "Actor", role: "Role", objectId: "Record", reason: "Reason code", time: "Recorded at" },
  support: { reference: "Case reference", topic: "Topic", priority: "Priority", kind: "Booking type", booking: "Booking", messageCount: "Messages", openedAt: "Opened", updatedAt: "Last update" },
} as const satisfies Record<Module, Record<string, string>>;

// Car facts arrive as plain projection strings already worded by the API
// ("YYZ · Mon, Jan 11, 2027 · 10:00 (Toronto time)"), shown verbatim; only the class is a code.
const labelValues = ["kind", "decision", "type", "role", "reason", "beneficiary", "signal", "execution", "vehicleClass", "topic", "priority"];
const dates = ["expiresAt", "time", "nextAttempt", "openedAt", "updatedAt"];

export function RecordFields({ item, module, revealed }: {item: StaffItem; module: Module; revealed?: string}) {
  const tx=useCopy();
  const entries = Object.entries(fields[module]);
  return <dl className="details receipt">
    <div><dt>{tx("Reference")}</dt><dd className="record-reference">{item.id}</dd></div>
    <div><dt>{tx("Version")}</dt><dd>{item.version}</dd></div>
    {entries.map(([key, title]) => {
      const value = key === "contact" ? revealed || "Masked" : item.fields[key];
      if (typeof value !== "number" && typeof value !== "string") return null;
      // A blank booking type means the API did not say; show no row rather than an empty one.
      if (key === "kind" && (typeof value !== "string" || value.trim() === "")) return null;
      let display = String(value);
      if (key.endsWith("Minor") && typeof value === "number" && typeof item.fields.currency === "string") display = money(value, item.fields.currency);
      else if (dates.includes(key) && !Number.isNaN(Date.parse(display))) display = new Intl.DateTimeFormat(tx.locale==="en"?"en-CA":tx.locale, {dateStyle:"medium", timeStyle:"medium", timeZone:"UTC"}).format(new Date(display)) + " UTC";
      else if (labelValues.includes(key)) display = label(display);
      const translateValue = labelValues.includes(key) || key.endsWith("Minor") || ["pickup","dropoff"].includes(key) || (key==="contact"&&!revealed);
      return <div key={key}><dt>{tx(title)}</dt><dd className={key === "bookingId" || key === "objectId" ? "record-reference" : undefined}>{translateValue?tx(display):display}</dd></div>;
    })}
  </dl>;
}
