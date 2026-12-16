import { closeSessionDrawers } from "./transition";

type Identity = { alias: string; role: string; audience: string };
type Phase = "checking" | "offline" | "idle";
export type ReturnDenial = "expired" | "mismatch";
/**
 * quietReturnMs: a return within this long of leaving (another tab, another window) is checked in the background
 * with the page left in place. The cover appears only if the check finds a different or expired session; a failed
 * network check leaves the page as it is, since the server still checks every request. A longer absence covers the
 * page while hidden and checks as before. Leave it out to cover on every return (staff).
 */
export type ReturnOptions = { quietReturnMs?: number };

// A visibility guard, never an authority for access. Leave the server idle
// timer alone until someone actually returns. No credentials cross tabs.
export function watchSessionReturn(owner: Identity, denied: (reason: ReturnDenial) => void, options: ReturnOptions = {}) {
  const cover = document.getElementById("session-return");
  const buttons = cover?.querySelectorAll("button");
  const flags = document.body.dataset;
  const idleLimit = 15 * 60_000;
  let idle: ReturnType<typeof setTimeout> | undefined;
  let controller: AbortController | undefined;
  let stopped = false;
  let blurred = false;
  let restoreFocus: HTMLElement | null = null;
  let previousAlert: HTMLElement | null = null;
  const quietMs = options.quietReturnMs ?? 0;
  let away: ReturnType<typeof setTimeout> | undefined;

  function protect(phase: Phase) {
    clearTimeout(idle);
    if (!flags.travelReturn && document.activeElement instanceof HTMLElement) {
      restoreFocus = document.activeElement;
      previousAlert = document.querySelector<HTMLElement>("main [data-session-alert]");
    }
    flags.travelReturn = phase;
    closeSessionDrawers();
    if (cover) {
      cover.hidden = false;
      cover.focus({ preventScroll: true });
    }
  }

  function release() {
    // Commit visibility before restoring motion or focusing a status.
    // Otherwise even a very short transition can hide it for a frame.
    flags.travelRestoring = "";
    delete flags.travelReturn;
    if (cover) cover.hidden = true;
    void document.body.offsetHeight;
    delete flags.travelRestoring;
    if (!stopped && !flags.travelSession) {
      // Expiry can remove Pay while the page is masked. Announce that
      // change once the alert is visible to the verified owner.
      const alert = document.querySelector<HTMLElement>("main [data-session-alert]");
      if (alert && alert !== previousAlert) alert.focus();
      else if (restoreFocus?.isConnected) restoreFocus.focus({ preventScroll: true });
    }
    previousAlert = null;
    restoreFocus = null;
  }

  function activity() {
    if (stopped || flags.travelSession || flags.travelReturn) return;
    clearTimeout(idle);
    idle = setTimeout(() => {
      if (!stopped && !flags.travelSession) protect("idle");
    }, idleLimit);
  }

  async function verify(quiet = false) {
    if (stopped || flags.travelSession || controller || document.visibilityState === "hidden") return;
    blurred = false;
    // A quiet check never covers a page the traveler is looking at; a covered page is checked as usual.
    quiet = quiet && !flags.travelReturn;
    if (!quiet) protect("checking");
    const current = new AbortController();
    controller = current;
    const timeout = setTimeout(() => current.abort(), 12_000);
    const stale = () => stopped || controller !== current || Boolean(flags.travelSession);
    try {
      const res = await fetch("/backend/v1/session", {
        credentials: "same-origin", cache: "no-store", redirect: "error", signal: current.signal,
      });
      if (stale()) return;
      if (!res.ok && ![401, 403].includes(res.status)) {
        if (!quiet) protect("offline");
        return;
      }
      const viewer = res.ok ? await res.json() : null;
      if (stale()) return;
      if (!viewer || viewer.alias !== owner.alias || viewer.role !== owner.role ||
          viewer.audience !== owner.audience) {
        stopped = true;
        if (quiet) protect("checking");
        denied(res.status === 401 ? "expired" : "mismatch");
        return;
      }
      if (flags.travelReturn) release();
      activity();
    } catch {
      if (!stale() && !quiet) protect("offline");
    } finally {
      clearTimeout(timeout);
      if (controller === current) controller = undefined;
    }
  }

  function visibility() {
    if (stopped || flags.travelSession) return;
    if (document.visibilityState === "hidden") {
      controller?.abort();
      controller = undefined;
      if (!quietMs) protect("checking");
      else {
        clearTimeout(away);
        away = setTimeout(() => {
          if (!stopped && !flags.travelSession && document.visibilityState === "hidden") protect("checking");
        }, quietMs);
      }
    } else if (flags.travelReturn) {
      clearTimeout(away);
      void verify();
    } else if (quietMs) {
      clearTimeout(away);
      void verify(true);
    }
  }
  // Minimizing a window can leave visibilityState at "visible".
  function blur() {
    // Tab can move from the temporary cover into browser chrome. That
    // focus change belongs to the check already running. A real hide
    // still cancels that request through the visibility listener.
    blurred = !flags.travelReturn;
  }
  function focus() {
    // A modal closing or Tab crossing a focus boundary can re-focus the
    // window. Offline and idle prompts need an explicit user decision.
    if (blurred && !flags.travelReturn) void verify(quietMs > 0);
    blurred = false;
  }
  const retry = () => void verify();
  buttons?.forEach(button => button.addEventListener("click", retry));
  document.addEventListener("visibilitychange", visibility);
  document.addEventListener("pointerdown", activity, true);
  document.addEventListener("keydown", activity, true);
  window.addEventListener("blur", blur);
  window.addEventListener("focus", focus);
  activity();
  // On mount, only a hidden or already covered page needs anything; a visible page was just rendered for this session.
  if (document.visibilityState === "hidden" || flags.travelReturn) visibility();
  return () => {
    stopped = true;
    clearTimeout(idle);
    clearTimeout(away);
    controller?.abort();
    buttons?.forEach(button => button.removeEventListener("click", retry));
    document.removeEventListener("visibilitychange", visibility);
    document.removeEventListener("pointerdown", activity, true);
    document.removeEventListener("keydown", activity, true);
    window.removeEventListener("blur", blur);
    window.removeEventListener("focus", focus);
    if (flags.travelReturn) release();
  };
}
