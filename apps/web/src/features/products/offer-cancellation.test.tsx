// Independent review checks for offerTerms: the exact free-cancellation boundary, a late tier whose pick-up has
// passed, a fee tier that never states a free deadline, and a zone with no place name.
import { describe, expect, it } from "vitest";
import type { CancellationStatus } from "@contract";
import { offer, carDetails } from "@/test/fixtures";
import { genericTermsHidden, offerTerms, quoteStatus, termsDeadline, termsSentence } from "./offer-cancellation";

const plain = (value: string) => value.replace(/\s/g, " ");
const deadline = Date.parse("2027-01-10T15:00:00.000Z");
const pickup = Date.parse("2027-01-11T15:00:00.000Z");
const free = { tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 };
const late = { tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z", lateFeeMinor: 1500 };
const car = (cancellation?: object, extra: Record<string, unknown> = {}) =>
  offer("car", { details: { ...carDetails, ...extra, ...(cancellation ? { cancellation } : {}) } });

describe("offerTerms at the 24-hour boundary", () => {
  it("promises free cancellation 1 ms before the deadline and never at or after it: then it has ended", () => {
    expect(offerTerms(car(free), { now: deadline - 1 }).tier).toBe("free");
    expect(offerTerms(car(free), { now: deadline }).tier).toBe("ended");
    expect(offerTerms(car(free), { now: deadline + 1 }).tier).toBe("ended");
    // The older field alone follows the same rule.
    expect(offerTerms(car(), { now: deadline - 1 }).tier).toBe("free");
    expect(offerTerms(car(), { now: deadline }).tier).toBe("ended");
  });

  it("states the late fee until pick-up and says nothing once pick-up has passed", () => {
    const inside = offerTerms(car(late), { now: deadline + 60_000 });
    expect(inside).toMatchObject({ tier: "late", feeMinor: 1500 });
    expect(plain(termsSentence(inside, "car", "USD"))).toBe("Free cancellation ended. Cancelling before pick-up costs USD 15.00.");
    expect(offerTerms(car(late), { now: pickup }).tier).toBe("unknown");
  });

  it("a fee tier states the fee and its deadline, never a free-cancellation promise", () => {
    const hotel = offer("hotel", { details: { ...offer("hotel").details, timeZone: "America/Belize",
      cancellation: { tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T21:00:00.000Z" } } });
    const sentence = plain(termsSentence(offerTerms(hotel, { now: Date.parse("2027-01-01T00:00:00Z") }), "hotel", "USD"));
    expect(sentence).toBe("Cancelling costs USD 25.00 until Fri, Feb 5, 2027 · 15:00 (Belize time).");
    expect(sentence).not.toMatch(/Free cancellation/);
  });

  it("an Etc zone on the offer reads as local time, never as a place or an offset name", () => {
    const etc = car(free, { cancellationTimeZone: "Etc/GMT+5", pickupZone: "Etc/GMT+5" });
    const sentence = plain(termsSentence(offerTerms(etc, { now: deadline - 1 }), "car", "USD"));
    expect(sentence).toContain("Sun, Jan 10, 2027 · 10:00 (local time)");
    expect(sentence).not.toMatch(/GMT\+5|UTC/);
  });
});

describe("offerTerms once a deadline passes (PM decisions 1 and 8)", () => {
  it("words a passed free deadline as ended, on an open page or when a status read before it is shown after it", () => {
    expect(offerTerms(car(free), { now: deadline - 1 }).tier).toBe("free");
    expect(offerTerms(car(free), { now: deadline })).toEqual({ tier: "ended", deadline: "Sun, Jan 10, 2027 · 10:00 (Toronto time)", was: "free" });
    // The older field alone (no status) follows the same rule.
    expect(offerTerms(car(), { now: deadline })).toMatchObject({ tier: "ended", was: "free" });
  });

  it("a result card words it briefly, with no date and no fee: Free cancellation has ended.", () => {
    expect(termsSentence(offerTerms(car(free), { now: deadline }), "car", "USD", true)).toBe("Free cancellation has ended.");
    const hotel = offer("hotel", { details: { ...offer("hotel").details, timeZone: "America/Belize",
      cancellation: { tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T21:00:00.000Z" } } });
    expect(termsSentence(offerTerms(hotel, { now: Date.parse("2027-02-05T21:00:00.000Z") }), "hotel", "USD", true)).toBe("The cancellation deadline has passed.");
  });

  it("with no zone on the offer, the server's local wall string reads as (local time), never UTC (PM decision 11)", () => {
    const noZone = car(free, { cancellationTimeZone: "", pickupZone: "" });
    const sentence = plain(termsSentence(offerTerms(noZone, { now: deadline - 1 }), "car", "USD"));
    expect(sentence).toContain("Sun, Jan 10, 2027 · 10:00 (local time)");
    expect(sentence).not.toMatch(/UTC/);
  });

  it("words the ended step with the local date, the 24-hour time and the place, and asks for a fresh quote", () => {
    const sentence = plain(termsSentence(offerTerms(car(free), { now: deadline }), "car", "USD"));
    expect(sentence).toBe("Free cancellation ended at Sun, Jan 10, 2027 · 10:00 (Toronto time). Get a fresh quote to see the current terms.");
    expect(sentence).not.toMatch(/Free cancellation until|USD/);
  });

  it("a fee deadline that passes says the deadline passed, never that free cancellation ended", () => {
    const hotel = offer("hotel", { details: { ...offer("hotel").details, timeZone: "America/Belize",
      cancellation: { tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T21:00:00.000Z" } } });
    const at = Date.parse("2027-02-05T21:00:00.000Z");
    const sentence = plain(termsSentence(offerTerms(hotel, { now: at }), "hotel", "USD"));
    expect(sentence).toBe("The cancellation deadline passed at Fri, Feb 5, 2027 · 15:00 (Belize time). Get a fresh quote to see the current terms.");
  });

  it("a late or none tier never turns into an ended step", () => {
    expect(offerTerms(car(late), { now: pickup }).tier).toBe("unknown");
    expect(offerTerms(car({ tier: "none" }), { now: pickup }).tier).toBe("none");
  });

  it("words the ended deadline across a daylight-saving change in the counter's zone", () => {
    // Toronto springs forward at 02:00 on Sun, Mar 14, 2027: 07:00Z is 03:00 EDT, 06:59Z is 01:59 EST.
    const dst = car({ tier: "free", feeMinor: 0, deadlineAt: "2027-03-14T07:00:00.000Z", lateFeeMinor: 1500 });
    const at = Date.parse("2027-03-14T07:00:00.000Z");
    expect(offerTerms(dst, { now: at - 1 }).tier).toBe("free");
    expect(plain(termsSentence(offerTerms(dst, { now: at }), "car", "USD")))
      .toBe("Free cancellation ended at Sun, Mar 14, 2027 · 03:00 (Toronto time). Get a fresh quote to see the current terms.");
  });
});

describe("quoteStatus, genericTermsHidden and termsDeadline", () => {
  it("reads the typed Quote.details.cancellation and rejects an unknown tier", () => {
    expect(quoteStatus({ details: { cancellation: { tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z" } } }))
      .toEqual({ tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z" });
    expect(quoteStatus({ details: {} })).toBeUndefined();
    expect(quoteStatus({})).toBeUndefined();
    expect(quoteStatus(null)).toBeUndefined();
    expect(quoteStatus({ details: { cancellation: { tier: "mystery" } as unknown as CancellationStatus } })).toBeUndefined();
  });

  it("hides the generic terms once the free or fee deadline has passed (ended counts as late, PM decision 8), exactly at deadlineAt", () => {
    const fee = { tier: "fee", feeMinor: 2500, deadlineAt: "2027-01-10T15:00:00.000Z" } as const;
    expect(genericTermsHidden(car(free).details, undefined, deadline - 1)).toBe(false);
    expect(genericTermsHidden(car(free).details, undefined, deadline)).toBe(true);
    expect(genericTermsHidden(car(fee).details, undefined, deadline - 1)).toBe(false);
    expect(genericTermsHidden(car(fee).details, undefined, deadline)).toBe(true);
    // The older field alone, once its deadline has passed, too; before it the generic terms stay (PM decision 2).
    expect(genericTermsHidden(car().details, undefined, deadline - 1)).toBe(false);
    expect(genericTermsHidden(car().details, undefined, deadline)).toBe(true);
    // A quote's status wins: a fresh free quote with a later deadline keeps them.
    expect(genericTermsHidden(car(free).details, { tier: "free", deadlineAt: "2027-01-12T15:00:00.000Z" }, deadline)).toBe(false);
  });

  it("hides the generic terms while the status is late or none; a free, fee or absent status keeps them before its deadline", () => {
    expect(genericTermsHidden(car(late).details)).toBe(true);
    expect(genericTermsHidden(car({ tier: "none" }).details)).toBe(true);
    expect(genericTermsHidden(car(free).details)).toBe(false);
    expect(genericTermsHidden(car({ tier: "fee", feeMinor: 2500, deadlineAt: "2027-01-10T15:00:00.000Z" }).details)).toBe(false);
    expect(genericTermsHidden(car().details)).toBe(false);
    // A quote's newer status wins over the offer's.
    expect(genericTermsHidden(car(free).details, { tier: "late", feeMinor: 1500 })).toBe(true);
    expect(genericTermsHidden(car(late).details, { tier: "free", deadlineAt: "2027-01-10T15:00:00.000Z" })).toBe(false);
  });

  it("names the deadline the shown terms depend on: the status's, else the older field's, none for tier none", () => {
    expect(termsDeadline(car(free))).toBe("2027-01-10T15:00:00.000Z");
    expect(termsDeadline(car(late))).toBe("2027-01-11T15:00:00.000Z");
    expect(termsDeadline(car())).toBe("2027-01-10T15:00:00.000Z");
    expect(termsDeadline(car({ tier: "none" }))).toBeUndefined();
    expect(termsDeadline(car(free), { tier: "free", deadlineAt: "2027-01-09T15:00:00.000Z" })).toBe("2027-01-09T15:00:00.000Z");
  });
});
