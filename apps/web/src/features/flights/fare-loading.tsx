import { useCopy } from "#copy";
import { CabinSeat, Clock, Coins, Plane, SlidersHorizontal } from "@/components/icons";
import { queryValue, type SearchQuery } from "@/lib/search";
import { searchProduct } from "@/lib/products";
import "./fare-loading.css";

// Sizes come from the actual fare containers, including the mobile price
// column and the perforation. These are silhouettes, never selectable offers.
function Line({ shape }: { shape: string }) {
  return <i className={`fare-blank blank-${shape}`} />;
}

function Endpoint({ code }: { code: string }) {
  return (
    <div className="fare-endpoint">
      <div>
        <Line shape="time" />
        {/^[A-Z]{3}$/.test(code) && <b>{code}</b>}
      </div>
      <Line shape="date" />
    </div>
  );
}

function Leg({ from, to }: { from: string; to: string }) {
  return (
    <li>
      <Endpoint code={from} />
      <div className="fare-track">
        <Line shape="duration" />
        <span className="fare-line">
          <i />
          <span className="fare-aircraft">
            <Plane size={18} />
          </span>
          <i />
        </span>
        <Line shape="stops" />
      </div>
      <Endpoint code={to} />
    </li>
  );
}

export function FareLoading({ query }: { query: SearchQuery }) {
  const tx = useCopy();
  const from = queryValue(query, "origin").toUpperCase();
  const to = queryValue(query, "destination").toUpperCase();
  const round = queryValue(query, "journey") === "round-trip";
  const sort = queryValue(query, "sort") || "recommended";
  const choices = [
    { key: "recommended", title: "Recommended", Icon: SlidersHorizontal },
    { key: "price", title: "Cheapest", Icon: Coins },
    { key: "duration", title: "Fastest", Icon: Clock },
  ];
  return (
    <div className="fare-loading">
      <div className="results-head">
        <h2 className="section-title" id="result-count">
          <span role="status">
            {tx("Loading fares")}
            <span className="fare-loading-dots" aria-hidden>
              <i />
              <i />
              <i />
            </span>
          </span>
        </h2>
        <p>{tx(searchProduct("flights").copy.resultsNote)}</p>
      </div>
      <div aria-busy="true" aria-hidden="true" inert>
        <div className="fare-choices">
          {choices.map(({ key, title, Icon }) => (
            <div key={key} aria-current={sort === key || undefined} className="fare-choice-loading">
              <Icon size={19} />
              <span>
                <b>{tx(title)}</b>
                <small>{key === "recommended" ? tx("Supplier order") : <Line shape={key} />}</small>
              </span>
            </div>
          ))}
        </div>
        <div className="result-list">
          {[0, 1, 2].map((index) => (
            <div className="result-row flight" key={index}>
              <div className="result-body">
                <div className="carrier">
                  <Line shape="logo" />
                  <div className="blank-airline">
                    <Line shape="name" />
                    <Line shape="number" />
                  </div>
                  <div className="fare-cabin">
                    <CabinSeat size={17} />
                    <Line shape="cabin" />
                  </div>
                </div>
                <ol className="fare-itinerary">
                  <Leg from={from} to={to} />
                  {round && <Leg from={to} to={from} />}
                </ol>
                <div className="fare-policy blank-policy">
                  <Line shape="terms" />
                  <Line shape="fee" />
                  <Line shape="details" />
                </div>
              </div>
              <div className="result-price">
                <div className="blank-total">
                  <Line shape="party" />
                  <Line shape="amount" />
                  <Line shape="taxes" />
                </div>
                <Line shape="action" />
              </div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}

// The initial discovery page has no selected route or fare list yet.
export function FeaturedLoading() {
  const tx = useCopy();
  return (
    <div className="route-board fare-loading">
      <div className="journey-heading">
        <div>
          <h2>{tx("Popular routes")}</h2>
          <p role="status">{tx("Loading fares")}</p>
        </div>
      </div>
      <div className="route-catalog" aria-hidden="true" inert>
        {Array.from({ length: 6 }, (_, index) => (
          <div key={index} className="route-option">
            <Line shape="photo" />
            <span>
              <Line shape="name" />
              <Line shape="number" />
            </span>
            <Line shape="price" />
            <Line shape="arrow" />
          </div>
        ))}
      </div>
    </div>
  );
}
