import { AlertTriangle, Ban, CheckCircle } from "@/components/icons";

export type BookingState = "active" | "closed" | "pending";

export function bookingState(row: { confirmed: boolean; closed: boolean }): BookingState {
  return row.confirmed ? "active" : row.closed ? "closed" : "pending";
}

const icons = { active: CheckCircle, closed: Ban, pending: AlertTriangle } as const;

// One status voice for every booking row: confirmed is ink with a lemon signal, a booking that needs the traveler
// is solid red, and a closed one steps back to an outline. The label is the server's status text.
export function StatusBadge({ state, label, role }: { state: BookingState; label: string; role?: string }) {
  const Icon = icons[state];
  return (
    <span className="ac-status" data-state={state} role={role}>
      <Icon size={14} strokeWidth={2} aria-hidden />
      <span>{label}</span>
    </span>
  );
}
