import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { watchSessionReturn } from "../../../../packages/browser-session/return";

const owner = { alias: "synthetic", audience: "traveler", role: "traveler" };
const denied = vi.fn();
const request = vi.fn();
let stop: () => void;
const refocus = () => {
  window.dispatchEvent(new Event("blur"));
  window.dispatchEvent(new Event("focus"));
};

beforeEach(() => {
  vi.useFakeTimers();
  vi.stubGlobal("fetch", request);
  document.body.innerHTML = '<main></main><div id="session-return" hidden tabindex="-1"><button>Continue</button></div>';
  stop = watchSessionReturn(owner, denied);
});

afterEach(() => {
  stop();
  delete document.body.dataset.travelSession;
  delete document.body.dataset.travelReturn;
  document.body.replaceChildren();
  vi.useRealTimers();
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
  request.mockReset();
  denied.mockReset();
});

it("does not poll to keep a session alive, but covers an unattended tab", async () => {
  await vi.advanceTimersByTimeAsync(15 * 60_000);
  expect(request).not.toHaveBeenCalled();
  expect(document.body.dataset.travelReturn).toBe("idle");
  request.mockResolvedValueOnce(Response.json(owner));
  document.querySelector("button")!.click();
  await vi.advanceTimersByTimeAsync(0);
  expect(document.body.dataset.travelReturn).toBeUndefined();
});

it.each([401, 403, { ...owner, alias: "other" }, { ...owner, role: "admin" },
  { ...owner, audience: "staff" }, {}])("never uncovers an unverified account (%j)", async bad => {
  request.mockResolvedValueOnce(typeof bad === "number" ? new Response(null, { status: bad }) : Response.json(bad));
  refocus();
  expect(document.body.dataset.travelReturn).toBe("checking");
  await vi.advanceTimersByTimeAsync(0);
  expect(denied).toHaveBeenCalledOnce();
  expect(denied).toHaveBeenCalledWith(bad === 401 ? "expired" : "mismatch");
  expect(document.getElementById("session-return")!.hidden).toBe(false);
});

it("restores only the original account after a failed verification and explicit retry", async () => {
  request.mockRejectedValueOnce(new TypeError("offline")).mockResolvedValueOnce(Response.json(owner));
  refocus();
  await vi.advanceTimersByTimeAsync(0);
  expect(document.body.dataset.travelReturn).toBe("offline");
  expect(denied).not.toHaveBeenCalled();
  // Moving keyboard focus out of a dismissing menu can trigger window
  // focus again. Do not turn Tab into an automatic retry.
  refocus();
  await vi.advanceTimersByTimeAsync(0);
  expect(request).toHaveBeenCalledOnce();
  expect(document.body.dataset.travelReturn).toBe("offline");
  document.querySelector("button")!.click();
  await vi.advanceTimersByTimeAsync(0);
  expect(document.body.dataset.travelReturn).toBeUndefined();
  expect(request).toHaveBeenCalledTimes(2);
  expect(request).toHaveBeenLastCalledWith("/backend/v1/session", expect.objectContaining({
    credentials:"same-origin", cache:"no-store", redirect:"error",
  }));
});

it("a late first verification cannot uncover a page that was hidden again", async () => {
  let complete!: (r:Response) => void;
  request.mockImplementationOnce(() => new Promise(resolve => { complete = resolve; }));
  refocus();
  const visibility = vi.spyOn(document, "visibilityState", "get").mockReturnValue("hidden");
  document.dispatchEvent(new Event("visibilitychange"));
  complete(Response.json(owner));
  await vi.advanceTimersByTimeAsync(0);
  expect(document.body.dataset.travelReturn).toBe("checking");
  request.mockResolvedValueOnce(Response.json({ ...owner, alias:"other" }));
  visibility.mockReturnValue("visible");
  document.dispatchEvent(new Event("visibilitychange"));
  await vi.advanceTimersByTimeAsync(0);
  expect(denied).toHaveBeenCalledOnce();
});

it("focus leaving the checking panel cannot start a keyboard recheck loop", async () => {
  request.mockResolvedValueOnce(Response.json(owner));
  refocus();
  window.dispatchEvent(new Event("blur"));
  await vi.advanceTimersByTimeAsync(0);
  window.dispatchEvent(new Event("focus"));
  expect(request).toHaveBeenCalledOnce();
  expect(document.body.dataset.travelReturn).toBeUndefined();
});

it("prioritizes a newly expired checkout alert over restoring the old control", async () => {
  const submit = document.createElement("button");
  document.querySelector("main")!.appendChild(submit);
  submit.focus();
  request.mockResolvedValueOnce(Response.json(owner));
  refocus();
  const alert = document.createElement("div");
  alert.setAttribute("data-session-alert", "");
  alert.tabIndex = -1;
  document.querySelector("main")!.appendChild(alert);
  await vi.advanceTimersByTimeAsync(0);
  expect(document.activeElement).toBe(alert);
});

it("does not interfere with an interrupted sign-out", async () => {
  document.body.dataset.travelSession = "retry";
  refocus();
  expect(request).not.toHaveBeenCalled();
  expect(document.body.dataset.travelSession).toBe("retry");
  expect(document.body.dataset.travelReturn).toBeUndefined();
});

it("closes the native navigation drawer before focusing a retry, without dismissing forms", async () => {
  const drawer = document.createElement("dialog");
  drawer.setAttribute("data-session-drawer", "");
  const form = document.createElement("dialog");
  for (const dialog of [drawer, form]) {
    dialog.open = true;
    dialog.close = vi.fn(() => { dialog.open = false; });
    document.body.appendChild(dialog);
  }
  request.mockRejectedValueOnce(new TypeError("offline"));
  refocus();
  await vi.advanceTimersByTimeAsync(0);
  expect(drawer.close).toHaveBeenCalledOnce();
  expect(form.close).not.toHaveBeenCalled();
  expect(document.body.dataset.travelReturn).toBe("offline");
});

describe("quiet return (traveler web)", () => {
  const hide = (state: "hidden" | "visible") => {
    vi.spyOn(document, "visibilityState", "get").mockReturnValue(state);
    document.dispatchEvent(new Event("visibilitychange"));
  };
  beforeEach(() => {
    stop();
    stop = watchSessionReturn(owner, denied, { quietReturnMs: 5 * 60_000 });
  });

  it("leaves the page in place after a short switch and checks in the background", async () => {
    request.mockResolvedValueOnce(Response.json(owner));
    hide("hidden");
    expect(document.body.dataset.travelReturn).toBeUndefined();
    await vi.advanceTimersByTimeAsync(30_000);
    hide("visible");
    expect(document.body.dataset.travelReturn).toBeUndefined();
    expect(document.getElementById("session-return")!.hidden).toBe(true);
    await vi.advanceTimersByTimeAsync(0);
    expect(request).toHaveBeenCalledOnce();
    expect(denied).not.toHaveBeenCalled();
  });

  it("does not cover the page when only the network check fails", async () => {
    request.mockRejectedValueOnce(new TypeError("offline"));
    refocus();
    await vi.advanceTimersByTimeAsync(0);
    expect(document.body.dataset.travelReturn).toBeUndefined();
    expect(document.getElementById("session-return")!.hidden).toBe(true);
  });

  it("still covers a different or expired session found by the background check", async () => {
    request.mockResolvedValueOnce(new Response(null, { status: 401 }));
    refocus();
    await vi.advanceTimersByTimeAsync(0);
    expect(denied).toHaveBeenCalledWith("expired");
    expect(document.getElementById("session-return")!.hidden).toBe(false);
  });

  it("covers a page left hidden longer than the quiet window, and checks before showing it", async () => {
    request.mockResolvedValueOnce(Response.json(owner));
    hide("hidden");
    await vi.advanceTimersByTimeAsync(5 * 60_000);
    expect(document.body.dataset.travelReturn).toBe("checking");
    hide("visible");
    expect(document.body.dataset.travelReturn).toBe("checking");
    await vi.advanceTimersByTimeAsync(0);
    expect(document.body.dataset.travelReturn).toBeUndefined();
  });
});
