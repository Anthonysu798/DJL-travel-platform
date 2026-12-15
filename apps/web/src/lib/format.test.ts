import { describe, expect, it } from "vitest";
import { airportTime, count, dateOnly, duration, humanDate, localDeadline, localWall, money, plural, strings, text, viewerTime, zonePlace, zoneSuffix } from "./format";

const plain = (value: string) => value.replace(/ /g, " ");

describe("money", () => {
  it("formats integer minor units with the currency code", () => {
    expect(plain(money(29100, "USD"))).toBe("USD 291.00");
    expect(plain(money(5, "CAD"))).toBe("CAD 0.05");
    expect(plain(money(0, "USD"))).toBe("USD 0.00");
  });

  it("respects currencies without minor units", () => {
    expect(plain(money(1200, "JPY"))).toBe("JPY 1,200");
  });
});

describe("detail readers", () => {
  const details = { name: "Harbour House", nights: 2, tags: ["Pool", 3, "Wi-Fi"] };
  it("reads typed values and ignores the wrong types", () => {
    expect(text(details, "name")).toBe("Harbour House");
    expect(text(details, "nights", "fallback")).toBe("fallback");
    expect(count(details, "nights")).toBe(2);
    expect(count(details, "name")).toBeUndefined();
    expect(strings(details, "tags")).toEqual(["Pool", "Wi-Fi"]);
    expect(strings(details, "missing")).toEqual([]);
  });
});

describe("dates and durations", () => {
  it("formats local dates without shifting the day", () => {
    expect(dateOnly("2027-02-06")).toBe("Feb 6, 2027");
    expect(airportTime("2027-03-13T22:30:00")).toBe("Mar 13, 2027 · 22:30");
    expect(dateOnly("")).toBe("");
    expect(duration(95)).toBe("1h 35m");
  });
});

describe("local deadlines", () => {
  it("shows an instant as the wall time of a counter or property zone, named by place", () => {
    expect(plain(localDeadline("2027-01-10T15:00:00.000Z", "America/Toronto"))).toBe("Sun, Jan 10, 2027 · 10:00 (Toronto time)");
    expect(plain(localDeadline("2027-02-05T23:00:00.000Z", "America/Belize"))).toBe("Fri, Feb 5, 2027 · 17:00 (Belize time)");
    expect(zonePlace("America/Argentina/Buenos_Aires")).toBe("Buenos Aires time");
  });

  it("a missing or unknown zone uses the server's local wall string as (local time), never UTC (PM decision 11)", () => {
    expect(plain(localDeadline("2027-01-10T15:00:00.000Z", undefined, "2027-01-10T10:00:00"))).toBe("Sun, Jan 10, 2027 · 10:00 (local time)");
    expect(plain(localDeadline("2027-01-10T15:00:00.000Z", "Mars/Olympus_Mons", "2027-01-10T10:00:00"))).toBe("Sun, Jan 10, 2027 · 10:00 (local time)");
    // A known zone wins over the wall string; an Etc zone is its own wall time, read as local time.
    expect(plain(localDeadline("2027-01-10T15:00:00.000Z", "America/Toronto", "2027-01-10T09:00:00"))).toBe("Sun, Jan 10, 2027 · 10:00 (Toronto time)");
    expect(plain(localDeadline("2027-01-10T15:00:00.000Z", "Etc/GMT+5", "2027-01-10T10:00:00"))).toBe("Sun, Jan 10, 2027 · 10:00 (local time)");
    // Neither: this device's own zone, read as local time.
    const date = new Date("2027-01-10T15:00:00.000Z");
    const device = `${new Intl.DateTimeFormat("en-US", { weekday: "short", month: "short", day: "numeric", year: "numeric" }).format(date)} · ${new Intl.DateTimeFormat("en-GB", { hour: "2-digit", minute: "2-digit", hourCycle: "h23" }).format(date)} (local time)`;
    for (const zone of [undefined, "", "Mars/Olympus_Mons"]) {
      const value = localDeadline("2027-01-10T15:00:00.000Z", zone);
      expect(value).toBe(device);
      expect(value).not.toMatch(/UTC/);
    }
    // A wall string that is not a local date-time is ignored.
    expect(localDeadline("2027-01-10T15:00:00.000Z", undefined, "soon")).toBe(device);
    expect(localDeadline("not a date", "America/Toronto")).toBe("");
    expect(localDeadline("", "America/Toronto")).toBe("");
  });

  it("never labels an Etc zone as a place: its own wall time, read as local time (PM decision 5, as on mobile)", () => {
    // Etc/GMT+5 is UTC-5; "GMT+5 time" would state the opposite offset, so the zone is never named.
    expect(plain(localDeadline("2027-01-10T15:00:00.000Z", "Etc/GMT+5"))).toBe("Sun, Jan 10, 2027 · 10:00 (local time)");
    expect(plain(localDeadline("2027-01-10T15:00:00.000Z", "Etc/UTC"))).toBe("Sun, Jan 10, 2027 · 15:00 (local time)");
    expect(plain(localDeadline("2027-01-10T15:00:00.000Z", "Etc/GMT-3"))).toBe("Sun, Jan 10, 2027 · 18:00 (local time)");
    expect(localDeadline("2027-01-10T15:00:00.000Z", "Etc/GMT+5")).not.toMatch(/GMT|UTC|Etc/);
    expect(zonePlace("Etc/GMT-3")).toBe("local time");
    expect(zonePlace("Etc/UTC")).toBe("local time");
    expect(zonePlace("UTC")).toBe("local time");
    expect(zonePlace(undefined)).toBe("local time");
    expect(zonePlace("")).toBe("local time");
    expect(zoneSuffix("Etc/UTC")).toBe("");
    expect(zoneSuffix("Etc/GMT+5")).toBe("");
  });

  it("words a server-resolved local wall time with its place, or local time (home card deadline)", () => {
    expect(plain(localWall("2027-02-05T15:00:00", "America/Belize"))).toBe("Fri, Feb 5, 2027 · 15:00 (Belize time)");
    expect(plain(localWall("2027-02-05T15:00", "America/Argentina/Buenos_Aires"))).toBe("Fri, Feb 5, 2027 · 15:00 (Buenos Aires time)");
    expect(plain(localWall("2027-02-05T15:00:00", "Etc/GMT+6"))).toBe("Fri, Feb 5, 2027 · 15:00 (local time)");
    expect(plain(localWall("2027-02-05T15:00:00"))).toBe("Fri, Feb 5, 2027 · 15:00 (local time)");
    // The wall time is never shifted: the day stays the local day even late at night.
    expect(plain(localWall("2027-02-05T23:30:00", "Pacific/Auckland"))).toBe("Fri, Feb 5, 2027 · 23:30 (Auckland time)");
    expect(localWall("not a date", "America/Belize")).toBe("not a date");
    expect(localWall("", "America/Belize")).toBe("");
  });

  it("follows daylight saving changes in the local zone (24-hour, place label unchanged)", () => {
    // Toronto springs forward on Sun, Mar 14, 2027 (02:00 -> 03:00) and falls back on Sun, Nov 7, 2027.
    expect(plain(localDeadline("2027-03-14T06:59:00.000Z", "America/Toronto"))).toBe("Sun, Mar 14, 2027 · 01:59 (Toronto time)");
    expect(plain(localDeadline("2027-03-14T07:00:00.000Z", "America/Toronto"))).toBe("Sun, Mar 14, 2027 · 03:00 (Toronto time)");
    expect(plain(localDeadline("2027-11-07T05:30:00.000Z", "America/Toronto"))).toBe("Sun, Nov 7, 2027 · 01:30 (Toronto time)");
    expect(plain(localDeadline("2027-11-07T06:30:00.000Z", "America/Toronto"))).toBe("Sun, Nov 7, 2027 · 01:30 (Toronto time)");
    // A deadline just before local midnight keeps its own local day.
    expect(plain(localDeadline("2027-01-11T04:59:00.000Z", "America/Toronto"))).toBe("Sun, Jan 10, 2027 · 23:59 (Toronto time)");
  });
});

describe("human dates, viewer times and counts", () => {
  it("writes a local date with its weekday and never shifts the day", () => {
    expect(humanDate("2027-02-06")).toBe("Sat, Feb 6, 2027");
    expect(humanDate("2027-02-06T23:30:00")).toBe("Sat, Feb 6, 2027");
    expect(humanDate("")).toBe("");
    expect(humanDate("soon")).toBe("soon");
  });

  it("shows a near instant in the viewer's zone, 24-hour, labelled by place, with the day only when it is not today", () => {
    const now = Date.parse("2027-01-05T15:00:00Z");
    expect(plain(viewerTime("2027-01-05T21:28:00Z", "America/Toronto", now))).toBe("16:28 (Toronto time)");
    expect(plain(viewerTime("2027-01-06T06:00:00Z", "America/Toronto", now))).toBe("Wed, Jan 6 · 01:00 (Toronto time)");
    // A zone with no place gets no label, never "(UTC)".
    expect(plain(viewerTime("2027-01-05T21:28:00Z", "UTC", now))).toBe("21:28");
    expect(viewerTime("nope", "America/Toronto", now)).toBe("");
    expect(viewerTime("2027-01-05T21:28:00Z", "Mars/Olympus_Mons", now)).not.toMatch(/Mars|UTC\)/);
    // Etc zones name no place (review fix): no "(GMT+5 time)" or "(UTC time)" label.
    expect(plain(viewerTime("2027-01-05T21:28:00Z", "Etc/GMT+5", now))).toBe("16:28");
    expect(plain(viewerTime("2027-01-05T21:28:00Z", "Etc/UTC", now))).toBe("21:28");
  });

  it("counts in the singular and the plural", () => {
    expect(plural(1, "bag")).toBe("1 bag");
    expect(plural(2, "bag")).toBe("2 bags");
    expect(plural(0, "seat")).toBe("0 seats");
    expect(plural(undefined, "door")).toBe("– doors");
  });

  it("labels a zone by place only when it has one", () => {
    expect(zoneSuffix("America/Toronto")).toBe(" (Toronto time)");
    expect(zoneSuffix("UTC")).toBe("");
    expect(zoneSuffix("")).toBe("");
    expect(zoneSuffix(undefined)).toBe("");
  });
});
