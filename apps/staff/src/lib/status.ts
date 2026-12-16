// Maps a server status code to a visual tone. Colour is never the only cue: the chip always
// shows the status label as text. Unknown codes stay neutral rather than guessing a meaning.
export type StatusTone = "success" | "warning" | "danger" | "neutral";

const tones: Record<string, Exclude<StatusTone, "neutral">> = {
  active: "success", allow: "success", approved: "success", confirmed: "success", refunded: "success",
  released: "success", settled: "success", ticketed: "success",
  pending: "warning", open: "warning", resolved: "success", hold: "warning", held: "warning", review: "warning", cancellation_pending: "warning",
  recovery_required: "warning", refund_pending: "warning",
  deny: "danger", declined: "danger", failed: "danger", rejected: "danger",
  suspended: "danger", revoked: "danger",
};

export function statusTone(status: unknown): StatusTone {
  return typeof status === "string" && Object.prototype.hasOwnProperty.call(tones, status) ? tones[status] : "neutral";
}
