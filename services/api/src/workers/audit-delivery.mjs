import {transaction} from '../modules/transaction.mjs';

// Audit delivery hands each batch of sec_audit events to the audit sink. The local environment (mock and sandbox
// modes) delivers to the synthetic sink, the mock_audit_* tables, exactly as before. No production audit sink is
// chosen yet, so production uses the unconfigured sink: nothing is delivered, events stay queued in sec_audit_outbox
// and the audit heartbeat stays missing (AUDIT_HEARTBEAT_MISSING), so the gap is visible instead of silently
// archiving production audit into a synthetic table. A real sink implements {id, available(), deliver(events)}.

/** The synthetic sink: a separate transaction archives the batch while the sink is marked available. */
export function syntheticAuditSink(db) {
  return Object.freeze({
    id: 'mock',
    async available() {
      const {rows:[state]}=await db.query('SELECT available FROM mock_audit_sink_state WHERE singleton');
      return state?.available===true;
    },
    async deliver(events) {
      return transaction(db,async sink=>{
        const {rows:[state]}=await sink.query('SELECT available FROM mock_audit_sink_state WHERE singleton FOR SHARE');
        if(!state?.available) return false;
        await sink.query(`INSERT INTO mock_audit_archive(event_id,event)
          SELECT (x->>'event_id')::bigint,x->'event' FROM jsonb_array_elements($1::jsonb) x
          ON CONFLICT(event_id) DO NOTHING`,[JSON.stringify(events)]);
        return true;
      });
    },
  });
}

/** Fails closed: never delivers and never reports available. */
export const unconfiguredAuditSink = Object.freeze({
  id: 'unconfigured',
  async available() { return false; },
  async deliver() { return false; },
});

/** The sink for a loaded configuration: synthetic in the local environment, unconfigured anywhere else. */
export function auditSinkFor(config, db) {
  return config?.environment==='local' ? syntheticAuditSink(db) : unconfiguredAuditSink;
}

/** The simulator persists the downstream effect independently of its acknowledgement.
 * Duplicate delivery after a process stop is harmless at the receiving boundary. */
export async function deliverAuditBatch(db, sink = syntheticAuditSink(db)) {
  return transaction(db,async c=>{
    const pending=await c.query(`SELECT o.event_id,to_jsonb(a) AS event FROM sec_audit_outbox o
      JOIN sec_audit a ON a.id=o.event_id ORDER BY o.event_id LIMIT 50 FOR UPDATE OF o SKIP LOCKED`);
    if(!pending.rowCount) return 0;
    const delivered=await sink.deliver(pending.rows);
    if(!delivered) return 0;
    await c.query('DELETE FROM sec_audit_outbox WHERE event_id=ANY($1::bigint[])',[pending.rows.map(e=>e.event_id)]);
    return pending.rowCount;
  });
}
