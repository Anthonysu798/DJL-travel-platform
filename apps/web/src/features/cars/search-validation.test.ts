import { describe, expect, it } from "vitest";
import { counterTimes, dropoffCounters, rentalCounter, rentalCounters, wallTime, zonedInstant } from "@/lib/rental-locations";
import { carMessages, hasCarSearch, normalizeCarSearch, rentalDaysBetween, validateCarSearch } from "./search-validation";

// 2026-12-07 15:00 UTC = 10:00 in Toronto.
const now = new Date("2026-12-07T15:00:00Z");
const valid = { pickup: "YYZ", pickupDate: "2027-01-11", pickupTime: "10:00", dropoffDate: "2027-01-14", dropoffTime: "10:00", driverAge: "25_69" };
const check = (overrides: Record<string, string | undefined>) => validateCarSearch({ ...valid, ...overrides }, now);

describe("rental counters", () => {
  it("lists the eight counters of the spec with zones and countries", () => {
    expect(rentalCounters.map((counter) => counter.code)).toEqual(["YYZ", "YVR", "YYC", "YUL", "JFK", "MIA", "BZE", "LHR"]);
    expect(rentalCounter(" yyz ")?.zone).toBe("America/Toronto");
    expect(rentalCounter("CDG")).toBeUndefined();
  });

  it("offers same-country returns only", () => {
    expect(dropoffCounters("YYZ").map((counter) => counter.code)).toEqual(["YYZ", "YVR", "YYC", "YUL"]);
    expect(dropoffCounters("JFK").map((counter) => counter.code)).toEqual(["JFK", "MIA"]);
    expect(dropoffCounters("LHR").map((counter) => counter.code)).toEqual(["LHR"]);
  });

  it("offers pick-up times on the half hour within counter hours", () => {
    const times = counterTimes();
    expect(times[0]).toBe("07:00");
    expect(times.at(-1)).toBe("23:00");
    expect(times).toHaveLength(33);
  });

  it("converts counter wall times to instants, including across a clock change", () => {
    expect(zonedInstant("2027-01-11T10:00", "America/Toronto")?.toISOString()).toBe("2027-01-11T15:00:00.000Z");
    expect(zonedInstant("2027-07-11T10:00", "America/Toronto")?.toISOString()).toBe("2027-07-11T14:00:00.000Z");
    expect(zonedInstant("2027-03-14T02:30", "America/Toronto")).toBeNull();
    expect(wallTime(new Date("2027-01-11T15:00:00Z"), "Europe/London")).toBe("2027-01-11T15:00:00");
  });
});

describe("validateCarSearch: allowed", () => {
  it("accepts a complete future search, a same-country one-way and every age band", () => {
    expect(check({})).toBeNull();
    expect(check({ dropoff: "YVR" })).toBeNull();
    expect(check({ pickup: "JFK", dropoff: "MIA" })).toBeNull();
    for (const band of ["21_24", "25_69", "70_plus"]) expect(check({ driverAge: band })).toBeNull();
    expect(check({ driverAge: undefined })).toBeNull();
  });

  it("accepts the counter's opening and closing minute, exactly 30 days and the 18-month edge", () => {
    expect(check({ pickupTime: "07:00" })).toBeNull();
    expect(check({ pickupTime: "23:00", dropoffTime: "23:00" })).toBeNull();
    expect(check({ dropoffDate: "2027-02-10" })).toBeNull();
    // Today in UTC-12 is 2026-12-07; 550 days later is 2028-06-09.
    expect(check({ pickupDate: "2028-06-09", dropoffDate: "2028-06-12" })).toBeNull();
  });

  it("accepts a pick-up later today in the counter's own zone", () => {
    expect(check({ pickupDate: "2026-12-07", pickupTime: "11:00", dropoffDate: "2026-12-08" })).toBeNull();
  });
});

describe("validateCarSearch: denied", () => {
  it("names every empty required field in one message", () => {
    expect(validateCarSearch({}, now)).toEqual({
      message: "Choose a pick-up location, a pick-up date, a pick-up time, a drop-off date and a drop-off time.",
      fields: ["pickup", "pickupDate", "pickupTime", "dropoffDate", "dropoffTime"], missing: true,
    });
    expect(check({ pickup: "", dropoffDate: " " })?.message).toBe("Choose a pick-up location and a drop-off date.");
  });

  it("refuses malformed dates and times", () => {
    expect(check({ pickupDate: "2027-02-30" })).toEqual({ message: carMessages.date, fields: ["pickupDate"] });
    expect(check({ dropoffTime: "24:00" })).toEqual({ message: carMessages.time, fields: ["dropoffTime"] });
  });

  it("refuses unknown counters", () => {
    expect(check({ pickup: "CDG" })).toEqual({ message: carMessages.pickup, fields: ["pickup"] });
    expect(check({ dropoff: "XXX" })).toEqual({ message: carMessages.dropoff, fields: ["dropoff"] });
  });

  it("refuses a drop-off in another country, in the API's (and the mobile app's) wording (PM decision 40)", () => {
    expect(check({ dropoff: "JFK" })).toEqual({ message: "Return the car in the same country as pick-up.", fields: ["dropoff"] });
    expect(check({ pickup: "LHR", dropoff: "YYZ" })?.fields).toEqual(["dropoff"]);
  });

  it("refuses an age band that is not offered (under 21 or a raw age)", () => {
    expect(check({ driverAge: "18_20" })).toEqual({ message: carMessages.age, fields: ["driverAge"] });
    expect(check({ driverAge: "30" })?.message).toBe(carMessages.age);
  });

  it("refuses a pick-up outside counter hours", () => {
    expect(check({ pickupTime: "06:30" })).toEqual({ message: "Pick-up counters are open 07:00–23:00 local time.", fields: ["pickupTime"] });
    expect(check({ pickupTime: "23:30" })?.fields).toEqual(["pickupTime"]);
  });

  it("refuses dates beyond 18 months", () => {
    expect(check({ pickupDate: "2028-06-10", dropoffDate: "2028-06-12" })).toEqual({ message: carMessages.horizon, fields: ["pickupDate"] });
  });

  it("refuses a pick-up that is not in the future in the counter's zone", () => {
    expect(check({ pickupDate: "2026-12-07", pickupTime: "10:00", dropoffDate: "2026-12-08" })).toEqual({ message: carMessages.past, fields: ["pickupDate", "pickupTime"] });
    expect(check({ pickupDate: "2026-12-01", dropoffDate: "2026-12-04" })?.message).toBe(carMessages.past);
    // London runs on UTC in December: 14:30 there has already passed at 15:00 UTC.
    expect(check({ pickup: "LHR", pickupDate: "2026-12-07", pickupTime: "14:30", dropoffDate: "2026-12-08" })?.message).toBe(carMessages.past);
  });

  it("refuses a drop-off at or before pick-up, comparing instants across zones", () => {
    expect(check({ dropoffDate: "2027-01-11", dropoffTime: "10:00" })).toEqual({ message: carMessages.order, fields: ["dropoffDate", "dropoffTime"] });
    // Vancouver runs 2-3 hours behind Toronto (its offset comes from the platform's zone data, as on the server):
    // 10:00 in Vancouver is after a 10:00 Toronto pick-up on the same day, 06:30 is before it.
    expect(check({ dropoff: "YVR", dropoffDate: "2027-01-11", dropoffTime: "10:00" })).toBeNull();
    expect(check({ dropoff: "YVR", dropoffDate: "2027-01-11", dropoffTime: "06:30" })?.message).toBe(carMessages.order);
  });

  it("refuses rentals longer than 30 started days", () => {
    expect(check({ dropoffDate: "2027-02-10", dropoffTime: "10:01" })).toEqual({ message: carMessages.length, fields: ["dropoffDate"] });
    expect(check({ dropoffDate: "2027-03-01" })?.message).toBe(carMessages.length);
  });

  it("refuses a wall time skipped by a clock change", () => {
    expect(check({ pickupDate: "2027-03-14", pickupTime: "07:00", dropoffDate: "2027-03-14", dropoffTime: "02:30" })?.message).toBe(carMessages.clock);
  });
});

describe("normalizeCarSearch and helpers", () => {
  it("trims, upper-cases counters, drops empties and a drop-off equal to pick-up", () => {
    const data = normalizeCarSearch(Object.entries({ pickup: " yyz ", dropoff: "YYZ", pickupDate: "2027-01-11", pickupTime: "10:00", vehicleClass: "", sort: "price" }));
    expect(Object.fromEntries(data)).toEqual({ pickup: "YYZ", pickupDate: "2027-01-11", pickupTime: "10:00", sort: "price" });
    expect(normalizeCarSearch([["pickup", "yyz"], ["dropoff", "yul"]]).get("dropoff")).toBe("YUL");
  });

  it("counts started 24-hour periods", () => {
    const at = (iso: string) => new Date(iso);
    expect(rentalDaysBetween(at("2027-01-11T15:00Z"), at("2027-01-14T15:00Z"))).toBe(3);
    expect(rentalDaysBetween(at("2027-01-11T15:00Z"), at("2027-01-14T15:01Z"))).toBe(4);
  });

  it("knows when a query is a complete search", () => {
    expect(hasCarSearch(valid)).toBe(true);
    expect(hasCarSearch({ ...valid, dropoffTime: "" })).toBe(false);
    expect(hasCarSearch({})).toBe(false);
  });
});
