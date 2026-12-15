import { describe, expect, it } from "vitest";
import { createCopy, catalog } from "../../../../../packages/i18n/translate";
import { itinerarySummary } from "./search-dock";

const tx = createCopy("en", {});
const dates = { startDate: "2027-01-17", endDate: "2027-01-24" };
const flight = { origin: "yyz", destination: "LHR", ...dates };
describe("search summaries", () => {
  it("matches the applied trip type and ignores a stale return field", () => {
    expect(itinerarySummary(flight, "flights", tx)).toMatchObject({
      from: "YYZ",
      to: "LHR",
      dates: "Jan 17",
      people: "1 passenger",
      cabin: "Economy",
    });
    expect(
      itinerarySummary({ ...flight, journey: "round-trip", guests: "3", cabin: "business" }, "flights", tx),
    ).toMatchObject({ round: true, dates: "Jan 17 – Jan 24", people: "3 passengers", cabin: "Business" });
  });
  it("hides incomplete routes and invalid calendar dates", () => {
    expect(itinerarySummary({}, "flights", tx)).toBeNull();
    expect(itinerarySummary({ ...flight, startDate: "2027-02-30" }, "flights", tx)).toBeNull();
    expect(itinerarySummary({ ...flight, endDate: "", journey: "round-trip" }, "flights", tx)).toBeNull();
  });
  it("localizes stays and rentals without exposing driver information", async () => {
    const zh = createCopy("zh-Hans", await catalog("zh-Hans"));
    expect(itinerarySummary({ ...dates, destination: "Banff" }, "hotels", zh)).toMatchObject({
      place: "班夫",
      people: "2 位住客",
      dates: "1月17日 – 1月24日",
    });
    const rental = itinerarySummary(
      { pickup: "YYZ", pickupDate: dates.startDate, dropoffDate: dates.endDate, age: "39", residence: "CA" },
      "cars",
      tx,
    );
    expect(rental).toMatchObject({ car: true, place: "Toronto", people: "", cabin: "" });
    expect(rental).not.toHaveProperty("age");
    expect(rental).not.toHaveProperty("residence");
  });
});
