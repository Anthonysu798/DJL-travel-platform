import { sessionTransition } from "../../../../packages/browser-session/transition";
import { resultFocusKey } from "./search";
import { client } from "./http";

// Local generation only. A delayed SDK callback must have started during
// the current session before it can write a draft or submit a purchase.
let generation = 0;
export const travelerGeneration = () => generation;

// A 401 occurs before the server even looks up the purchase key. Retain
// only the existing owner-scoped quote and retry key. A sign-out, a switch
// or an unexpected identity must still clear the old checkout completely.
function ownAttempt(storageKey: string, owner?: string | null) {
  if (!owner) return false;
  const prefix = `djl.checkout.${owner}.`;
  if (!storageKey.startsWith(prefix)) return false;
  const search = storageKey.slice(prefix.length);
  if (!/^[A-Za-z]+=/.test(search)) return false;
  try {
    const value = JSON.parse(sessionStorage.getItem(storageKey) ?? "null");
    return typeof value?.key === "string" && /^[0-9a-f]{32}$/.test(value.key) &&
      typeof value?.quote?.id === "string" && value.quote.id.length > 0 &&
      typeof value.quote.offerId === "string" &&
      value.quote.offerId === new URLSearchParams(search).get("offer");
  } catch {
    return false;
  }
}

export function clearTravelerDrafts(recoverFor?: string | null) {
  generation++;
  try {
    for (const key of Object.keys(sessionStorage)) {
      if (key === resultFocusKey || (key.startsWith("djl.checkout.") && !ownAttempt(key, recoverFor))) {
        sessionStorage.removeItem(key);
      }
    }
  } catch {
    // Browser policy can disable storage. Local teardown must still proceed.
  }
}

const boundary = sessionTransition({
  topic: "djl.travel.session-change",
  title: "DJL Travel",
  landing: "/account",
  beforeLock: clearTravelerDrafts,
  revoke: () => client.signOut(),
});

export const endTravelerSession = boundary.signOut;
export const observeSessionChanges = boundary.observe;
export function notifySessionChange(verifiedOwner?: string) {
  clearTravelerDrafts(verifiedOwner);
  boundary.changed();
}
