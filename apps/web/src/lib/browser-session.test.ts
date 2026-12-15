import { afterEach, expect, it, vi } from "vitest";
import { resultFocusKey } from "./search";
import { clearTravelerDrafts, endTravelerSession, notifySessionChange, observeSessionChanges } from "./browser-session";
import { client } from "./http";

afterEach(() => {
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
  sessionStorage.clear();
  delete document.body.dataset.travelSession;
  document.getElementById("session-transition")?.remove();
});

it("hides this tab immediately, debounces sign-out, and keeps it covered after a connection failure", async () => {
  // Exercise the storage fallback, with no broadcast channel in this tab.
  vi.stubGlobal("BroadcastChannel", undefined);
  const messages = vi.spyOn(Storage.prototype, "setItem");
  const status = document.createElement("div");
  status.id = "session-transition";
  status.hidden = true;
  document.body.appendChild(status);
  sessionStorage.setItem("djl.checkout.pending", "test");
  const request = vi.spyOn(client, "signOut").mockRejectedValue(new TypeError("offline"));
  const done = endTravelerSession();
  expect(document.body.dataset.travelSession).toBe("ending");
  expect(status.hidden).toBe(false);
  expect(sessionStorage.getItem("djl.checkout.pending")).toBeNull();
  await endTravelerSession();
  expect(request).toHaveBeenCalledOnce();
  await done;
  expect(document.body.dataset.travelSession).toBe("retry");
  expect(messages).toHaveBeenCalledWith("djl.travel.session-change", "ending");
  expect(messages).toHaveBeenCalledWith("djl.travel.session-change", "retry");
  expect(localStorage.getItem("djl.travel.session-change")).toBeNull();
  await endTravelerSession();
  expect(request).toHaveBeenCalledTimes(2);
});

it("forgets only Travel attempt and focus records in this tab", () => {
  sessionStorage.setItem("djl.checkout.traveler_A.quote", "attempt");
  sessionStorage.setItem(resultFocusKey, "/flights");
  sessionStorage.setItem("shop.basket", "untouched");
  clearTravelerDrafts();
  expect(Object.keys(sessionStorage)).toEqual(["shop.basket"]);
});

it("retains only an unresolved attempt for the same verified owner until explicit logout", () => {
  vi.stubGlobal("BroadcastChannel", undefined);
  const a = "djl.checkout.traveler_A.origin=YYZ&kind=flights&offer=direct";
  const b = "djl.checkout.traveler_B.origin=YYZ&kind=flights&offer=direct";
  const item = JSON.stringify({key:"a".repeat(32),quote:{id:"test-quote",offerId:"direct",currency:"USD",totalMinor:3400}});
  sessionStorage.setItem(a,item);
  sessionStorage.setItem(b,item);
  sessionStorage.setItem("djl.checkout.traveler_A.other","unrecognized");
  sessionStorage.setItem(resultFocusKey,"/flights");
  clearTravelerDrafts("traveler_A");
  expect(Object.keys(sessionStorage)).toEqual([a]);
  notifySessionChange("traveler_A");
  expect(sessionStorage.getItem(a)).toBe(item);
  notifySessionChange("traveler_B");
  expect(sessionStorage.length).toBe(0);
  sessionStorage.setItem(a,item);
  clearTravelerDrafts();
  expect(sessionStorage.length).toBe(0);
});

it("a blocked storage API cannot prevent sign-out", () => {
  vi.spyOn(window,"sessionStorage","get").mockImplementation(() => { throw new Error("blocked"); });
  expect(() => clearTravelerDrafts()).not.toThrow();
});

it("shares only a change signal and stops listening on unmount", () => {
  const receive = vi.fn();
  const sent = vi.fn();
  const events = new EventTarget();
  vi.stubGlobal("BroadcastChannel", class {
    postMessage = sent;
    addEventListener = events.addEventListener.bind(events);
    removeEventListener = events.removeEventListener.bind(events);
  });
  const stop = observeSessionChanges(receive);
  notifySessionChange();
  expect(sent.mock.calls).toEqual([["changed"]]);
  expect(receive).not.toHaveBeenCalled();
  events.dispatchEvent(new MessageEvent("message", { data:"unrelated" }));
  expect(receive).not.toHaveBeenCalled();
  sessionStorage.setItem("djl.checkout.waiting", "synthetic");
  events.dispatchEvent(new MessageEvent("message", { data:"ending" }));
  expect(document.body.dataset.travelSession).toBe("ending");
  expect(sessionStorage.getItem("djl.checkout.waiting")).toBeNull();
  expect(receive).not.toHaveBeenCalled();
  events.dispatchEvent(new MessageEvent("message", { data:"retry" }));
  expect(document.body.dataset.travelSession).toBe("retry");
  events.dispatchEvent(new MessageEvent("message", { data:"changed" }));
  expect(receive).toHaveBeenCalledOnce();
  stop();
  events.dispatchEvent(new MessageEvent("message", { data:"changed" }));
  expect(receive).toHaveBeenCalledOnce();
});
