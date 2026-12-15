"use client";
import { useCloseEditor } from "@/features/journey/search-dock";
import { useCopy } from "#copy";
import { useState, useRef, useTransition } from "react";
import { useRouter } from "next/navigation";
import { Popover } from "radix-ui";
import { CalendarDays, MapPin, UserRound, ChevronDown, Search, Clock } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { Field, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { rentalCounters } from "@/lib/rental-locations";
import { DateRangePopover } from "@/features/hotels/date-range-popover";
import { humanDate } from "@/lib/format";

export type Criteria = { pickup: string; pickupDate: string; dropoffDate: string; age: string; residence: string };
export function RentalSearch({
  criteria,
  sandbox,
  today,
}: {
  criteria: Criteria;
  sandbox: boolean;
  today: string;
}) {
  const tx=useCopy();
  const router = useRouter();
  const closeEditor = useCloseEditor();
  const fieldId = (name:string) => closeEditor ? "editor-" + name : name;
  const [data, set] = useState(criteria);
  const [pending, start] = useTransition();
  const [problem, setProblem] = useState("");
  const [calendar, open] = useState<"start" | "end" | null>(null);
  const startRef = useRef<HTMLInputElement>(null),
    endRef = useRef<HTMLInputElement>(null);
  const change = (k: keyof Criteria, v: string) => {
    set((prev) => ({ ...prev, [k]: v }));
    setProblem("");
  };
  const validAge = /^\d{2}$/.test(data.age) && Number(data.age) >= 21;
  const validCountry = /^[A-Z]{2}$/.test(data.residence);
  const go = (demo: boolean, shortcut?: string) => {
    if (!validAge || !validCountry) {
      setProblem("Enter a driver age from 21 to 99 and a two-letter country code.");
      return;
    }
    if (!data.pickupDate || data.pickupDate < today || data.dropoffDate <= data.pickupDate) {
      setProblem("Choose a pick-up date from today onward and a later return date.");
      return;
    }
    const params = new URLSearchParams({ ...data, pickup: shortcut || (demo ? "TEST" : data.pickup) });
    if (demo) change("pickup", "TEST");
    if (closeEditor && location.pathname + location.search === "/cars?" + params) return closeEditor();
    start(() => {
      const url = "/cars?" + params;
      if (location.pathname + location.search === url) router.refresh();
      else router.push(url);
      closeEditor?.();
    });
  };
  return (
    <form
      onSubmit={(e) => {
        e.preventDefault();
        const submitter = (e.nativeEvent as SubmitEvent).submitter;
        go(false, submitter?.getAttribute("data-airport") ?? undefined);
      }}
      id={fieldId("rental-search")}
      className="rental-search"
      noValidate
    >
      <div className="desk-summary">
        <span>
          <Clock size={17} /> {tx("Same location return")}</span>
        <span>{tx("10 am pick-up and return, local time")}</span>
      </div>
      <div className="rental-fields">
        <Field>
          <FieldLabel htmlFor={fieldId("pickup")}>
            <MapPin />{tx("Pick-up location")}</FieldLabel>
          <NativeSelect
            id={fieldId("pickup")}
            name="pickup"
            value={data.pickup}
            onChange={(e) => change("pickup", e.target.value)}
          >
            {rentalCounters.map((c) => (
              <NativeSelectOption key={c.code} value={c.code}>
                {tx(c.city)} ({c.code})
              </NativeSelectOption>
            ))}
            {sandbox && <NativeSelectOption value="TEST">{tx("Duffel Test Drive")}</NativeSelectOption>}
          </NativeSelect>
        </Field>
        {(["pickupDate", "dropoffDate"] as const).map((key, i) => (
          <Field key={key}>
            <FieldLabel htmlFor={fieldId(key)}>
              <CalendarDays />
              {tx(i ? (tx.locale==="en"?"Return date":"Car return date") : "Pick-up date")}
            </FieldLabel>
            <span className="rental-date">
              <Input
                id={fieldId(key)}
                name={key}
                ref={i ? endRef : startRef}
                value={data[key]}
                min={today}
                type="date"
                required
                onMouseDown={(e) => {
                  if (matchMedia("(pointer: fine)").matches) {
                    e.preventDefault();
                    open(i ? "end" : "start");
                  }
                }}
                onChange={(e) => change(key, e.currentTarget.value)}
                onInput={(e) => change(key, e.currentTarget.value)}
                onKeyDown={(e) => {
                  if (e.key === "Enter") {
                    e.preventDefault();
                    open(i ? "end" : "start");
                  }
                }}
              />
              <span aria-hidden>{tx(data[key] ? humanDate(data[key]) : "Add date")}</span>
            </span>
          </Field>
        ))}
        <Popover.Root>
          <Popover.Trigger type="button" className="driver-trigger">
            <span>
              <UserRound />{tx("Driver")}</span>
            <strong>
              {tx(data.age || "Age")} {tx("yrs,")} {tx(data.residence || "Country")} <ChevronDown size={16} />
            </strong>
          </Popover.Trigger>
          <Popover.Portal>
            <Popover.Content className="driver-popup" sideOffset={10} collisionPadding={15}>
              <h3>{tx("Driver details")}</h3>
              <Field>
                <FieldLabel htmlFor={fieldId("age")}>{tx("Driver age at pick-up")}</FieldLabel>
                <Input
                  id={fieldId("age")}
                  type="number"
                  min={21}
                  max={99}
                  value={data.age}
                  onChange={(e) => change("age", e.target.value)}
                />
              </Field>
              <Field>
                <FieldLabel htmlFor={fieldId("residence")}>{tx("Country of residence")}</FieldLabel>
                <Input
                  id={fieldId("residence")}
                  value={data.residence}
                  onChange={(e) => change("residence", e.target.value.toUpperCase())}
                  maxLength={2}
                  aria-describedby={fieldId("code-hint")}
                />
                <small id={fieldId("code-hint")}>{tx("Use two letters, for example CA or GB.")}</small>
              </Field>
              <Popover.Close asChild>
                <Button type="button" disabled={!validAge || !validCountry}>{tx("Done")}</Button>
              </Popover.Close>
            </Popover.Content>
          </Popover.Portal>
        </Popover.Root>
        <Button type="submit" className="find-car" disabled={pending}>
          <Search size={19} />
          {tx(pending ? "Searching…" : "Search rates")}
        </Button>
        <DateRangePopover
          open={!!calendar}
          field={calendar || "start"}
          startRef={startRef}
          endRef={endRef}
          range
          onClose={(focus) => {
            if (focus) (calendar === "start" ? startRef : endRef).current?.focus();
            open(null);
          }}
          unit={{ one: "day", many: "days" }}
        />
      </div>
      {problem && (
        <p className="field-error" role="alert">
          {tx(problem)}
        </p>
      )}
      {sandbox && (
        <div className="sandbox-note">
          {tx(data.pickup === "TEST"
            ? "Duffel Test Drive is a fictional rental location."
            : "Limited test inventory at airports.")}{tx(" ")}
          {data.pickup !== "TEST" && (
            <button type="button" disabled={pending} onClick={() => go(true)}>{tx("Try Duffel Test Drive")}</button>
          )}
        </div>
      )}
    </form>
  );
}
