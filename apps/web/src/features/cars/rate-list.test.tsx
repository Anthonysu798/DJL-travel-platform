import { afterEach, expect, it, vi } from "vitest";
import { cleanup, render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import type { RentalRate } from "@contract";
import { RateList } from "./rate-list";

vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh:vi.fn() }) }));
afterEach(cleanup);
const base: RentalRate = {
  supplier:"Synthetic rentals", vehicle:"Test car", category:"economy", transmission:"automatic",
  seats:5, currency:"GBP", totalMinor:10134, paymentType:"postpaid", rateKey:"internal-handle",
};
const rates: RentalRate[] = [
  {...base,paymentType:"prepaid",rateKey:"unexpected-prepay"},
  {...base,paymentType:"guarantee",rateKey:"unexpected-card"},
  {...base,rateKey:undefined},
  {...base,rateKey:" "},
  {...base,rateKey:"zero-price",totalMinor:0},
  base,
];

for (const signedIn of [true,false]) {
  it(`only a valid counter rate can offer to reserve, signedIn=${signedIn}`,async()=>{
    const user = userEvent.setup();
    render(<RateList rates={rates} title="Sample rates" signedIn={signedIn} returnPath="/cars" allowReservation />);
    expect(screen.getAllByText("Comparison only")).toHaveLength(5);
    const rows = screen.getAllByRole("article");
    expect(rows).toHaveLength(6);
    expect(within(rows[0]).getByText("Pay at the counter")).toBeInTheDocument();
    expect(screen.getAllByText(signedIn?"Check final price":"Sign in to reserve")).toHaveLength(1);
    await user.click(screen.getByRole("button",{name:"Reservable only"}));
    expect(screen.getAllByRole("article")).toHaveLength(1);
    expect(screen.queryByText("Card guarantee")).toBeNull();
    expect(screen.queryByText("Prepaid")).toBeNull();
  });
}
it("a comparison-only build exposes no reservation filters or actions",()=>{
  render(<RateList rates={rates} title="Sample rates" signedIn returnPath="/cars" />);
  expect(screen.queryByText("Reservable only")).toBeNull();
  expect(screen.queryByText("Check final price")).toBeNull();
  expect(screen.getAllByText("Comparison only")).toHaveLength(6);
});

it("malformed totals or currencies never start a counter reservation", () => {
  const invalid = [
    { ...base, rateKey: "bad-currency", currency: "?" },
    { ...base, rateKey: "lowercase", currency: "usd" },
    { ...base, rateKey: "negative", totalMinor: -1 },
    { ...base, rateKey: "fraction", totalMinor: 0.5 },
  ];
  render(<RateList rates={invalid} title="Rates" signedIn returnPath="/cars" allowReservation />);
  expect(screen.queryByText("Check final price")).toBeNull();
  expect(screen.getAllByText("Unavailable")).toHaveLength(4);
});

import { ReserveRental } from "./reserve-rental";
import type { RentalReservation } from "@contract";

const example: RentalReservation={
  id:"fixture",supplier:"Local rental",vehicle:"Compact",age:30,residence:"CA",location:"Terminal",
  pickupDate:"2027-02-06",dropoffDate:"2027-02-08",totalMinor:10134,currency:"GBP",
  terms:["Return · Terminal"],freeCancellation:true,status:"quoted",expiresAt:"2099-02-01T10:00:00Z",
};

for(const instant of ["2000-01-01T10:00:00Z","malformed"]) {
  it("an expired or invalid deadline keeps the driver form closed: "+instant,()=>{
    render(<ReserveRental initial={{...example,expiresAt:instant}} />);
    expect(screen.queryByText("Reserve car")).toBeNull();
    expect(screen.getByRole("alert")).toHaveTextContent(/offer expired/i);
    expect(screen.getByRole("link",{name:"Change search"})).toHaveAttribute("href","/cars");
  });
}
