import { expect, it, vi } from "vitest";
import type { Trip } from "@contract";
import { loadAllTrips } from "./all-trips";

const trip = (id: string) => ({ id }) as Trip;

it("reads every page at the API's largest page size", async () => {
  const trips = vi.fn()
    .mockResolvedValueOnce({ items: [trip("a"), trip("b")], nextCursor: "b" })
    .mockResolvedValueOnce({ items: [trip("c")], nextCursor: null });
  const result = await loadAllTrips({ trips });
  expect(result).toEqual({ trips: [trip("a"), trip("b"), trip("c")], partial: false });
  expect(trips.mock.calls).toEqual([[{ limit: "50" }], [{ cursor: "b", limit: "50" }]]);
});

it("stops after the page limit and says the list is partial", async () => {
  const trips = vi.fn(async () => ({ items: [trip("x")], nextCursor: "x" }));
  const result = await loadAllTrips({ trips });
  expect(trips).toHaveBeenCalledTimes(20);
  expect(result.partial).toBe(true);
});
