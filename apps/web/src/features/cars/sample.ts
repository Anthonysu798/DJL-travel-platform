import type { RentalCounter } from "@/lib/rental-locations";

// The fixed sample rental that discovery links use (the same dates as the home page's sample stay, so
// every price on those pages comes from one search). The traveler can change any value in the search bar.
export const sampleRental = { pickupDate: "2027-02-06", pickupTime: "10:00", dropoffDate: "2027-02-09", dropoffTime: "10:00", driverAge: "25_69" } as const;

export function sampleRentalHref(counter: Pick<RentalCounter, "code">) {
  return `/cars?${new URLSearchParams({ pickup: counter.code, ...sampleRental })}`;
}
