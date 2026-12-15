// PM decision 40 (V11-MOB.2): the shared form messages are plain literals, worded as the mobile app words them. Each
// number in a message must equal the limit the web form (and limits.json) enforces, so a limit change cannot leave
// a stale message behind. The cross-app string comparison lives in tests/contract/limits-parity.test.mjs.
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it, vi } from "vitest";

vi.mock("@/lib/http", () => ({ client: {}, message: () => "", ApiError: class extends Error {} }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }) }));

import { savedEmailMax, savedNameMax } from "@/features/account/account-panel";
import { maxRentalDays } from "@/features/cars/search-validation";
import { checkoutLimits, passengerNameMin } from "@/features/checkout/checkout-form";
import { maxDestinationLength, maxReturnDays, maxStayNights, missingProblem } from "@/features/hotels/search-validation";
import { carDriverNameMax } from "@/features/products/car-view";
import { counterHours } from "@/lib/rental-locations";
import { fieldMessages, newPasswordShort, rentalMessages } from "./field-messages";

const limits = JSON.parse(readFileSync(resolve(dirname(fileURLToPath(import.meta.url)), "../../../../packages/contracts/limits.json"), "utf8"));
const source = readFileSync(resolve(dirname(fileURLToPath(import.meta.url)), "field-messages.ts"), "utf8");
const numbers = (text: string) => (text.match(/\d+/g) ?? []).map(Number);

describe("shared form messages (PM decision 40)", () => {
  it("are plain literals with no interpolation, so a parity test reads them as written", () => {
    const body = source.slice(source.indexOf("export const fieldMessages"));
    for (const [name, text] of [...Object.entries(fieldMessages), ...Object.entries(rentalMessages)]) {
      expect(body, name).toContain(`${name}: ${JSON.stringify(text)},`);
    }
  });

  it("name each limit the form enforces", () => {
    expect(numbers(fieldMessages.travelerNameShort)).toEqual([passengerNameMin]);
    expect(passengerNameMin).toBe(limits.passengerName.min);
    expect(numbers(fieldMessages.travelerNameLong)).toEqual([checkoutLimits.passengerNameMax]);
    expect(numbers(fieldMessages.leadDriverInvalid)).toEqual([carDriverNameMax]);
    expect(carDriverNameMax).toBe(limits.leadDriverName.max);
    expect(numbers(fieldMessages.emailLong)).toEqual([checkoutLimits.contactEmailMax]);
    expect(savedEmailMax).toBe(checkoutLimits.contactEmailMax);
    expect(numbers(fieldMessages.savedNameLong)).toEqual([savedNameMax]);
    expect(numbers(fieldMessages.newPasswordLong)).toEqual([limits.password.max]);
    expect(newPasswordShort(4)).toBe(`Use at least ${limits.password.min} characters: 4 more to go.`);
    expect(numbers(fieldMessages.stayLength)).toEqual([1, maxStayNights]);
    expect(numbers(fieldMessages.returnLength)).toEqual([maxReturnDays]);
    expect(numbers(fieldMessages.destinationLong)).toEqual([maxDestinationLength]);
    expect(numbers(rentalMessages.rentalLength)).toEqual([1, maxRentalDays]);
    expect(maxRentalDays).toBe(limits.rentalDays.max);
    expect(rentalMessages.counterHours).toBe(`Pick-up counters are open ${counterHours.open}–${counterHours.close} local time.`);
    expect(counterHours).toEqual(limits.counterHours);
  });

  it("the hotel search's own missing-destination sentence is the shared one", () => {
    expect(missingProblem("hotels", ["destination"])?.message).toBe(fieldMessages.destinationMissing);
  });

  it("uses the API's wording where the API words the rule", () => {
    const api = (path: string) => readFileSync(resolve(dirname(fileURLToPath(import.meta.url)), "../../../../services/api/src", path), "utf8");
    expect(api("integrations/travel/kinds/car.mjs")).toContain(fieldMessages.leadDriverInvalid.replace("driver's", "driver\\'s"));
    expect(api("integrations/travel/kinds/car.mjs")).toContain(rentalMessages.sameCountry);
    expect(api("integrations/travel/kinds/car.mjs")).toContain(rentalMessages.rentalLength);
    expect(api("security/travelers.mjs")).toContain(fieldMessages.newPasswordLong);
    expect(api("security/core.mjs")).toContain(fieldMessages.savedEmailInvalid);
    // PM decision 50: the hotel destination rule, its sentence and its number.
    expect(api("integrations/travel/kinds/hotel.mjs")).toContain(`message: '${fieldMessages.destinationLong}', max: ${maxDestinationLength} }`);
    // PM decision 55: the hidden-character refusal, the API's own sentence.
    expect(api("integrations/travel/kinds/hotel.mjs")).toContain(`'${fieldMessages.destinationHidden}'`);
  });
});
