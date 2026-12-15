import { unavailable } from '../../errors.mjs';
import { optionalInteger, recordId, strictFields } from '../../validation/schema.mjs';

// Strings are keyed by public lifecycle states only. Do not project the source
// row, internal event code, supplier identifiers, payment fields or actor.
const titles = {
  booking: {
    confirmed: 'Booking confirmed', ticketed: 'Tickets issued',
    declined: 'Booking declined', cancelled: 'Booking cancelled',
  },
  refund: { pending: 'Refund started', settled: 'Refund completed', rejected: 'Refund declined' },
  rental: { confirmed: 'Car reservation confirmed', cancelled: 'Car reservation cancelled', failed: 'Car reservation failed' },
  fare: { dropped: 'Your watched fare dropped', raised: 'Your watched fare increased' },
  saved:{saved:'Destination saved'},
};

function present(row) {
  const fare = row.kind === 'fare';
  const format = fare && new Intl.NumberFormat('en', { style: 'currency', currency: row.currency,
    currencyDisplay: 'code' });
  const price = fare && format.format(Number(row.amount_minor) / 10 ** format.resolvedOptions().maximumFractionDigits);
  return {
    id: row.id, kind: row.kind, title: titles[row.kind][row.state],
    detail: row.kind==='saved'?row.target_id.replaceAll('-',' ') : fare ? `Latest total ${price}. Search again to confirm availability.`
      : 'Open My Trips for the latest details.',
    target: row.kind==='saved'?'saved':fare ? 'fares' : 'trips', resourceId: row.target_id,
    createdAt: row.created_at.toISOString(), read: row.read_at !== null,
  };
}

export async function notifications(c, { owner, guestId, method, action, id, query, now }) {
  const list = method === 'GET' && !action;
  strictFields(query, list ? ['cursor', 'limit'] : []);
  const limit = optionalInteger(query.limit, { field: 'limit', min: 1, max: 50 }) ?? 20;
  const cursor = query.cursor === undefined ? null : recordId(query.cursor);
  if (id) recordId(id);
  if(!owner&&!guestId) throw unavailable();
  const scope='(owner_id=$1 OR guest_id=$2)';
  const keys=[owner??null,guestId??null];
  let items=[];
  if(list){
    if(cursor){
      const check=await c.query(`SELECT 1 FROM platform_inbox WHERE ${scope} AND id=$3`,[...keys,cursor]);
      if(!check.rowCount)throw unavailable();
    }
    const {rows}=await c.query(`SELECT * FROM platform_inbox WHERE ${scope} AND removed_at IS NULL AND
      ($3::uuid IS NULL OR (created_at,id) < (SELECT created_at,id FROM platform_inbox WHERE ${scope} AND id=$3))
      ORDER BY created_at DESC,id DESC LIMIT $4`,[...keys,cursor,limit+1]);
    items=rows;
  } else if(action==='read-all'||id){
    const column=method==='DELETE'?'removed_at':'read_at';
    const result=await c.query(`UPDATE platform_favorites SET ${column}=coalesce(${column},$3)
      WHERE ${scope} AND ($4::uuid IS NULL OR event_id=$4) AND removed_at IS NULL`,[...keys,now,id??null]);
    const traveler=owner?await c.query(`UPDATE traveler_notifications SET ${column}=coalesce(${column},$2)
      WHERE owner_id=$1 AND ($3::uuid IS NULL OR id=$3) AND removed_at IS NULL`,[owner,now,id??null]):null;
    if(id&&!result.rowCount&&!traveler?.rowCount)throw unavailable();
  }
  const {rows:[row]}=await c.query(`SELECT count(*)::int AS count FROM platform_inbox WHERE ${scope}
    AND read_at IS NULL AND removed_at IS NULL`,keys);
  const unreadCount=row.count;
  if(!list)return {unreadCount};
  return {items:items.slice(0,limit).map(present),nextCursor:items.length>limit?items[limit-1].id:null,unreadCount};
}
