import { fireEvent, render, screen } from "@testing-library/react";
import { afterEach, expect, it, vi } from "vitest";
import { offer } from "@/test/fixtures";
import { FarePolicy } from "./fare-policy";

const deadlineAt = "2030-05-04T14:30:00.000Z";
function sample() {
  const item = offer("flight", { terms: "Refundable before departure less a USD 40.00 airline fee." });
  return {
    ...item,
    details: {
      ...item.details,
      departureAt: deadlineAt,
      cancellation: { tier: "fee", feeMinor: 4000, deadlineAt },
      baggage: "Cabin bag",
    },
  };
}
afterEach(() => vi.useRealTimers());

it("shows the supplier fee before expanding the terms and baggage", async () => {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(Date.parse(deadlineAt) - 60000);
  const item = sample();
  render(<FarePolicy offer={item} />);
  expect(screen.getByText("Refundable")).toBeVisible();
  expect(screen.getByText(/USD\s40.00 fee before departure/)).toBeVisible();
  fireEvent.click(screen.getByText("Fare details"));
  expect(await screen.findByText("Cabin bag")).toBeVisible();
  expect(screen.getByText(item.terms)).toBeVisible();
  expect(screen.getByText(/Cancellation deadline:/)).toBeVisible();
});

it("drops the old fee and refund promise when restored at the deadline", () => {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(Date.parse(deadlineAt));
  render(<FarePolicy offer={sample()} />);
  expect(screen.queryByText("Refundable")).toBeNull();
  expect(screen.queryByText(/40.00/)).toBeNull();
  expect(screen.getByText(/deadline has passed/)).toBeVisible();
});

it("does not infer a fee or refund promise for a nonrefundable fare", () => {
  const item = offer("flight", { capabilities: ["book"], details: { cancellation: { tier: "none" } } });
  render(<FarePolicy offer={item} />);
  expect(screen.getByText("Nonrefundable")).toBeVisible();
  expect(screen.queryByText(/fee/i)).toBeNull();
});

it("distinguishes a free window from a paid cancellation", async () => {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(Date.parse(deadlineAt) - 60000);
  const item = sample();
  render(
    <FarePolicy
      offer={{
        ...item,
        terms: "Free cancellation before departure.",
        details: { ...item.details, cancellation: { tier: "free", deadlineAt, feeMinor: 0 } },
      }}
    />,
  );
  expect(screen.getByText("Free cancellation")).toBeVisible();
  expect(screen.queryByText(/USD/)).toBeNull();
});

it("keeps the marketing numbers and the connection attached to the same leg", async () => {
  const item = offer("flight", {
    details: {
      segments: [
        {
          origin: "YYZ",
          destination: "LHR",
          stops: 1,
          flights: [
            { carrier: "TP", number: "256", origin: "YYZ", destination: "LIS" },
            { carrier: "TP", number: "1356", origin: "LIS", destination: "LHR" },
          ],
        },
      ],
    },
  });
  render(<FarePolicy offer={item} />);
  fireEvent.click(screen.getByText("Fare details"));
  expect(await screen.findByText("TP 256 · YYZ → LIS")).toBeVisible();
  expect(screen.getByText("TP 1356 · LIS → LHR")).toBeVisible();
});
