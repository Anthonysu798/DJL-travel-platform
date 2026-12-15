import { describe, expect, it } from "vitest";
import { useState, type FormEvent } from "react";
import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { FieldError, invalidProps, useFieldErrors, type FieldRules } from "./form-validation";

describe("invalidProps", () => {
  it("leaves a valid control untouched", () => {
    expect(invalidProps("email")).toEqual({ "aria-invalid": undefined, "aria-describedby": undefined });
  });
  it("marks an invalid control and links its message after any hint", () => {
    expect(invalidProps("email", "Enter your email.", "email-hint")).toEqual({
      "aria-invalid": true,
      "aria-describedby": "email-hint email-error",
    });
  });
  it("keeps only the hint when there is no error", () => {
    expect(invalidProps("email", undefined, "email-hint")).toEqual({ "aria-invalid": undefined, "aria-describedby": "email-hint" });
  });
});

const baseRules: FieldRules = {
  name: { missing: "Enter your full name." },
  email: { email: "Enter an email like name@example.com." },
  password: { check: (value) => value.length < 15 ? `Use at least 15 characters: ${15 - value.length} more to go.` : undefined },
};

function Harness({ initialRules = baseRules }: { initialRules?: FieldRules }) {
  const [rules, setRules] = useState(initialRules);
  const { errors, validate, recheck } = useFieldErrors(rules);
  const [valid, setValid] = useState<boolean | null>(null);
  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setValid(validate(event.currentTarget));
  }
  return <form noValidate onSubmit={submit} onInput={recheck}>
    <label htmlFor="name">Name</label>
    <input id="name" name="name" required {...invalidProps("name", errors.name, "name-hint")} />
    <span id="name-hint">As on your ID</span>
    <FieldError id="name" message={errors.name} />
    <label htmlFor="email">Email</label>
    <input id="email" name="email" type="email" {...invalidProps("email", errors.email)} />
    <FieldError id="email" message={errors.email} />
    <label htmlFor="password">Password</label>
    <input id="password" name="password" type="password" required {...invalidProps("password", errors.password)} />
    <FieldError id="password" message={errors.password} />
    <label htmlFor="notes">Notes</label>
    <textarea id="notes" name="notes" />
    <input name="locked" required disabled aria-label="Locked" />
    <input name="secret" type="hidden" required />
    <input required aria-label="Unnamed" />
    <button type="submit">Save</button>
    <button type="button" onClick={() => setRules({ ...rules, name: { missing: "Name, please." } })}>Change rules</button>
    <output aria-label="Result">{valid === null ? "" : valid ? "valid" : "invalid"}</output>
  </form>;
}

const errorText = (id: string) => document.getElementById(`${id}-error`)?.textContent ?? null;

describe("useFieldErrors", () => {
  it("shows each problem under its field, rule copy first, the default otherwise", async () => {
    const user = userEvent.setup();
    render(<Harness initialRules={{ ...baseRules, password: {} }} />);
    await user.click(screen.getByRole("button", { name: "Save" }));
    expect(errorText("name")).toBe("Enter your full name.");
    expect(errorText("password")).toBe("Fill in this field.");
    expect(errorText("email")).toBeNull();
    expect(screen.getByLabelText("Result")).toHaveTextContent("invalid");
  });

  it("focuses the first invalid control in DOM order and links its message", async () => {
    const user = userEvent.setup();
    render(<Harness />);
    await user.type(screen.getByLabelText("Email"), "not-an-email");
    await user.click(screen.getByRole("button", { name: "Save" }));
    const name = screen.getByLabelText("Name");
    await waitFor(() => expect(name).toHaveFocus());
    expect(name).toHaveAttribute("aria-invalid", "true");
    expect(name).toHaveAttribute("aria-describedby", "name-hint name-error");
    expect(screen.getByLabelText("Email")).toHaveAttribute("aria-describedby", "email-error");
    expect(errorText("email")).toBe("Enter an email like name@example.com.");
    expect(screen.getAllByRole("alert").length).toBeGreaterThanOrEqual(2);
  });

  it("runs check() only for a filled, natively valid value", async () => {
    const user = userEvent.setup();
    render(<Harness />);
    await user.type(screen.getByLabelText("Name"), "Avery Traveler");
    await user.click(screen.getByRole("button", { name: "Save" }));
    expect(errorText("password")).toBe("Fill in this field.");
    await user.type(screen.getByLabelText("Password"), "short pass");
    await user.click(screen.getByRole("button", { name: "Save" }));
    expect(errorText("password")).toBe("Use at least 15 characters: 5 more to go.");
  });

  it("rejects whitespace-only required text", async () => {
    const user = userEvent.setup();
    render(<Harness />);
    await user.type(screen.getByLabelText("Name"), "    ");
    await user.type(screen.getByLabelText("Password"), "a long enough passphrase");
    await user.click(screen.getByRole("button", { name: "Save" }));
    expect(errorText("name")).toBe("Enter your full name.");
  });

  it("skips disabled, hidden and unnamed controls and reports a valid form", async () => {
    const user = userEvent.setup();
    render(<Harness />);
    await user.type(screen.getByLabelText("Name"), "Avery Traveler");
    await user.type(screen.getByLabelText("Password"), "a long enough passphrase");
    await user.click(screen.getByRole("button", { name: "Save" }));
    expect(screen.getByLabelText("Result")).toHaveTextContent("valid");
    expect(screen.queryAllByRole("alert")).toHaveLength(0);
  });

  it("rechecks only fields already in error, clearing or updating them as the value changes", async () => {
    const user = userEvent.setup();
    render(<Harness />);
    await user.click(screen.getByRole("button", { name: "Save" }));
    expect(errorText("password")).toBe("Fill in this field.");
    await user.type(screen.getByLabelText("Password"), "abc");
    expect(errorText("password")).toBe("Use at least 15 characters: 12 more to go.");
    await user.type(screen.getByLabelText("Email"), "bad");
    expect(errorText("email")).toBeNull();
    await user.type(screen.getByLabelText("Name"), "A");
    await waitFor(() => expect(errorText("name")).toBeNull());
    expect(screen.getByLabelText("Name")).not.toHaveAttribute("aria-invalid");
  });

  it("applies changed rules on the next validate", async () => {
    const user = userEvent.setup();
    render(<Harness />);
    await user.click(screen.getByRole("button", { name: "Change rules" }));
    await user.click(screen.getByRole("button", { name: "Save" }));
    expect(errorText("name")).toBe("Name, please.");
  });
});
