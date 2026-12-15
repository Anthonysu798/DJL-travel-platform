import { beforeEach, describe, expect, it, vi } from "vitest";
import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

const mocks = vi.hoisted(() => ({
  passkeyProof: vi.fn(),
  enrollPasskey: vi.fn(),
  signIn: vi.fn(),
}));
vi.mock("@/lib/passkey", () => ({
  passkeyProof: mocks.passkeyProof,
  enrollPasskey: mocks.enrollPasskey,
  passkeyError: (error: unknown) => (error instanceof Error ? error.message : "Passkey verification could not be completed."),
}));
vi.mock("@/lib/http", () => ({ client: { signIn: mocks.signIn, signOut: vi.fn() } }));

import { StaffLogin } from "./session-controls";

const signInButton = () => screen.getByRole("button", { name: "Sign in with passkey" });

describe("StaffLogin validation", () => {
  beforeEach(() => {
    mocks.passkeyProof.mockReset();
    mocks.enrollPasskey.mockReset();
    mocks.signIn.mockReset();
  });

  it("keeps the browser bubble off and shows an inline message on an empty submit", async () => {
    const user = userEvent.setup();
    const { container } = render(<StaffLogin />);
    expect(container.querySelector("form")).toHaveAttribute("novalidate");
    expect(screen.getByRole("heading", { name: "Staff sign-in" })).toBeInTheDocument();
    await user.click(signInButton());
    const alias = screen.getByLabelText("Staff alias");
    expect(await screen.findByRole("alert")).toHaveTextContent("Enter your staff alias.");
    expect(alias).toHaveAttribute("aria-invalid", "true");
    expect(alias).toHaveAttribute("aria-describedby", "sign-in-staff-alias-error");
    await waitFor(() => expect(alias).toHaveFocus());
    expect(mocks.passkeyProof).not.toHaveBeenCalled();
  });

  it("explains the minimum length, then clears the message once fixed", async () => {
    const user = userEvent.setup();
    render(<StaffLogin />);
    const alias = screen.getByLabelText("Staff alias");
    await user.type(alias, "su");
    await user.click(signInButton());
    expect(await screen.findByRole("alert")).toHaveTextContent("Staff aliases are at least 3 characters.");
    await user.type(alias, "p");
    await waitFor(() => expect(screen.queryByRole("alert")).toBeNull());
    expect(alias).not.toHaveAttribute("aria-invalid");
  });

  it("asks for a passkey only with a valid alias and shows a failure as one alert", async () => {
    mocks.passkeyProof.mockRejectedValue(new Error("Passkey verification was cancelled."));
    const user = userEvent.setup();
    render(<StaffLogin />);
    await user.type(screen.getByLabelText("Staff alias"), "  support  ");
    await user.click(signInButton());
    await waitFor(() => expect(mocks.passkeyProof).toHaveBeenCalledWith({ purpose: "sign_in", alias: "support" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("Passkey verification was cancelled.");
    expect(screen.getAllByRole("alert")).toHaveLength(1);
    expect(mocks.signIn).not.toHaveBeenCalled();
  });

  it("switches to enrollment, requires the recovery code and clears it after an attempt", async () => {
    mocks.enrollPasskey.mockResolvedValue(undefined);
    const user = userEvent.setup();
    render(<StaffLogin />);
    await user.click(screen.getByRole("button", { name: "Register or recover a passkey" }));
    expect(screen.getByRole("heading", { name: "Register a staff passkey" })).toBeInTheDocument();
    await user.type(screen.getByLabelText("Staff alias"), "support");
    await user.click(screen.getByRole("button", { name: "Register passkey" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("Enter the recovery code from your local operator.");
    expect(mocks.enrollPasskey).not.toHaveBeenCalled();

    const code = screen.getByLabelText("Local recovery code");
    await user.type(code, "synthetic-code");
    await user.click(screen.getByRole("button", { name: "Register passkey" }));
    await waitFor(() => expect(mocks.enrollPasskey).toHaveBeenCalledWith("support", "synthetic-code"));
    expect(await screen.findByText("Passkey registered. Sign in to continue.")).toBeInTheDocument();
    expect(screen.queryByLabelText("Local recovery code")).toBeNull();
    expect(signInButton()).toBeEnabled();
  });

  it("clears the recovery code even when enrollment fails", async () => {
    mocks.enrollPasskey.mockRejectedValue(new Error("Use a modern browser and passkey provider to enroll this account."));
    const user = userEvent.setup();
    render(<StaffLogin />);
    await user.click(screen.getByRole("button", { name: "Register or recover a passkey" }));
    await user.type(screen.getByLabelText("Staff alias"), "support");
    await user.type(screen.getByLabelText("Local recovery code"), "synthetic-code");
    await user.click(screen.getByRole("button", { name: "Register passkey" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("Use a modern browser");
    expect(screen.getByLabelText("Local recovery code")).toHaveValue("");
  });
});
