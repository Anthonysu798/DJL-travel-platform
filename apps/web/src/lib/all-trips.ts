import type { Trip, TripPage } from "@contract";

/** The API's largest trips page (GET /v1/trips limit, 1 to 50). */
export const tripPageSize = 50;
/** At most this many pages per render: 1,000 bookings. Past that the page says the list is partial. */
export const tripPageLimit = 20;

type TripsApi = { trips(query?: Record<string, string>): Promise<TripPage> };

/**
 * Every trip the traveler owns, read in the API's largest pages so My trips and the account dashboard count the
 * same bookings. `partial` is true when the page limit was reached before the last page.
 */
export async function loadAllTrips(api: TripsApi): Promise<{ trips: Trip[]; partial: boolean }> {
  let trips: Trip[] = [];
  let cursor = "";
  for (let page = 0; page < tripPageLimit; page++) {
    const result = await api.trips(cursor ? { cursor, limit: String(tripPageSize) } : { limit: String(tripPageSize) });
    trips = trips.concat(result.items);
    if (!result.nextCursor) return { trips, partial: false };
    cursor = result.nextCursor;
  }
  return { trips, partial: true };
}
