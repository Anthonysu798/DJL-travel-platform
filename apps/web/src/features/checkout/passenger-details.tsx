"use client";

// The traveler details a supplier needs to book (contract v1.2.6, Quote.travelerRequirements). Shown only when the
// quote asks for them: mock quotes never do, so mock checkout is unchanged. The API owns the rules
// (services/api/src/modules/bookings/traveler-details.mjs) and refuses the same values with the same sentences;
// these checks only save a round trip. apps/mobile/lib/core/validation/traveler_detail_rules.dart words them the same.
import { useCopy } from "#copy";
import type { Account, PurchaseTraveler, TravelerDetailField, TravelerRequirements } from "@contract";
import { Field, FieldGroup, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { FieldError, invalidProps, type FieldRules } from "@/components/form-validation";
import { productForKind } from "@/lib/products";

/** The API's sentences (traveler-details.mjs travelerDetailsMessages). */
export const travelerDetailMessages = {
  givenNameMissing: "Enter the given names.",
  familyNameMissing: "Enter the family name.",
  nameLong: "Enter a name of up to 60 characters.",
  nameHidden: "Remove line breaks and hidden characters from the name.",
  titleMissing: "Select a title.",
  genderMissing: "Select a gender.",
  bornOnInvalid: "Enter a valid date of birth.",
  bornOnTooLate: "Every passenger must be 18 or older on the travel date.",
  phoneInvalid: "Enter a phone number with the country code, for example +1 416 555 0100.",
  contactEmailMissing: "Enter a contact email.",
} as const;

/** limits.json travelerNamePart and contactPhone. */
export const travelerDetailLimits = { nameMax: 60, phoneMax: 16 } as const;

export const titleLabels: Record<string, string> = { mr: "Mr", ms: "Ms", mrs: "Mrs", miss: "Miss", dr: "Dr" };
export const genderLabels: Record<string, string> = { m: "Male", f: "Female" };

const hidden = /[\p{Cc}\p{Cf}\u2028\u2029]/u;
const isoDate = /^(\d{4})-(\d{2})-(\d{2})$/;
const e164 = /^\+[1-9][0-9]{6,14}$/;

/** The form control name for a traveler field; the same string the API names in Error.error.field. */
export const travelerFieldName = (index: number, field: TravelerDetailField) => `travelers[${index}].${field}`;
export const travelerFieldPattern = /^travelers\[(\d+)\]\.(title|givenName|familyName|gender|bornOn)$/;

/** Removes the spaces, dashes, dots and brackets people type, as the API expects E.164 as sent. */
export function normalizePhone(value: string) {
  return value.replace(/[\s\-.()]/g, "");
}

export function nameProblem(value: string, missing: string) {
  const trimmed = value.trim();
  if (!trimmed) return missing;
  if (hidden.test(value) || !value.isWellFormed()) return travelerDetailMessages.nameHidden;
  if (trimmed.length > travelerDetailLimits.nameMax) return travelerDetailMessages.nameLong;
  return undefined;
}

function realDate(value: string) {
  const match = isoDate.exec(value);
  if (!match) return false;
  const [year, month, day] = match.slice(1).map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));
  return date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day;
}

export function bornOnProblem(value: string, requirements: Pick<TravelerRequirements, "bornOnEarliest" | "bornOnLatest">) {
  if (!realDate(value)) return travelerDetailMessages.bornOnInvalid;
  if (requirements.bornOnEarliest && value < requirements.bornOnEarliest) return travelerDetailMessages.bornOnInvalid;
  if (requirements.bornOnLatest && value > requirements.bornOnLatest) return travelerDetailMessages.bornOnTooLate;
  return undefined;
}

export function phoneProblem(value: string) {
  return e164.test(normalizePhone(value)) ? undefined : travelerDetailMessages.phoneInvalid;
}

/** The useFieldErrors rules for every input the requirements add. */
export function passengerRules(requirements: TravelerRequirements): FieldRules {
  const rules: FieldRules = { phone: { missing: travelerDetailMessages.phoneInvalid, check: phoneProblem } };
  for (let index = 0; index < requirements.travelers; index++) {
    rules[travelerFieldName(index, "title")] = { missing: travelerDetailMessages.titleMissing };
    rules[travelerFieldName(index, "gender")] = { missing: travelerDetailMessages.genderMissing };
    rules[travelerFieldName(index, "givenName")] = { missing: travelerDetailMessages.givenNameMissing, tooLong: travelerDetailMessages.nameLong,
      check: (value) => nameProblem(value, travelerDetailMessages.givenNameMissing) };
    rules[travelerFieldName(index, "familyName")] = { missing: travelerDetailMessages.familyNameMissing, tooLong: travelerDetailMessages.nameLong,
      check: (value) => nameProblem(value, travelerDetailMessages.familyNameMissing) };
    rules[travelerFieldName(index, "bornOn")] = { missing: travelerDetailMessages.bornOnInvalid, check: (value) => bornOnProblem(value, requirements) };
  }
  return rules;
}

/** Saved details prefill the lead traveler: the account name split at its last space. */
export function splitName(name: string | undefined) {
  const trimmed = (name ?? "").trim().replace(/\s+/g, " ");
  const at = trimmed.lastIndexOf(" ");
  return at > 0 ? { givenName: trimmed.slice(0, at), familyName: trimmed.slice(at + 1) } : { givenName: trimmed, familyName: "" };
}

/** Purchase.travelers from the form: only the listed fields, names trimmed. */
export function travelersFromForm(form: FormData, requirements: TravelerRequirements): PurchaseTraveler[] {
  return Array.from({ length: requirements.travelers }, (_, index) => {
    const value = (field: TravelerDetailField) => String(form.get(travelerFieldName(index, field)) ?? "").trim();
    const traveler: PurchaseTraveler = { givenName: value("givenName"), familyName: value("familyName") };
    if (requirements.fields.includes("title")) traveler.title = value("title") as PurchaseTraveler["title"];
    if (requirements.fields.includes("gender")) traveler.gender = value("gender") as PurchaseTraveler["gender"];
    if (requirements.fields.includes("bornOn")) traveler.bornOn = value("bornOn");
    return traveler;
  });
}

const inputId = (name: string) => "checkout-" + name.replace(/[[\].]+/g, "-").replace(/-$/, "");

export function PassengerDetails({ requirements, kind, account, errors }: {
  requirements: TravelerRequirements; kind: string; account: Account; errors: Record<string, string>;
}) {
  const tx=useCopy();
  const asks = (field: TravelerDetailField) => requirements.fields.includes(field);
  const lead = splitName(account.name);
  const travelerHeading = productForKind(kind).copy.travelerHeading;
  const heading = (index: number) => travelerHeading && requirements.travelers === 1 ? travelerHeading : `Passenger ${index + 1}`;
  return <section className="stack" aria-labelledby="passenger-details-heading">
    <div>
      <h3 className="result-title m-0" id="passenger-details-heading">{tx("Passenger details")}</h3>
      <p className="caption m-0 mt-1">{tx("Enter each name as it appears on the passport or ID used to travel.")}</p>
    </div>
    {Array.from({ length: requirements.travelers }, (_, index) => {
      const text = (field: "givenName" | "familyName", label: string, autoComplete: string) => {
        const name = travelerFieldName(index, field);
        const id = inputId(name);
        return <Field data-invalid={errors[name] ? true : undefined}>
          <FieldLabel htmlFor={id}>{tx(label)}</FieldLabel>
          <Input id={id} name={name} autoComplete={index === 0 ? autoComplete : "off"} required maxLength={travelerDetailLimits.nameMax}
            defaultValue={index === 0 ? lead[field] : undefined} {...invalidProps(id, errors[name])} />
          <FieldError id={id} message={tx(errors[name])} />
        </Field>;
      };
      const choice = (field: "title" | "gender", label: string, options: Record<string, string>) => {
        const name = travelerFieldName(index, field);
        const id = inputId(name);
        return <Field data-invalid={errors[name] ? true : undefined}>
          <FieldLabel htmlFor={id}>{tx(label)}</FieldLabel>
          <NativeSelect id={id} name={name} required defaultValue="" {...invalidProps(id, errors[name])}>
            <NativeSelectOption value="">{tx("Select")}</NativeSelectOption>
            {Object.entries(options).map(([value, text]) => <NativeSelectOption key={value} value={value}>{tx(text)}</NativeSelectOption>)}
          </NativeSelect>
          <FieldError id={id} message={tx(errors[name])} />
        </Field>;
      };
      const bornOn = travelerFieldName(index, "bornOn");
      const bornOnId = inputId(bornOn);
      return <fieldset key={index} className="stack m-0 border-0 p-0" aria-labelledby={`passenger-${index}-heading`}>
        <h4 className="m-0 text-sm font-semibold" id={`passenger-${index}-heading`}>{tx(heading(index))}</h4>
        <FieldGroup>
          <div className="grid gap-4 sm:grid-cols-2">
            {asks("title") && choice("title", "Title", titleLabels)}
            {text("givenName", "Given names", "given-name")}
            {text("familyName", "Family name", "family-name")}
            {asks("gender") && choice("gender", "Gender", genderLabels)}
            {asks("bornOn") && <Field data-invalid={errors[bornOn] ? true : undefined}>
              <FieldLabel htmlFor={bornOnId}>{tx("Date of birth")}</FieldLabel>
              <Input id={bornOnId} name={bornOn} type="date" required autoComplete={index === 0 ? "bday" : "off"} {...invalidProps(bornOnId, errors[bornOn])} />
              <FieldError id={bornOnId} message={tx(errors[bornOn])} />
            </Field>}
          </div>
        </FieldGroup>
      </fieldset>;
    })}
  </section>;
}

/** The phone input the requirements add next to the contact email. */
export function ContactPhone({ error }: { error?: string }) {
  const tx=useCopy();
  return <Field data-invalid={error ? true : undefined}>
    <FieldLabel htmlFor="checkout-phone">{tx("Phone number")}</FieldLabel>
    <Input id="checkout-phone" name="phone" type="tel" inputMode="tel" autoComplete="tel" required maxLength={24}
      {...invalidProps("checkout-phone", error, "checkout-phone-hint")} />
    <p className="field-hint" id="checkout-phone-hint">{tx("Include the country code, for example +1 416 555 0100.")}</p>
    <FieldError id="checkout-phone" message={tx(error)} />
  </Field>;
}
