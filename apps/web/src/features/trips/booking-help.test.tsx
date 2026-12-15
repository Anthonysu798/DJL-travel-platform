import { cleanup, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, expect, it } from "vitest";
import { trip } from "@/test/fixtures";
import { BookingQuestions, receiptTopic } from "./booking-help";

afterEach(cleanup);
it("answers refund questions without a remote channel or state-changing controls", async () => {
  const user=userEvent.setup();
  render(<BookingQuestions />);
  expect(document.querySelectorAll("summary")).toHaveLength(6);
  const refund = screen.getByText("My refund hasn’t arrived");
  await user.click(refund);
  expect(screen.getByText(/compare the amount and currency/)).toBeVisible();
  expect(document.querySelector('a[href^="tel:"],a[href^="mailto:"],button,form')).toBeNull();
  expect(screen.queryByText(/agent|chat now|boarding pass/i)).toBeNull();
});

it("matches receipt help to the server's booking state", () => {
  expect(receiptTopic(trip("car", {status:"confirmed"})).title).toBe("Return a rental car");
  expect(receiptTopic(trip("flight",{status:"ticketed"})).title).toBe("Check in for a flight");
  expect(receiptTopic(trip("flight",{status:"pending"})).title).toBe("Check a pending status");
  expect(receiptTopic(trip("flight",{status:"cancelled",details:{refundStatus:"pending"}})).title).toBe("My refund hasn’t arrived");
  expect(receiptTopic(trip("hotel",{status:"confirmed"})).title).toBe("Find a receipt");
});
