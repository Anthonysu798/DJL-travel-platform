import { describe, expect, it } from "vitest";
import { fieldMessages } from "@/lib/field-messages";
import {
  airportCode, isAirportCode, isIsoDate, localToday, maxDestinationLength, maxReturnDays, missingFields, missingProblem, needsEndDate, normalizeSearch, requiredFields,
  searchPlace, validateSearch,
} from "./search-validation";

const today = "2026-12-07";

describe("missingProblem", () => {
  it.each([
    ["hotels", ["destination"], "Enter a destination."],
    ["hotels", ["startDate"], "Choose a check-in date."],
    ["hotels", ["endDate"], "Choose a check-out date."],
    ["hotels", ["startDate", "endDate"], "Choose check-in and check-out dates."],
    ["hotels", ["destination", "startDate"], "Enter a destination and choose a check-in date."],
    ["hotels", ["destination", "endDate"], "Enter a destination and choose a check-out date."],
    ["hotels", ["destination", "startDate", "endDate"], "Enter a destination and choose check-in and check-out dates."],
    ["flights", ["origin"], "Enter where you are flying from."],
    ["flights", ["destination"], "Enter where you are flying to."],
    ["flights", ["origin", "destination"], "Enter where you are flying from and to."],
    ["flights", ["startDate"], "Choose a departure date."],
    ["flights", ["endDate"], "Choose a return date."],
    ["flights", ["startDate", "endDate"], "Choose departure and return dates."],
    ["flights", ["origin", "startDate"], "Enter where you are flying from and choose a departure date."],
    ["flights", ["destination", "startDate", "endDate"], "Enter where you are flying to and choose departure and return dates."],
    ["flights", ["origin", "destination", "startDate", "endDate"], "Enter where you are flying from and to and choose departure and return dates."],
  ] as const)("%s missing %j says %s", (kind, missing, message) => {
    expect(missingProblem(kind, [...missing])).toEqual({ message, fields: missing, missing: true });
  });

  it("returns null when nothing is missing", () => {
    expect(missingProblem("hotels", [])).toBeNull();
  });
});

describe("required fields", () => {
  it("depends on the kind and the journey", () => {
    expect(requiredFields("hotels", false)).toEqual(["destination", "startDate", "endDate"]);
    expect(requiredFields("flights", false)).toEqual(["origin", "destination", "startDate"]);
    expect(requiredFields("flights", true)).toEqual(["origin", "destination", "startDate", "endDate"]);
    expect(searchPlace("hotels")).toBe("destination");
    expect(searchPlace("flights")).toBe("airports");
    expect(needsEndDate("hotels", false)).toBe(true);
    expect(needsEndDate("flights", false)).toBe(false);
  });

  it("treats whitespace-only values as missing", () => {
    expect(missingFields("hotels", { destination: "   ", startDate: "2027-02-06", endDate: "\t" }, false)).toEqual(["destination", "endDate"]);
  });
});

describe("airport codes", () => {
  it.each([
    ["yyz — Toronto Pearson", "YYZ"],
    ["YYZ — Toronto", "YYZ"],
    [" bze ", "BZE"],
    ["New York", "NEW YORK"],
  ])("%j becomes %j", (input, code) => expect(airportCode(input)).toBe(code));

  it("accepts only three capital letters", () => {
    expect(isAirportCode("YYZ")).toBe(true);
    for (const value of ["yyz", "YY", "YYZZ", "Y1Z", "", undefined]) expect(isAirportCode(value)).toBe(false);
  });
});

describe("dates", () => {
  it("recognizes real calendar dates only", () => {
    expect(isIsoDate("2027-02-28")).toBe(true);
    for (const value of ["2027-02-30", "2027-13-01", "27-02-01", "2027-2-1", "", undefined]) expect(isIsoDate(value)).toBe(false);
  });

  it("reads today from the device's local calendar", () => {
    expect(localToday(new Date(2026, 11, 7, 23, 59))).toBe("2026-12-07");
    expect(localToday(new Date(2027, 0, 1, 0, 1))).toBe("2027-01-01");
  });
});

describe("normalizeSearch", () => {
  it("trims, drops empty values and turns flight places into codes", () => {
    const flights = normalizeSearch("flights", [["origin", " yyz — Toronto Pearson "], ["destination", "bze"], ["cabin", "economy"], ["stops", " "]]);
    expect(flights.toString()).toBe("origin=YYZ&destination=BZE&cabin=economy");
    const hotels = normalizeSearch("hotels", [["destination", "  Belize City "], ["sort", ""]]);
    expect(hotels.toString()).toBe("destination=Belize+City");
  });
});

describe("validateSearch", () => {
  const hotel = { destination: "Belize City", startDate: "2027-02-06", endDate: "2027-02-08" };
  const flight = { origin: "YYZ", destination: "BZE", startDate: "2027-03-13" };

  it("accepts valid hotel and flight searches", () => {
    expect(validateSearch("hotels", hotel, { today })).toBeNull();
    expect(validateSearch("flights", flight, { today })).toBeNull();
    expect(validateSearch("flights", { ...flight, endDate: "2027-03-17" }, { today, roundTrip: true })).toBeNull();
    expect(validateSearch("hotels", { ...hotel, startDate: today, endDate: "2026-12-08" }, { today })).toBeNull();
  });

  it("reports missing fields first", () => {
    expect(validateSearch("hotels", { startDate: "2027-02-06" }, { today })).toMatchObject({ message: "Enter a destination and choose a check-out date.", missing: true });
    expect(validateSearch("flights", flight, { today, roundTrip: true })).toMatchObject({ message: "Choose a return date.", fields: ["endDate"] });
  });

  it("rejects past start dates", () => {
    expect(validateSearch("hotels", { ...hotel, startDate: "2026-12-06", endDate: "2026-12-09" }, { today }))
      .toEqual({ message: "Choose a check-in date from today onward.", fields: ["startDate"] });
    expect(validateSearch("flights", { ...flight, startDate: "2026-01-01" }, { today }))
      .toEqual({ message: "Choose a departure date from today onward.", fields: ["startDate"] });
  });

  it("requires the end after the start (startDate >= endDate fails)", () => {
    for (const endDate of ["2027-02-06", "2027-02-05"]) {
      expect(validateSearch("hotels", { ...hotel, endDate }, { today })).toEqual({ message: "Choose a checkout date after check-in.", fields: ["startDate", "endDate"] });
    }
    expect(validateSearch("flights", { ...flight, endDate: "2027-03-12" }, { today, roundTrip: true }))
      .toEqual({ message: "Choose a return date after departure.", fields: ["startDate", "endDate"] });
  });

  it("ignores a return date on a one-way flight", () => {
    expect(validateSearch("flights", { ...flight, endDate: "2027-03-01" }, { today })).toBeNull();
  });

  it("limits hotel stays to 30 nights like the API", () => {
    expect(validateSearch("hotels", { ...hotel, endDate: "2027-03-08" }, { today })).toBeNull();
    expect(validateSearch("hotels", { ...hotel, endDate: "2027-03-09" }, { today })).toEqual({ message: "Choose a stay of 1 to 30 nights.", fields: ["endDate"] });
  });

  it("limits round-trip flights to a return within 365 days of departure, like the API and mobile", () => {
    expect(maxReturnDays).toBe(365);
    // 2027-03-13 + 365 days = 2028-03-12 (2028 is a leap year, so the span crosses 29 February).
    expect(validateSearch("flights", { ...flight, endDate: "2028-03-12" }, { today, roundTrip: true })).toBeNull();
    expect(validateSearch("flights", { ...flight, endDate: "2028-03-13" }, { today, roundTrip: true }))
      .toEqual({ message: "Choose a return date within 365 days of departure.", fields: ["endDate"] });
  });

  it("does not apply the return limit to a one-way flight", () => {
    expect(validateSearch("flights", { ...flight, endDate: "2029-01-01" }, { today })).toBeNull();
  });

  it("checks the return order before the return limit", () => {
    expect(validateSearch("flights", { ...flight, endDate: "2027-03-13" }, { today, roundTrip: true }))
      .toEqual({ message: "Choose a return date after departure.", fields: ["startDate", "endDate"] });
  });

  it("rejects malformed dates", () => {
    expect(validateSearch("hotels", { ...hotel, startDate: "2027-02-31" }, { today })).toEqual({ message: "Enter a valid date.", fields: ["startDate"] });
  });

  it("asks for specific, distinct airports", () => {
    const message = "Choose a specific airport from the suggestions or enter its three-letter code.";
    expect(validateSearch("flights", { ...flight, origin: "NEW YORK" }, { today })).toEqual({ message, fields: ["origin"] });
    expect(validateSearch("flights", { ...flight, origin: "NEW YORK", destination: "BELIZE" }, { today })).toEqual({ message, fields: ["origin", "destination"] });
    expect(validateSearch("flights", { ...flight, destination: "YYZ" }, { today })).toEqual({ message: "Choose a different arrival airport.", fields: ["destination"] });
  });
});

// PM decision 50: the API refuses a hotel destination over 100 characters with its own sentence
// (services/api/src/integrations/travel/kinds/hotel.mjs parseSearch). The search shows that sentence before it asks.
describe("hotel destination length (PM decision 50)", () => {
  const dates = { startDate: "2027-02-06", endDate: "2027-02-08" };
  const tooLong = { message: "Enter a destination of up to 100 characters.", fields: ["destination"] };
  // What the form sends: the values normalizeSearch keeps (trimmed, empty ones dropped).
  const check = (destination: string, extra: Record<string, string> = {}) =>
    validateSearch("hotels", Object.fromEntries(normalizeSearch("hotels", Object.entries({ destination, ...dates, ...extra }))), { today });

  it("is the API's limit and wording", () => {
    expect(maxDestinationLength).toBe(100);
    expect(fieldMessages.destinationLong).toBe(tooLong.message);
  });

  it("accepts up to 100 characters (allowed)", () => {
    expect(check("a".repeat(100))).toBeNull();
    expect(check("Belize City")).toBeNull();
  });

  it("refuses 101 characters and more with the API's sentence, on the destination field (denied)", () => {
    expect(check("a".repeat(101))).toEqual(tooLong);
    expect(check("a".repeat(250))).toEqual(tooLong);
  });

  it("counts the trimmed text the search sends, so surrounding spaces do not count", () => {
    expect(check("   " + "a".repeat(100) + "   ")).toBeNull();
    expect(check(" " + "a".repeat(101) + " ")).toEqual(tooLong);
  });

  it("counts UTF-16 code units, as the API's String length does", () => {
    expect(check("🏝".repeat(50))).toBeNull();          // 100 code units
    expect(check("🏝".repeat(50) + "a")).toEqual(tooLong); // 101 code units, 51 symbols
  });

  it("reports an empty destination and date problems first, as the API reads the dates before the destination", () => {
    expect(check("   ")).toMatchObject({ message: "Enter a destination.", missing: true });
    expect(check("a".repeat(101), { startDate: "2026-12-01", endDate: "2026-12-03" })).toEqual({ message: "Choose a check-in date from today onward.", fields: ["startDate"] });
    expect(check("a".repeat(101), { endDate: "2027-03-30" })).toEqual({ message: "Choose a stay of 1 to 30 nights.", fields: ["endDate"] });
  });

  it("does not apply to flights, whose places are three-letter airport codes", () => {
    expect(validateSearch("flights", { origin: "YYZ", destination: "B".repeat(101), startDate: "2027-03-13" }, { today }))
      .toEqual({ message: "Choose a specific airport from the suggestions or enter its three-letter code.", fields: ["destination"] });
  });
});

// PM decision 55: the API refuses control and format characters in a hotel destination with its own sentence, before the
// length (kinds/hotel.mjs parseSearch). The search refuses them before it asks, with the same sentence.
describe("hotel destination hidden characters (PM decision 55)", () => {
  const dates = { startDate: "2027-02-06", endDate: "2027-02-08" };
  const hidden = { message: "Remove hidden characters from the destination.", fields: ["destination"] };
  const check = (destination: string, extra: Record<string, string> = {}) =>
    validateSearch("hotels", Object.fromEntries(normalizeSearch("hotels", Object.entries({ destination, ...dates, ...extra }))), { today });

  it("is the API's wording", () => {
    expect(fieldMessages.destinationHidden).toBe(hidden.message);
  });

  it("refuses Cc and Cf characters inside the destination (denied)", () => {
    for (const character of ["\u0000", "\n", "\t", "\u007f", "\u0085", "\u200b", "\u200d", "\u202e", "\u2066", "\u00ad", "\ufeff"]) {
      expect(check(`Belize${character}City`), `U+${character.codePointAt(0)!.toString(16)}`).toEqual(hidden);
    }
  });

  it("reports hidden characters before the length, and date problems before both, as the API does", () => {
    expect(check("a".repeat(150) + "\u200b")).toEqual(hidden);
    expect(check("Belize\u200bCity", { startDate: "2026-12-01", endDate: "2026-12-03" })).toEqual({ message: "Choose a check-in date from today onward.", fields: ["startDate"] });
  });

  it("accepts plain text, accents and symbols, and the surrounding spaces and line breaks the search trims (allowed)", () => {
    for (const destination of ["Belize City", "Québec City", "São Paulo · Brasil", "  Toronto\n", "\tBanff "]) expect(check(destination)).toBeNull();
  });

  it("does not apply to flights, whose places are three-letter airport codes", () => {
    expect(validateSearch("flights", { origin: "YYZ", destination: "BZ\u200bE", startDate: "2027-03-13" }, { today }))
      .toEqual({ message: "Choose a specific airport from the suggestions or enter its three-letter code.", fields: ["destination"] });
  });

  it("agrees with the API's own rule at every boundary", async () => {
    // @ts-expect-error -- a plain ES module of the API, imported only to compare behavior
    const { hotel } = await import("../../../../../services/api/src/integrations/travel/kinds/hotel.mjs");
    const api = (destination: string) => {
      try { hotel.parseSearch({ destination }); return null; } catch (error) { return (error as Error).message; }
    };
    for (const sent of ["a".repeat(99), "a".repeat(100), "a".repeat(101), "a".repeat(199), "🏝".repeat(50), "🏝".repeat(50) + "a", "Belize City"]) {
      expect(check(sent)?.message ?? null, `${sent.length} code units`).toBe(api(sent));
    }
  });
});
