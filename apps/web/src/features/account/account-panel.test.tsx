import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { act, fireEvent, render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

const refresh = vi.fn();
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh }) }));
const saveAccount = vi.fn();
const signInWithPassword = vi.fn();
const createTraveler = vi.fn();
vi.mock("@/lib/http", async (original) => ({
  ...(await original<typeof import("@/lib/http")>()),
  client: {
    saveAccount: (...args: unknown[]) => saveAccount(...args),
    signInWithPassword: (...args: unknown[]) => signInWithPassword(...args),
    createTraveler: (...args: unknown[]) => createTraveler(...args),
  },
}));

import { AuthScreen, TravelerDetailsForm, authErrorMessage, savedEmailMax, savedEmailPattern, savedNameMax } from "./account-panel";
import { ApiError } from "@/lib/http";
import { accountTitles, accountView, authMode, documentTitle } from "./account-title";

// Radix Checkbox measures itself; jsdom has no ResizeObserver.
const scope = globalThis as { ResizeObserver?: unknown };
scope.ResizeObserver ??= class { observe() {} unobserve() {} disconnect() {} };

beforeEach(() => {
  saveAccount.mockReset().mockImplementation(async (body: unknown) => body);
  refresh.mockReset();
});

describe("account titles", () => {
  it("gives the dashboard, sign-in and create-account states distinct titles", () => {
    expect(new Set(Object.values(accountTitles)).size).toBe(3);
    expect(accountView(true, "create")).toBe("dashboard");
    expect(accountView(false, "create")).toBe("create");
    expect(accountView(false, "")).toBe("signin");
    expect(accountView(false, "anything")).toBe("signin");
    expect(authMode("create")).toBe("create");
    expect(documentTitle("create")).toBe("Create an account | DJL Travel");
  });

  it("retitles the document when the traveler switches tabs, and leaves the server title on first render", async () => {
    const user = userEvent.setup();
    document.title = "Sign in | DJL Travel (server)";
    render(<AuthScreen next={null} initialMode="signin" />);
    expect(document.title).toBe("Sign in | DJL Travel (server)");
    await user.click(screen.getByRole("tab", { name: "Create account" }));
    await waitFor(() => expect(document.title).toBe("Create an account | DJL Travel"));
    await user.click(screen.getByRole("tab", { name: "Sign in" }));
    await waitFor(() => expect(document.title).toBe("Sign in | DJL Travel"));
  });
});

const nameField = () => screen.getByLabelText("Full name") as HTMLInputElement;
const emailField = () => screen.getByLabelText("Email") as HTMLInputElement;
const consentBox = () => screen.getByRole("checkbox", { name: "Save these details for future checkouts" });
const saveButton = () => screen.getByRole("button", { name: "Save changes" });
const errorFor = (id: string) => document.getElementById(`${id}-error`)?.textContent ?? null;

describe("saved traveler details", () => {
  it("caps name at 90 and email at 254 characters, matching the server", () => {
    render(<TravelerDetailsForm saved={null} />);
    expect(savedNameMax).toBe(90);
    expect(savedEmailMax).toBe(254);
    expect(nameField().maxLength).toBe(90);
    expect(emailField().maxLength).toBe(254);
  });

  it("requires both name and email once consent is ticked and does not call the API until they are filled", async () => {
    const user = userEvent.setup();
    render(<TravelerDetailsForm saved={null} />);
    expect(nameField().required).toBe(false);
    await user.click(consentBox());
    expect(nameField().required).toBe(true);
    expect(emailField().required).toBe(true);
    await user.click(saveButton());
    expect(errorFor("account-name")).toBe("Enter your full name to save your details.");
    expect(errorFor("account-email")).toBe("Enter your email address to save your details.");
    await waitFor(() => expect(nameField()).toHaveFocus());
    expect(saveAccount).not.toHaveBeenCalled();

    await user.type(nameField(), "Avery Traveler");
    await user.click(saveButton());
    await waitFor(() => expect(errorFor("account-name")).toBeNull());
    expect(errorFor("account-email")).toBe("Enter your email address to save your details.");
    expect(saveAccount).not.toHaveBeenCalled();
  });

  it("never offers to leave the email blank", async () => {
    const user = userEvent.setup();
    render(<TravelerDetailsForm saved={null} />);
    await user.click(consentBox());
    await user.type(nameField(), "Avery Traveler");
    await user.type(emailField(), "not-an-email");
    await user.click(saveButton());
    expect(errorFor("account-email")).toBe("Enter an email address like name@example.com.");
    expect(document.body.textContent).not.toMatch(/leave it blank/i);
    expect(saveAccount).not.toHaveBeenCalled();
  });

  it("applies the server's email shape after trimming: a dotless domain is refused, a padded address is accepted", async () => {
    expect(savedEmailPattern.test("avery@example")).toBe(false);
    expect(savedEmailPattern.test("avery@example.")).toBe(false);
    expect(savedEmailPattern.test("a@b@example.test")).toBe(false);
    expect(savedEmailPattern.test("avery@mail.example.test")).toBe(true);
    const user = userEvent.setup();
    render(<TravelerDetailsForm saved={null} />);
    await user.click(consentBox());
    await user.type(nameField(), "Avery Traveler");
    await user.type(emailField(), "avery@example");
    await user.click(saveButton());
    expect(errorFor("account-email")).toBe("Enter a valid email address.");
    expect(emailField()).toHaveAttribute("aria-invalid", "true");
    expect(saveAccount).not.toHaveBeenCalled();
    await user.clear(emailField());
    await user.type(emailField(), " avery@example.test ");
    await waitFor(() => expect(errorFor("account-email")).toBeNull());
    await user.click(saveButton());
    await waitFor(() => expect(saveAccount).toHaveBeenCalledWith({ saved: true, name: "Avery Traveler", email: "avery@example.test" }));
  });

  it("shows the server's 400 INVALID_DETAILS email refusal on the email field, not as a page notice", async () => {
    saveAccount.mockRejectedValueOnce(new ApiError(400, "INVALID_DETAILS", "Enter a valid email address."));
    const user = userEvent.setup();
    render(<TravelerDetailsForm saved={null} />);
    await user.click(consentBox());
    await user.type(nameField(), "Avery Traveler");
    await user.type(emailField(), "avery@example.test");
    await user.click(saveButton());
    await waitFor(() => expect(errorFor("account-email")).toBe("Enter a valid email address."));
    expect(emailField()).toHaveAttribute("aria-invalid", "true");
    expect(screen.getAllByRole("alert").every((node) => node.id === "account-email-error")).toBe(true);
  });

  it("keeps other server refusals as a page notice", async () => {
    saveAccount.mockRejectedValueOnce(new ApiError(400, "INVALID_DETAILS", "Enter a name of up to 254 characters."));
    const user = userEvent.setup();
    render(<TravelerDetailsForm saved={null} />);
    await user.click(consentBox());
    await user.type(nameField(), "Avery Traveler");
    await user.type(emailField(), "avery@example.test");
    await user.click(saveButton());
    expect(await screen.findByText("Enter a name of up to 254 characters.")).toBeInTheDocument();
    expect(errorFor("account-email")).toBeNull();
  });

  it("rejects a one-letter or whitespace-only name", async () => {
    const user = userEvent.setup();
    render(<TravelerDetailsForm saved={null} />);
    await user.click(consentBox());
    await user.type(emailField(), "avery@example.test");
    await user.type(nameField(), "A");
    await user.click(saveButton());
    expect(errorFor("account-name")).toBe("Enter your full name as it appears on your ID.");
    await user.clear(nameField());
    await user.type(nameField(), "   ");
    await user.click(saveButton());
    expect(errorFor("account-name")).toBe("Enter your full name to save your details.");
    expect(saveAccount).not.toHaveBeenCalled();
  });

  // PM decision 40: the mobile app refuses hidden characters in a saved name with this wording; the web now does too.
  it("refuses line breaks and hidden characters in the name with the mobile wording, before calling the API", async () => {
    for (const name of ["Avery\u200bTraveler", "Avery\tTraveler", "Avery\u202eTraveler"]) {
      const view = render(<TravelerDetailsForm saved={null} />);
      const user = userEvent.setup();
      await user.click(consentBox());
      await user.type(emailField(), "avery@example.test");
      fireEvent.change(nameField(), { target: { value: name } });
      await user.click(saveButton());
      expect(errorFor("account-name")).toBe("Remove line breaks and hidden characters from the name.");
      view.unmount();
    }
    expect(saveAccount).not.toHaveBeenCalled();
  });

  it("saves trimmed name and email with consent", async () => {
    const user = userEvent.setup();
    render(<TravelerDetailsForm saved={null} />);
    await user.click(consentBox());
    await user.type(nameField(), "  Avery Traveler ");
    await user.type(emailField(), "avery@example.test");
    await user.click(saveButton());
    await waitFor(() => expect(saveAccount).toHaveBeenCalledWith({ saved: true, name: "Avery Traveler", email: "avery@example.test" }));
    expect(await screen.findByRole("status")).toHaveTextContent("Traveler details saved.");
    expect(refresh).toHaveBeenCalled();
  });

  it("clears saved details without requiring any field when consent is unticked", async () => {
    const user = userEvent.setup();
    render(<TravelerDetailsForm saved={{ saved: true, name: "Avery Traveler", email: "avery@example.test" }} />);
    expect(consentBox()).toHaveAttribute("aria-checked", "true");
    await user.clear(nameField());
    await user.clear(emailField());
    await user.click(consentBox());
    expect(nameField().required).toBe(false);
    await user.click(saveButton());
    await waitFor(() => expect(saveAccount).toHaveBeenCalledWith({ saved: false }));
    expect(await screen.findByRole("status")).toHaveTextContent("Saved traveler details cleared.");
  });

  it("drops field errors when consent is unticked", async () => {
    const user = userEvent.setup();
    render(<TravelerDetailsForm saved={null} />);
    await user.click(consentBox());
    await user.click(saveButton());
    expect(errorFor("account-name")).not.toBeNull();
    await user.click(consentBox());
    await waitFor(() => expect(errorFor("account-name")).toBeNull());
    expect(nameField()).not.toHaveAttribute("aria-invalid");
  });
});

describe("sign-in lockout and rate limits honour Retry-After", () => {
  const advance = async (ms: number) => { await act(async () => { await vi.advanceTimersByTimeAsync(ms); }); };
  const signInButton = () => screen.getByRole("button", { name: "Sign in with email" });
  async function signIn(user: ReturnType<typeof userEvent.setup>) {
    await user.type(screen.getByLabelText("Email"), "traveler@example.test");
    await user.type(screen.getByLabelText("Password"), "synthetic-password-123");
    await user.click(signInButton());
  }

  beforeEach(() => { signInWithPassword.mockReset(); createTraveler.mockReset(); });
  afterEach(() => vi.useRealTimers());

  // PM decision 62: with Retry-After the lock notice reads "Too many attempts." and the countdown alone gives the time.
  it("words a TOO_MANY_ATTEMPTS lock from Retry-After instead of a fixed 15 minutes, and holds the submit until it ends", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    signInWithPassword.mockRejectedValueOnce(new ApiError(429, "TOO_MANY_ATTEMPTS", "Too many attempts. Wait 15 minutes, then try again.", { retryAfter: 125 }));
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    render(<AuthScreen next={null} initialMode="signin" />);
    await signIn(user);
    const alert = await screen.findByRole("alert");
    expect(alert).toHaveTextContent(/^Too many attempts\.$/);
    expect(alert).not.toHaveTextContent(/15 minutes|paused|sign-in attempts/);
    expect(screen.getByText("Try again in 3 minutes.")).toBeInTheDocument();
    expect(signInButton()).toBeDisabled();
    expect(signInButton()).toHaveAttribute("aria-describedby", "signin-retry");
    await advance(10_000);
    expect(screen.getByText("Try again in 115 seconds.")).toBeInTheDocument();
    await advance(115_000);
    expect(screen.queryByText(/Try again in/)).toBeNull();
    expect(signInButton()).toBeEnabled();
    // The lock notice goes with the countdown: no "paused" message next to a working button.
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.queryByText(/Password sign-in is paused/)).toBeNull();
  });

  // PM decision 53: a throttled sign-in (RATE_LIMITED with Retry-After) says "Too many attempts." and the countdown alone
  // gives the time; both go when the wait ends.
  it("words a RATE_LIMITED refusal with Retry-After as \"Too many attempts.\" beside the countdown", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    signInWithPassword.mockRejectedValueOnce(new ApiError(429, "RATE_LIMITED", "Too many requests. Try again in 3 seconds.", { retryAfter: 3 }));
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    render(<AuthScreen next={null} initialMode="signin" />);
    await signIn(user);
    expect(await screen.findByRole("alert")).toHaveTextContent(/^Too many attempts\.$/);
    expect(screen.getByText("Try again in 3 seconds.")).toBeInTheDocument();
    expect(signInButton()).toBeDisabled();
    await advance(3_000);
    expect(screen.queryByRole("alert")).toBeNull();
    expect(signInButton()).toBeEnabled();
  });

  it("announces the pause once in a polite live region, while the visible countdown ticks silently", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    signInWithPassword.mockRejectedValueOnce(new ApiError(429, "TOO_MANY_ATTEMPTS", "Too many attempts.", { retryAfter: 30 }));
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    render(<AuthScreen next={null} initialMode="signin" />);
    const live = document.querySelector<HTMLElement>("[data-slot='retry-announcement']")!;
    // The region is in the page before the wait starts, so screen readers pick up its first change.
    expect(live).toHaveAttribute("aria-live", "polite");
    expect(live.textContent).toBe("");
    await signIn(user);
    await screen.findByText("Try again in 30 seconds.");
    expect(live.textContent).toBe("Retry paused. Try again in 30 seconds.");
    // The visible line is not a live region; the announcement text does not change as it ticks.
    expect(screen.getByText("Try again in 30 seconds.").closest("[aria-live]")).toBeNull();
    const seen = new Set<string>();
    const observer = new MutationObserver(() => seen.add(live.textContent ?? ""));
    observer.observe(live, { childList: true, characterData: true, subtree: true });
    await advance(10_000);
    expect(screen.getByText("Try again in 20 seconds.")).toBeInTheDocument();
    expect(live.textContent).toBe("Retry paused. Try again in 30 seconds.");
    expect(seen.size).toBe(0);
    await advance(20_000);
    observer.disconnect();
    expect(live.textContent).toBe("");
    expect(signInButton()).toBeEnabled();
  });

  it("keeps a refusal notice that has no wait (nothing to clear it)", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    signInWithPassword.mockRejectedValueOnce(new ApiError(401, "INVALID_CREDENTIALS", "Email or password is incorrect."));
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    render(<AuthScreen next={null} initialMode="signin" />);
    await signIn(user);
    expect(await screen.findByRole("alert")).toHaveTextContent("Email or password is incorrect.");
    await advance(60_000);
    expect(screen.getByRole("alert")).toHaveTextContent("Email or password is incorrect.");
  });

  it("without Retry-After it says to try later and does not hold the button", async () => {
    signInWithPassword.mockRejectedValueOnce(new ApiError(429, "TOO_MANY_ATTEMPTS", "Too many attempts. Wait 15 minutes, then try again."));
    const user = userEvent.setup();
    render(<AuthScreen next={null} initialMode="signin" />);
    await signIn(user);
    expect(await screen.findByRole("alert")).toHaveTextContent("Too many sign-in attempts. Password sign-in is paused for this account. Try again later.");
    expect(signInButton()).toBeEnabled();
  });

  // PM decision 62 on create account: the same lock wording beside the countdown, and the same sentence without it.
  it("words a TOO_MANY_ATTEMPTS lock on Create account as \"Too many attempts.\" beside the countdown (allowed)", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    createTraveler.mockRejectedValueOnce(new ApiError(429, "TOO_MANY_ATTEMPTS", "Too many attempts. Wait 15 minutes, then try again.", { retryAfter: 45 }));
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    render(<AuthScreen next={null} initialMode="create" />);
    await user.type(screen.getByLabelText("Email"), "new@example.test");
    await user.type(screen.getByLabelText("Password"), "a long synthetic phrase");
    await user.click(screen.getByRole("button", { name: "Create account" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(/^Too many attempts\.$/);
    expect(screen.getByText("Try again in 45 seconds.")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Create account" })).toBeDisabled();
    expect(screen.getByRole("button", { name: "Create account" })).toHaveAttribute("aria-describedby", "create-retry");
    await advance(45_000);
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.getByRole("button", { name: "Create account" })).toBeEnabled();
  });

  it("without Retry-After a lock on Create account keeps the sentence that says to try later (denied)", async () => {
    createTraveler.mockRejectedValueOnce(new ApiError(429, "TOO_MANY_ATTEMPTS", "Too many attempts. Wait 15 minutes, then try again."));
    const user = userEvent.setup();
    render(<AuthScreen next={null} initialMode="create" />);
    await user.type(screen.getByLabelText("Email"), "new@example.test");
    await user.type(screen.getByLabelText("Password"), "a long synthetic phrase");
    await user.click(screen.getByRole("button", { name: "Create account" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("Too many sign-in attempts. Password sign-in is paused for this account. Try again later.");
    expect(screen.queryByText(/^Too many attempts\.$/)).toBeNull();
    expect(screen.getByRole("button", { name: "Create account" })).toBeEnabled();
  });

  it("keeps the server's wording for other refusals", () => {
    expect(authErrorMessage(new ApiError(401, "INVALID_CREDENTIALS", "Email or password is incorrect."))).toBe("Email or password is incorrect.");
    // PM decision 62: a lock with Retry-After reads like the throttle; without it, the lock's own sentence.
    expect(authErrorMessage(new ApiError(429, "TOO_MANY_ATTEMPTS", "Too many attempts. Wait 15 minutes, then try again.", { retryAfter: 900 }))).toBe("Too many attempts.");
    expect(authErrorMessage(new ApiError(429, "TOO_MANY_ATTEMPTS", "Too many attempts. Wait 15 minutes, then try again.")))
      .toBe("Too many sign-in attempts. Password sign-in is paused for this account. Try again later.");
    // PM decisions 53 and 54: a RATE_LIMITED refusal beside the countdown, and PROVIDER_UNAVAILABLE, use the shared sentences.
    expect(authErrorMessage(new ApiError(429, "RATE_LIMITED", "Too many requests. Try again shortly.", { retryAfter: 60 }))).toBe("Too many attempts.");
    expect(authErrorMessage(new ApiError(429, "RATE_LIMITED", "Too many requests. Try again later."))).toBe("Too many attempts. Wait a few minutes, then try again.");
    expect(authErrorMessage(new ApiError(503, "PROVIDER_UNAVAILABLE", "The provider is temporarily unavailable."))).toBe("Our travel partner is not answering. Try again in a moment.");
  });

  it("holds Create account during a SERVICE_BUSY Retry-After", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    createTraveler.mockRejectedValueOnce(new ApiError(503, "SERVICE_BUSY", "We are busy. Try again in a moment.", { retryAfter: 2 }));
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    render(<AuthScreen next={null} initialMode="create" />);
    await user.type(screen.getByLabelText("Email"), "new@example.test");
    await user.type(screen.getByLabelText("Password"), "a long synthetic phrase");
    await user.click(screen.getByRole("button", { name: "Create account" }));
    await screen.findByText("Try again in 2 seconds.");
    expect(screen.getByRole("button", { name: "Create account" })).toBeDisabled();
    await advance(2000);
    expect(screen.getByRole("button", { name: "Create account" })).toBeEnabled();
    expect(screen.queryByRole("alert")).toBeNull();
  });
});


it("hides test accounts until the server explicitly enables mock fixtures", () => {
  const page = render(<AuthScreen next={null} initialMode="signin" />);
  expect(screen.queryByRole("combobox", { name: "Traveler" })).toBeNull();
  expect(screen.queryByText("or use a test traveler")).toBeNull();
  page.rerender(<AuthScreen next={null} initialMode="signin" allowFixtures />);
  expect(screen.getByRole("combobox", { name: "Traveler" })).toBeVisible();
});
