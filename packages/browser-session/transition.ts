// Only state signals cross tabs. The two sites have distinct topics and
// cookie audiences. Keep controllers local to one site and browser context.
type Pending = "ending" | "retry";
type Signal = Pending | "changed";

// A native modal keeps the rest of the document inert even when CSS hides
// the drawer. Only dismiss navigation that opts in, never a payment form.
export function closeSessionDrawers() {
  document.querySelectorAll<HTMLDialogElement>("dialog[data-session-drawer][open]")
    .forEach(drawer => drawer.close());
}

export function sessionTransition(options: {
  topic: string;
  title: string;
  landing: string;
  beforeLock?: () => void;
  revoke: () => Promise<unknown>;
}) {
  let bus: BroadcastChannel | undefined;
  let ending = false;
  let timer: ReturnType<typeof setTimeout> | undefined;

  function channel() {
    try {
      return bus ??= new window.BroadcastChannel(options.topic);
    } catch {
      return undefined;
    }
  }

  function broadcast(value: Signal) {
    try {
      const current = channel();
      if (current) {
        current.postMessage(value);
      } else {
        localStorage.setItem(options.topic, value);
        localStorage.removeItem(options.topic);
      }
    } catch {
      // Browser storage restrictions must never block local teardown.
    }
  }

  function lock(state: Pending) {
    if (!document.body.dataset.travelSession) options.beforeLock?.();
    document.body.dataset.travelSession = state;
    closeSessionDrawers();
    document.title = options.title;
    const cover = document.getElementById("session-transition");
    if (cover) {
      cover.hidden = false;
      cover.focus({ preventScroll: true });
    }
    // A tab may close during revocation. Other tabs stay protected and
    // allow an explicit retry after the gateway and client timeouts.
    clearTimeout(timer);
    if (state === "ending") timer = setTimeout(() => lock("retry"), 15_000);
  }

  function observe(onChange: () => void) {
    const current = channel();
    function receive(value: unknown) {
      if (value === "changed") {
        clearTimeout(timer);
        onChange();
      } else if (value === "ending" || value === "retry") {
        lock(value);
      }
    }
    const message = (event: MessageEvent) => receive(event.data);
    const storage = (event: StorageEvent) => {
      if (event.key === options.topic) receive(event.newValue);
    };
    current?.addEventListener("message", message);
    window.addEventListener("storage", storage);
    return () => {
      current?.removeEventListener("message", message);
      window.removeEventListener("storage", storage);
    };
  }

  async function signOut() {
    if (ending) return;
    ending = true;
    lock("ending");
    broadcast("ending");
    try {
      await options.revoke();
    } catch (error) {
      if (!error || typeof error !== "object" || !("status" in error) || error.status !== 401) {
        ending = false;
        lock("retry");
        broadcast("retry");
        return;
      }
    }
    clearTimeout(timer);
    broadcast("changed");
    window.location.replace(options.landing);
  }

  return { observe, signOut, changed: () => broadcast("changed") };
}
