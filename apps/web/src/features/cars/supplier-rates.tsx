import { requestCopy } from "@/i18n/server";
import type { RentalRates } from "@contract";

import { ArrowUpRight } from "@/components/icons";
import { message } from "@/lib/http";
import { rentalCounter } from "@/lib/rental-locations";
import { queryValue, type SearchQuery } from "@/lib/search";
import { getSession, serverClient } from "@/lib/server-http";
import { JourneyHero } from "@/features/journey/journey-hero";
import { RentalSearch } from "./rental-search";
import { RateList } from "./rate-list";
import { counterReservationsAvailable } from "./counter-access";

const sandbox = process.env.NEXT_PUBLIC_DJL_SANDBOX === "1";
const day = (days: number) => new Date(Date.now() + days * 86400000).toISOString().slice(0, 10);
const counters = [
  ["YVR", "Vancouver", "vancouver"],
  ["YYZ", "Toronto", "toronto"],
  ["LHR", "London", "london"],
  ["JFK", "New York", "new-york"],
];

export async function SupplierRates({ query }: { query: SearchQuery }) {
  const {tx}=await requestCopy();
  const pickup = sandbox && queryValue(query, "demo") === "1" ? "TEST" : queryValue(query, "pickup");
  const date = (key: string, offset: number) => {
    const v = queryValue(query, key);
    return /^\d{4}-\d{2}-\d{2}$/.test(v) && Number.isFinite(Date.parse(v)) ? v : day(offset);
  };
  const criteria = {
    pickup: pickup || "YYC",
    pickupDate: date("pickupDate", 35),
    dropoffDate: date("dropoffDate", 37),
    age: queryValue(query, "age") || "30",
    residence: queryValue(query, "residence") || "CA",
  };
  const key = new URLSearchParams(criteria).toString();
  let rates: RentalRates | undefined;
  let error = "";
  const [session, reservable] = await Promise.all([getSession(), counterReservationsAvailable()]);
  if (pickup)
    try {
      rates = await (await serverClient(true)).carRates(criteria);
    } catch (reason) {
      error = message(reason);
    }
  return (
    <>
      <JourneyHero
        photo="/images/journey/drive.webp"
        title={tx("Car rentals")}
        variant="cars"
        query={pickup ? criteria : undefined}
        compact={!!pickup}
        description={reservable
          ? tx("Compare airport rates and reserve a car you can pay for at the counter.")
          : tx("Compare car rental rates")}
      >
        <RentalSearch key={key} criteria={criteria} sandbox={sandbox} today={day(0)} />
      </JourneyHero>
      <div className="wrap journey-body">
        {error && (
          <p role="alert" className="no-rates">
            {tx(error)}
          </p>
        )}
        {rates && (
          <RateList
            key={key}
            rates={rates.items}
            allowReservation={reservable}
            signedIn={!!session}
            returnPath={"/cars?" + key}
            title={
              tx(rates.testLocation
                ? "Duffel Test Drive · test rates"
                : `Cars in ${rentalCounter(pickup)?.city || pickup}`)
            }
          />
        )}
        {!rates?.items.length && (
          <section>
            <div className="journey-heading">
              <div>
                <h2>{tx("Popular pick-up locations")}</h2>
                <p>{tx("Select an airport to search with your dates.")}</p>
              </div>
            </div>
            <div className="airport-gallery">
              {counters.map(([code, city, image]) => (
                <button
                  type="submit"
                  form="rental-search"
                  data-airport={code}
                  key={code}
                  className="airport-postcard"
                >
                  <img src={`/images/destinations/${image}.webp`} alt="" />
                  <div>
                    <span>
                      <b>{tx(city)}</b>
                      <small>
                        {tx(rentalCounter(code)?.label)} ({code})
                      </small>
                    </span>
                    <ArrowUpRight size={23} />
                  </div>
                </button>
              ))}
            </div>
          </section>
        )}
      </div>
    </>
  );
}
