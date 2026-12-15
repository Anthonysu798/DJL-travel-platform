import {transaction} from '../db.mjs';

// Per-owner holds and erasure serialize with the domain records being cleaned.
export async function retainSyntheticData(db,now=new Date()) {
  return transaction(db,async c=>{
    await c.query('LOCK TABLE sec_legal_holds IN SHARE MODE');
    const sessions=await c.query("DELETE FROM sec_sessions WHERE last_seen+interval '15 minutes'<=$1 OR created_at+interval '8 hours'<=$1",[now]);
    await c.query('DELETE FROM sec_passkey_challenges WHERE expires_at<=$1',[now]);
    await c.query("DELETE FROM sec_lookup_attempts WHERE window_start+interval '1 day'<=$1",[now]);
    const accounts=await c.query(`DELETE FROM sec_accounts a WHERE renewed_at+interval '365 days'<=$1
      AND NOT EXISTS(SELECT 1 FROM sec_legal_holds h WHERE h.owner_alias=a.alias AND h.until_at>$1)`,[now]);
    const notes=await c.query(`DELETE FROM sec_notes n USING sec_cases sc WHERE sc.id=n.case_id
      AND n.created_at+interval '30 days'<=$1 AND NOT EXISTS(SELECT 1 FROM sec_legal_holds h WHERE h.owner_alias=sc.owner_alias AND h.until_at>$1)`,[now]);
    // Use the end of the last scheduled travel day plus 31 UTC days so every
    // supplier-local date receives at least 30 full days of mock servicing.
    const bookings=await c.query(`UPDATE travel_bookings b SET traveler_fields=NULL WHERE traveler_fields IS NOT NULL
      AND (coalesce(b.offer->'details'->>'endDate',b.offer->'details'->'segments'->-1->>'arrivalLocal',b.offer->'details'->>'startDate')::date::timestamp AT TIME ZONE 'UTC')+interval '31 days'<=$1
      AND NOT EXISTS(SELECT 1 FROM sec_legal_holds h WHERE h.owner_alias=b.owner_id AND h.until_at>$1)`,[now]);
    return {sessions:sessions.rowCount,accounts:accounts.rowCount,notes:notes.rowCount,bookings:bookings.rowCount};
  });
}

// Only call on an isolated restore with no API or worker readers.
export async function applyErasureJournal(c,rows) {
  for(const r of rows){
    if(r.kind==='account') await c.query('DELETE FROM sec_accounts WHERE alias=$1 AND generation::text=$2',[r.object_id,r.generation]);
    else if(r.kind==='booking') await c.query('UPDATE travel_bookings SET traveler_fields=NULL WHERE id::text=$1 AND id::text=$2',[r.object_id,r.generation]);
    else if(r.kind==='note') await c.query('DELETE FROM sec_notes WHERE id::text=$1 AND coalesce(encryption_context::text,case_id)=$2',[r.object_id,r.generation]);
    else throw new Error('Unknown erasure class');
  }
}
