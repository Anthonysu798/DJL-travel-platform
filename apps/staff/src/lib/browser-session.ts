import { sessionTransition } from "../../../../packages/browser-session/transition";
import { client } from "./http";

export const staffSession = sessionTransition({
  topic: "djl.staff.session-change",
  title: "DJL Travel Staff",
  landing: "/staff",
  revoke: () => client.signOut(),
});
