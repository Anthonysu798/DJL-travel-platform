"use client";

import { useCopy } from "#copy";
import { useRef, useState, type FormEvent } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import type { RentalReservation } from "@contract";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Field, FieldLabel } from "@/components/ui/field";
import { client, message } from "@/lib/http";
import { useActiveTraveler } from "@/lib/use-active-traveler";
import { useDeadline } from "@/lib/use-deadline";
import { RentalTicket } from "./rental-ticket";
import { money } from "@/lib/format";

const fields = [
  ["givenName", "Given name", "text"],
  ["familyName", "Family name", "text"],
  ["bornOn", "Date of birth", "date"],
  ["email", "Contact email", "email"],
  ["phone", "Phone with country code", "tel"],
] as const;

export function ReserveRental({
  rateKey,
  initial,
  expanded,
  returnPath = "/cars",
  signedIn = true,
}: {
  rateKey?: string;
  initial?: RentalReservation;
  expanded?: boolean;
  signedIn?: boolean;
  returnPath?: string;
}) {
  const tx=useCopy();
  const router = useRouter();
  const [rental, setRental] = useState(initial);
  const current = useActiveTraveler();
  const inFlight = useRef(false);
  const deadline = rental?.status === "quoted" ? rental.expiresAt : undefined;
  const ended = useDeadline(deadline);
  const expired = rental?.status === "quoted" && (ended || !Number.isFinite(Date.parse(rental.expiresAt)));
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  if (!signedIn)
    return (
      <Link href={`/account?next=${encodeURIComponent(returnPath)}`} className="sign-reserve">{tx("Sign in to reserve")}</Link>
    );
  async function run(action: () => Promise<RentalReservation>) {
    if (!current() || inFlight.current) return;
    inFlight.current = true;
    setBusy(true);
    setError("");
    try {
      const next = await action();
      if (!current()) return;
      setRental(next);
      if (initial) router.refresh();
    } catch (reason) {
      if (current()) setError(message(reason));
    } finally {
      inFlight.current = false;
      if (current()) setBusy(false);
    }
  }
  function reserve(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!rental || rental.status !== "quoted" || !(Date.parse(rental.expiresAt) > Date.now())) return;
    const form = new FormData(event.currentTarget);
    const value = (name: string) => String(form.get(name) ?? "").trim();
    void run(() =>
      client.reserveRental({
        quoteId: rental.id,
        acceptedTotalMinor: rental.totalMinor,
        currency: rental.currency,
        driver: {
          givenName: value("givenName"),
          familyName: value("familyName"),
          bornOn: value("bornOn"),
          email: value("email"),
          phone: value("phone").replace(/[ ().-]/g, ""),
        },
      }),
    );
  }
  return (
    <div className={rental ? "reservation-open" : "reserve-action"}>
      {!rental && rateKey && (
        <Button variant="accent" disabled={busy} onClick={() => run(() => client.rentalQuote({ rateKey }))}>
          {tx(busy ? "Checking…" : "Check final price")}
        </Button>
      )}
      {rental && (
        <>
          <RentalTicket rental={rental} booking={!initial} expanded={expanded}>
            {rental.status === "confirmed" && rental.freeCancellation && (
              <Button
                variant="outline"
                disabled={busy}
                onClick={() => {
                  if (window.confirm("Cancel this rental for free?"))
                    void run(() => client.cancelRental(rental.id, {}));
                }}
              >{tx("Cancel reservation")}</Button>
            )}
          </RentalTicket>
          {expired && !busy && <p role="alert">
            {tx("This offer expired. Request a fresh quote or choose another offer.")}{" "}
            <Link className="text-link" href={returnPath}>{tx("Change search")}</Link>
          </p>}
          {rental.status === "quoted" && (!expired || busy) && (
            <form onSubmit={reserve} className="driver-form grid gap-4 sm:grid-cols-2" autoComplete="off">
              {fields.map(([key, label, type]) => (
                <Field key={key}>
                  <FieldLabel htmlFor={rental.id + key}>{tx(label)}</FieldLabel>
                  <Input
                    id={rental.id + key}
                    name={key}
                    type={type}
                    required
                    maxLength={key === "email" ? 150 : 60}
                  />
                </Field>
              ))}
              <label className="sm:col-span-2">
                <input type="checkbox" required /> {tx("I accept the rental terms and the total due at the counter.")}</label>
              <div className="rental-accept">
                <strong>{tx(money(rental.totalMinor, rental.currency))} {tx("at pick-up")}</strong>
                <Button type="submit" variant="accent" disabled={busy}>
                  {tx(busy ? "Reserving…" : "Reserve car")}
                </Button>
              </div>
            </form>
          )}
          {["pending", "cancelling"].includes(rental.status) && (
            <p>{tx("Waiting for the supplier. Check My trips before trying again.")}</p>
          )}
          {rental.status !== "quoted" && !initial && (
            <Link className="text-link" href="/trips">{tx("My trips")}</Link>
          )}
        </>
      )}
      {error && <p role="alert">{tx(error)}</p>}
    </div>
  );
}
