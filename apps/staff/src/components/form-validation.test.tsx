import { describe, expect, it } from "vitest";
import { render, screen } from "@testing-library/react";
import { FieldMessage, ValidationScope, useValidation } from "./form-validation";

function Probe() {
  const v = useValidation();
  return <input aria-label="Alias" {...v.control("alias", { missing: "Enter your staff alias." })} required />;
}

describe("staff field validation", () => {
  it("marks the control and renders the message for an error in scope", () => {
    render(<ValidationScope errors={{ alias: "Enter your staff alias." }}><Probe /><FieldMessage id="alias" /></ValidationScope>);
    const input = screen.getByLabelText("Alias");
    expect(input).toHaveAttribute("aria-invalid", "true");
    expect(input).toHaveAttribute("aria-describedby", "alias-error");
    expect(input).toHaveAttribute("data-missing", "Enter your staff alias.");
    expect(screen.getByRole("alert")).toHaveTextContent("Enter your staff alias.");
  });
  it("renders nothing without an error", () => {
    render(<ValidationScope errors={{}}><Probe /><FieldMessage id="alias" /></ValidationScope>);
    expect(screen.getByLabelText("Alias")).not.toHaveAttribute("aria-invalid");
    expect(screen.queryByRole("alert")).toBeNull();
  });
});
