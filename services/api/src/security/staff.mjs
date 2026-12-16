import { randomUUID } from 'node:crypto';
import { authenticate, decryptField, encryptField, fail, requireFresh, transaction, writeAudit } from './core.mjs';

import { allRoles, allowed, conflictingRoles } from './policy.mjs';
export { policy } from './policy.mjs';

export const listActions=Object.freeze({cases:'list_lookup',risk:'list_assigned',refunds:'list_pending',access:'invite_suspend_revoke',audit:'read_filtered_history',support:'list_support_cases'});
const detailActions = { cases:'read_masked', refunds:'read_reconciliation', support:'read_support_case' };
const unavailable=()=>fail(404,'UNAVAILABLE','This record is unavailable.');
const stale=()=>fail(409,'STALE_VERSION','Refresh this record and review the current version.');
const item=(id,title,status,version,fields,actions=[])=>({id:String(id),title,status,version,fields,actions});
const date=value=>new Date(value).toISOString();
// Car facts for case, risk and refund rows: where and when the car is collected and returned, its class and
// supplier. Minimal by design: never the driver's name, age band, contact details or prices beyond the row's own.
// Each counter's local wall time is read from SQL as 'YYYY-MM-DD HH:MI' in the counter's own zone and is only
// reformatted here (never shifted through a JS Date in another zone): 'YYZ · Mon, Jan 11, 2027 · 10:00 (Toronto time)'.
const weekdays=['Sun','Mon','Tue','Wed','Thu','Fri','Sat'];
const months=['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
// The zone as a place ('America/Toronto' -> 'Toronto time'), never the raw IANA id.
export function zonePlace(zone) {
  const city=typeof zone==='string'&&/^[A-Za-z_]+(\/[A-Za-z_+-]+)+$/.test(zone)?zone.split('/').at(-1).replace(/_/g,' '):'';
  return city?city+' time':'local time';
}
export function counterTime(code, local, zone) {
  const m=/^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$/.exec(typeof local==='string'?local:'');
  if(!m) return code;
  const day=new Date(Date.UTC(+m[1],+m[2]-1,+m[3]));
  return `${code} · ${weekdays[day.getUTCDay()]}, ${months[+m[2]-1]} ${+m[3]}, ${m[1]} · ${m[4]}:${m[5]} (${zonePlace(zone)})`;
}
export function carFacts(r) {
  if(r?.kind!=='car'||!r.car_pickup_location) return {};
  return {pickup:counterTime(r.car_pickup_location,r.car_pickup_local,r.car_pickup_zone),dropoff:counterTime(r.car_dropoff_location,r.car_dropoff_local,r.car_dropoff_zone),vehicleClass:r.car_vehicle_class,supplier:r.car_supplier};
}
const carColumns=`cr.pickup_location car_pickup_location,to_char(cr.pickup_local,'YYYY-MM-DD HH24:MI') car_pickup_local,cr.pickup_time_zone car_pickup_zone,
  cr.dropoff_location car_dropoff_location,to_char(cr.dropoff_local,'YYYY-MM-DD HH24:MI') car_dropoff_local,cr.dropoff_time_zone car_dropoff_zone,
  cr.vehicle_class car_vehicle_class,cr.supplier car_supplier`;
function refundRow(r) {
  return item(r.id,'Refund request',r.settlement || r.status,r.version,{kind:r.kind,amountMinor:r.amount_minor,currency:r.currency,beneficiary:'Original tender',bookingId:r.booking_id,reason:r.reason_code,remainingMinor:r.remaining_minor,...carFacts(r),...(r.job_status?{execution:r.job_status,attempts:r.attempts,...(r.job_status==='pending'?{nextAttempt:date(r.run_after)}:{})}:{})},r.status==='pending'?['approve_or_reject']:[]);
}
function caseRow(r,role,group) {
  if(group==='risk') return item(r.id,'Booking review',r.status,r.booking_version,{kind:r.kind,amountMinor:r.total_minor,currency:r.currency,signal:r.signal || 'manual_review',...carFacts(r)},r.status==='held'?['hold_release_or_decline']:[]);
  return item(r.id,r.title,r.status,r.version,{kind:r.kind,assignee:r.assignee,team:r.team,contact:'Masked',bookingId:r.booking_id,currency:r.currency,amountMinor:r.total_minor,remainingMinor:r.remaining_minor,notes:r.note_count,...carFacts(r)},
    ['add_note',...(role==='manager'?['assign']:r.active?['reveal_contact']:[]),...(r.remaining_minor>0?['request_refund']:[])]);
}
const caseSql=`SELECT c.*,b.status,b.version booking_version,b.total_minor,b.currency,b.kind,b.offer->>'title' title,${carColumns},
  (SELECT reason_code FROM sec_audit WHERE action='booking_purchase' AND object_id=c.id ORDER BY id DESC LIMIT 1) signal,
  CASE WHEN b.payment_state='captured' THEN b.total_minor-coalesce((SELECT sum(amount_minor) FROM travel_refunds WHERE booking_id=b.id AND status<>'rejected'),0)::int ELSE 0 END remaining_minor,
  (SELECT count(*)::int FROM sec_notes WHERE case_id=c.id) note_count
  FROM sec_cases c JOIN travel_bookings b ON b.id=c.booking_id LEFT JOIN travel_car_rentals cr ON cr.booking_id=b.id
  WHERE c.org=$1 AND c.team=$2 AND ($3='manager' OR ($3='support' AND c.assignee=$4) OR $3='risk_analyst' AND b.status='held'
    AND (c.analyst=$4 OR EXISTS (SELECT 1 FROM sec_risk_assignments WHERE case_id=c.id AND analyst=$4)))`;
const refundSql=`SELECT r.*,s.status settlement,o.status job_status,o.attempts,o.run_after,b.total_minor-coalesce((SELECT sum(amount_minor) FROM travel_refunds WHERE booking_id=b.id AND status<>'rejected'),0)::int remaining_minor,b.kind,${carColumns}
  FROM sec_refund_requests r JOIN sec_cases c ON r.case_id=c.id JOIN travel_bookings b ON b.id=r.booking_id LEFT JOIN travel_car_rentals cr ON cr.booking_id=b.id LEFT JOIN travel_refunds s ON s.external_request_id=r.id::text LEFT JOIN travel_outbox o ON o.refund_id=s.id AND o.kind='refund' WHERE c.org=$1 AND c.team=$2`;
// Traveler support desk cases (contract v1.5). Scoped to the traveler's org and team; the queue never carries the
// traveler's alias, contact or payment details, only what the case and its thread say.
const supportSql=`SELECT sc.*,b.kind,b.offer->>'title' booking_title,
  (SELECT count(*)::int FROM support_messages m WHERE m.case_id=sc.id) message_count,
  (SELECT m.author FROM support_messages m WHERE m.case_id=sc.id ORDER BY m.id DESC LIMIT 1) last_author
  FROM support_cases sc JOIN sec_people o ON o.alias=sc.owner_id LEFT JOIN travel_bookings b ON b.id=sc.booking_id
  WHERE o.org=$1 AND o.team=$2`;
function supportRow(r,messages){
  const actions=r.status==='closed'?[]:['reply_support_case',...(r.status==='resolved'?[]:['resolve_support_case'])];
  return item(r.id,r.subject,r.status,r.version,{reference:r.reference,topic:r.topic,priority:r.priority,kind:r.kind??'',
    booking:r.booking_title??'',messageCount:r.message_count,lastAuthor:r.last_author??'',openedAt:date(r.created_at),updatedAt:date(r.updated_at),
    ...(messages?{messages:messages.map(m=>({author:m.author,body:m.body,time:date(m.created_at)}))}:{})},actions);
}
// Read-only projection pieces, exported so tests can check car facts against real rows (no behaviour change).
export const staffProjection=Object.freeze({caseSql,refundSql,caseRow:(r,role,group)=>caseRow(r,role,group),refundRow:r=>refundRow(r)});
async function records(c,p,group,id,limit=51,after='',lock=false){
  if(group==='cases'||group==='risk'){
    const rows=await c.query(caseSql+" AND ($5='' OR c.id=$5) AND c.id>$6 ORDER BY c.id LIMIT $7"+(lock?' FOR UPDATE OF c,b':''),[p.org,p.team,p.role,p.alias,id,after,limit]);
    return rows.rows.map(r=>({raw:r,item:caseRow(r,p.role,group)}));
  }
  if(group==='support'){
    const rows=await c.query(supportSql+" AND ($3='' OR sc.id::text=$3 OR sc.reference=upper($3)) AND sc.id::text>$4 ORDER BY sc.id::text LIMIT $5"+(lock?' FOR UPDATE OF sc':''),[p.org,p.team,id,after,limit]);
    const single=id!=='';
    return Promise.all(rows.rows.map(async r=>{
      const messages=single?(await c.query('SELECT author,body,created_at FROM support_messages WHERE case_id=$1 ORDER BY id',[r.id])).rows:null;
      return {raw:r,item:supportRow(r,messages)};
    }));
  }
  if(group==='refunds'){
    const rows=await c.query(refundSql+" AND ($3='' OR r.id::text=$3) AND r.id::text>$4 ORDER BY r.id::text LIMIT $5"+(lock?' FOR UPDATE OF r,b':''),[p.org,p.team,id,after,limit]);
    return rows.rows.map(r=>({raw:r,item:refundRow(r)}));
  }
  if(group==='access'){
    const members=await c.query("SELECT * FROM sec_people WHERE org=$1 AND audience='staff' AND ($2='' OR alias=$2) AND alias>$3 ORDER BY alias LIMIT $4"+(lock?' FOR UPDATE':''),[p.org,id,after,limit]);
    const grants=await c.query("SELECT * FROM sec_grant_requests WHERE org=$1 AND ($2='' OR id::text=$2) AND id::text>$3 ORDER BY id::text LIMIT $4"+(lock?' FOR UPDATE':''),[p.org,id,after,limit]);
    return [...members.rows.map(r=>({raw:r,item:item(r.alias,r.alias,r.active?'active':'suspended',r.version,{type:'member',role:r.role,team:r.team},p.person_id===r.person_id?[]:['invite_suspend_revoke',...(r.active&&r.role==='unassigned'?['request_or_approve_grant']:[])])})),
      ...grants.rows.map(r=>({raw:r,item:item(r.id,'Access request',r.status,r.version,{type:'grant',target:r.target,role:r.role,expiresAt:date(r.expires_at)},r.status==='pending'&&p.alias!==r.maker?['request_or_approve_grant']:[])}))].sort((a,b)=>a.item.id<b.item.id?-1:1).slice(0,limit);
  }
  const rows=await c.query("SELECT * FROM sec_audit WHERE org=$1 AND team=$2 AND ($3='' OR id::text=$3 OR action=$3) AND id>$4::bigint ORDER BY id LIMIT $5",[p.org,p.team,id,/^\d{1,18}$/.test(after)?after:'0',limit]);
  return rows.rows.map(r=>({raw:r,item:item(r.id,r.action,r.outcome,1,{actor:r.actor,role:r.role,objectId:r.object_id,reason:r.reason_code,time:date(r.recorded_at),...r.details})}));
}
export async function validateRefundAuthority(c,{requestId,bookingId,version,requestVersion,amountMinor,currency,beneficiary,now}){
  const r=await c.query(`SELECT 1 FROM sec_refund_requests r JOIN sec_cases cs ON cs.id=r.case_id
   JOIN sec_people m ON m.alias=r.maker JOIN sec_people a ON a.alias=r.checker
   WHERE r.id::text=$1 AND r.booking_id=$2 AND r.booking_version=$3 AND r.amount_minor=$4 AND r.currency=$5 AND r.beneficiary=$6
    AND r.version=$8 AND r.status='approved' AND m.person_id<>a.person_id AND m.active AND a.active
    AND m.version=r.maker_version AND a.version=r.checker_version AND a.role='finance'
    AND m.org=cs.org AND m.team=cs.team AND a.org=cs.org AND a.team=cs.team
    AND (m.role='manager' OR (m.role='support' AND cs.assignee=m.alias))
    AND (m.grant_until IS NULL OR m.grant_until>$7) AND (a.grant_until IS NULL OR a.grant_until>$7)
    FOR SHARE OF r,cs,m,a`,[requestId,bookingId,version,amountMinor,currency,beneficiary,now,requestVersion]);
  return r.rowCount===1;
}
const reviewReasons=new Set(['itinerary_verified','payment_verified','identity_mismatch','unable_to_verify']);
const refundReasons=new Set(['service_adjustment','supplier_disruption','incorrect_charge']);
function reasonCode(action,reason) {
  if(action==='request_refund') return refundReasons.has(reason)?reason:'service_adjustment';
  return reviewReasons.has(reason)?reason:'operator_assessment';
}
async function saveRationale(c,caseId,actor,reason,now) {
  const note=reason.replace(/[\p{Cc}\p{Cf}]/gu,' ').trim();
  if(!note||note.length>500) fail(400,'INVALID_NOTE');
  const context=randomUUID();
  const envelope=encryptField({recordId:context,field:'note',value:note});
  await c.query('INSERT INTO sec_notes(case_id,author,envelope,encryption_context,created_at) VALUES ($1,$2,$3,$4,$5)',[caseId,actor,envelope,context,now]);
}
async function perform(c,p,group,current,b,services,now){
  const r=current.raw, it=current.item, a=b.action;
  if(!allowed(a,p.role)||!it.actions.includes(a)) fail(403,'ACTION_DENIED');
  if(!Number.isSafeInteger(b.version)||b.version!==it.version) stale();
  if(['hold_release_or_decline','approve_or_reject','request_refund','request_or_approve_grant','reveal_contact','invite_suspend_revoke'].includes(a)) requireFresh(p,now);
  if(a==='assign'){
    const t=await c.query("SELECT alias FROM sec_people WHERE alias=$1 AND role='support' AND org=$2 AND team=$3 AND active AND (grant_until IS NULL OR grant_until>$4) FOR SHARE",[b.target,p.org,p.team,now]);
    if(!t.rowCount) unavailable();
    await c.query('UPDATE sec_cases SET assignee=$1,version=version+1 WHERE id=$2',[b.target,r.id]);
  }else if(a==='add_note'){
    await saveRationale(c,r.id,p.alias,b.reason || '',now);
    await c.query('UPDATE sec_cases SET version=version+1 WHERE id=$1',[r.id]);
  }else if(a==='reveal_contact'){
    if(!r.active||b.reason!=='contact_followup') fail(400,'PURPOSE_REQUIRED');
    const booking=await c.query('SELECT traveler_fields FROM travel_bookings WHERE id=$1',[r.booking_id]);
    const field=booking.rows[0]?.traveler_fields?.contactEmail;
    if(!field) fail(409,'CONTACT_UNAVAILABLE','No contact was provided for this booking.');
    it.fields.contact=decryptField({recordId:r.booking_id,field:'contactEmail',envelope:field});
    it.fields.revealExpiresAt=new Date(+new Date(now)+15000).toISOString();
    return it;
  }else if(a==='request_refund'){
    if(!Number.isInteger(b.amountMinor)||b.amountMinor<=0||b.amountMinor>r.remaining_minor||b.currency!==r.currency||!b.reason?.trim()) fail(400,'INVALID_REFUND');
    const id=randomUUID(),reason=reasonCode(a,b.reason);
    if(!refundReasons.has(b.reason)) await saveRationale(c,r.id,p.alias,b.reason,now);
    await c.query(`INSERT INTO sec_refund_requests(id,case_id,booking_id,booking_version,amount_minor,currency,beneficiary,reason_code,maker,maker_version,status)
      VALUES ($1,$2,$3,$4,$5,$6,'original_tender',$9,$7,$8,'pending')`,[id,r.id,r.booking_id,r.booking_version,b.amountMinor,b.currency,p.alias,p.version,reason]);
    await c.query('UPDATE sec_cases SET version=version+1 WHERE id=$1',[r.id]);
  }else if(a==='hold_release_or_decline'){
    if(!['release','decline'].includes(b.decision)||!b.reason?.trim()) fail(400,'DECISION_REQUIRED');
    if(!reviewReasons.has(b.reason)) await saveRationale(c,r.id,p.alias,b.reason,now);
    const resolution=await services.resolveRisk(c,{bookingId:r.booking_id,version:b.version,decision:b.decision,now});
    return item(r.id,'Booking review',resolution.status,resolution.version,{decision:b.decision});
  }else if(a==='approve_or_reject'){
    const {rows:[maker]}=await c.query('SELECT person_id FROM sec_people WHERE alias=$1 FOR SHARE',[r.maker]);
    if(!['approve','reject'].includes(b.decision)||!maker||p.person_id===maker.person_id) fail(403,'APPROVAL_DENIED');
    if(['amountMinor','beneficiary','currency','target'].some(f=>Object.hasOwn(b,f))) fail(409,'BINDING_CHANGED');
    const updated=await c.query("UPDATE sec_refund_requests SET status=$1,checker=$2,checker_version=$3,version=version+1 WHERE id=$4 RETURNING version",[b.decision==='approve'?'approved':'rejected',p.alias,p.version,r.id]);
    if(b.decision==='approve') await services.enqueueApprovedRefund(c,{bookingId:r.booking_id,version:r.booking_version,amountMinor:r.amount_minor,currency:r.currency,beneficiary:r.beneficiary,requestId:r.id,requestVersion:updated.rows[0].version,now});
  }else if(a==='reply_support_case'){
    const text=typeof b.message==='string'?b.message.replace(/\r\n?/g,'\n').trim():'';
    if(!text||text.length>2000||/[\p{Cc}\p{Cf}]/u.test(text.replace(/[\n\t]/g,''))) fail(400,'INVALID_NOTE','Write a reply of up to 2000 characters.');
    await c.query("INSERT INTO support_messages(case_id,author,body,created_at) VALUES ($1,'agent',$2,$3)",[r.id,text,now]);
    await c.query("UPDATE support_cases SET status='awaiting_traveler',version=version+1,updated_at=$2 WHERE id=$1",[r.id,now]);
  }else if(a==='resolve_support_case'){
    await c.query("INSERT INTO support_messages(case_id,author,body,created_at) VALUES ($1,'system',$2,$3)",[r.id,'The support team marked this case resolved. Reply here if you still need help.',now]);
    await c.query("UPDATE support_cases SET status='resolved',version=version+1,updated_at=$2 WHERE id=$1",[r.id,now]);
  }else if(a==='invite_suspend_revoke'){
    if(!['suspend','revoke'].includes(b.decision)||p.person_id===r.person_id) fail(403,'ACCESS_DENIED');
    if(r.role==='admin'){
      const survivor=await c.query(
        "SELECT 1 FROM sec_people WHERE active AND role='admin' AND org=$1 AND alias<>$2 AND grant_until IS NULL FOR UPDATE",
        [p.org,r.alias]);
      if(!survivor.rowCount) fail(403,'LAST_ADMIN');
    }
    await c.query("UPDATE sec_people SET active=CASE WHEN $2='suspend' THEN false ELSE active END,role=CASE WHEN $2='revoke' THEN 'unassigned' ELSE role END,grant_until=CASE WHEN $2='revoke' THEN NULL ELSE grant_until END,version=version+1 WHERE alias=$1",[r.alias,b.decision]);
  }else if(a==='request_or_approve_grant'){
    if(b.decision==='request'){
      if(!allRoles.includes(b.role)||r.role!=='unassigned'||p.person_id===r.person_id||!r.active) fail(403,'GRANT_DENIED');
      await ensureCompatibleGrant(c,r,b.role,now);
      const id=randomUUID(),expiry=new Date(+new Date(now)+86400000);
      await c.query(`INSERT INTO sec_grant_requests(id,target,target_version,role,org,team,maker,maker_version,expires_at,status) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,'pending')`,[id,r.alias,r.version,b.role,p.org,r.team,p.alias,p.version,expiry]);
      return item(id,'Access request','pending',1,{type:'grant',target:r.alias,role:b.role,expiresAt:date(expiry)});
    }
    if(b.decision!=='approve'||r.status!=='pending'||+new Date(r.expires_at)<=+new Date(now)) fail(403,'GRANT_DENIED');
    const principals=await c.query('SELECT * FROM sec_people WHERE alias IN ($1,$2) FOR UPDATE',[r.maker,r.target]);
    const maker=principals.rows.find(x=>x.alias===r.maker), target=principals.rows.find(x=>x.alias===r.target);
    if(!maker?.active||maker.role!=='admin'||maker.version!==r.maker_version||maker.org!==p.org||maker.grant_until&&+new Date(maker.grant_until)<=+new Date(now)||!target?.active||target.role!=='unassigned'||target.version!==r.target_version||target.org!==p.org||target.team!==r.team||new Set([maker.person_id,p.person_id,target.person_id]).size!==3) fail(403,'GRANT_DENIED');
    await ensureCompatibleGrant(c,target,r.role,now);
    await c.query('UPDATE sec_people SET role=$1,grant_until=$2,version=version+1 WHERE alias=$3',[r.role,r.expires_at,r.target]);
    await c.query("UPDATE sec_grant_requests SET checker=$1,status='approved',version=version+1 WHERE id=$2",[p.alias,r.id]);
  }
  return (await records(c,p,group,it.id))[0]?.item || item(it.id,it.title,'updated',it.version+1,{});
}
async function ensureCompatibleGrant(connection, target, newRole, now) {
  const { rows } = await connection.query(
    `SELECT role,team FROM sec_people WHERE person_id=$1 AND org=$2 AND active AND alias<>$3
     AND role<>'unassigned' AND (grant_until IS NULL OR grant_until>$4) FOR SHARE`,
    [target.person_id,target.org,target.alias,now]);
  if (rows.some(({role,team}) => (target.team===team || [role,newRole].includes('admin')) && conflictingRoles(role,newRole))) {
    fail(403,'GRANT_CONFLICT');
  }
}

async function invite(connection, actor, command, now) {
  if (actor.role!=='admin' || command.action!=='invite_suspend_revoke' || command.decision!=='invite') unavailable();
  if (command.version !== 0) stale();
  requireFresh(actor,now);
  if (!/^[a-zA-Z][a-zA-Z0-9_]{2,39}$/.test(command.target ?? '')) fail(400,'INVALID_ALIAS');
  const created=await connection.query(
    `INSERT INTO sec_people(alias,person_id,audience,role,org,team) VALUES ($1,$1,'staff','unassigned',$2,$3)
     ON CONFLICT DO NOTHING`,[command.target,actor.org,actor.team]);
  if (!created.rowCount) fail(409,'UNAVAILABLE');
  return item(command.target,command.target,'active',1,{type:'member',role:'unassigned',team:actor.team});
}

async function workspaceCounts(connection, actor) {
  const count = async (sql, parameters) => (await connection.query(sql,parameters)).rows[0].total;
  const scope = [actor.org,actor.team];
  const counts = {};
  if (allowed('list_lookup',actor.role) || allowed('list_assigned',actor.role)) {
    const group = actor.role==='risk_analyst' ? 'risk' : 'cases';
    counts[group] = await count('SELECT count(*)::int AS total FROM (' + caseSql + ') scoped', [...scope,actor.role,actor.alias]);
  } else if (allowed('list_pending',actor.role)) {
    counts.refunds = await count('SELECT count(*)::int AS total FROM (' + refundSql + " AND r.status='pending') scoped", scope);
  } else if (allowed('invite_suspend_revoke',actor.role)) {
    counts.access = await count("SELECT count(*)::int AS total FROM sec_people WHERE audience='staff' AND org=$1", [actor.org]);
  } else if (allowed('read_filtered_history',actor.role)) {
    counts.audit = await count('SELECT count(*)::int AS total FROM sec_audit WHERE org=$1 AND team=$2', scope);
  }
  if (allowed('list_support_cases',actor.role)) {
    counts.support = await count('SELECT count(*)::int AS total FROM (' + supportSql + " AND sc.status='open') scoped", scope);
  }
  return { counts };
}

async function accountForLookup(connection, actor, now) {
  const time = new Date(Math.floor(+now/60_000)*60_000);
  await connection.query('DELETE FROM sec_lookup_attempts WHERE window_start<$1', [new Date(+time-60_000)]);
  const result = await connection.query(
    `INSERT INTO sec_lookup_attempts AS a(alias,window_start) VALUES($1,$2)
     ON CONFLICT(alias,window_start) DO UPDATE SET attempts=a.attempts+1 WHERE a.attempts<31 RETURNING attempts`,
    [actor.alias,time]);
  return result.rows[0]?.attempts<=30;
}

function mutationAudit(action, command, row, response, p) {
  const details = {version:command.version};
  let reasonCode = command.decision;
  if (action==='assign') {
    reasonCode='reassign';
    details.previousAssignee=row.assignee;
    details.assignee=command.target;
  } else if (action==='request_refund' || action==='approve_or_reject') {
    reasonCode=action==='request_refund'?(refundReasons.has(command.reason)?command.reason:'service_adjustment'):command.decision;
    details.bookingId=row.booking_id;
    details.amountMinor=command.amountMinor??row.amount_minor;
    details.currency=row.currency;
    details.beneficiary='original_tender';
    details.maker=row.maker??p.alias;
    if (action==='approve_or_reject') details.checker=p.alias;
  } else if (action==='hold_release_or_decline') {
    reasonCode=reviewReasons.has(command.reason)?command.reason:'operator_assessment';
    details.decision=command.decision;
  } else if (action==='add_note') reasonCode='case_note';
  else if (action==='reply_support_case') reasonCode='support_reply';
  else if (action==='resolve_support_case') reasonCode='support_resolved';
  else if (action==='reveal_contact') reasonCode='contact_followup';
  else if (action==='request_or_approve_grant') {
    details.maker=row.maker??p.alias;
    if (command.decision==='approve') details.checker=p.alias;
  }
  return {reasonCode,details,objectId:response.id};
}

function validateCommand(body) {
  const allowedFields=['action','reason','version','target','role','decision','amountMinor','currency','message'];
  for (const field of Object.keys(body)) {
    if (!allowedFields.includes(field)) fail(400,'INVALID_COMMAND');
    if (!['version','amountMinor'].includes(field) && (typeof body[field]!=='string' || body[field].length>(field==='message'?2000:500))) {
      fail(400,'INVALID_COMMAND');
    }
  }
}

export async function staffRoute(ctx) {
  const {request,method,path,body={},database,services,now=new Date()}=ctx;
  const match=/^\/v1\/staff(?:\/(cases|risk|refunds|access|audit|support)(?:\/([^/]+))?)?$/.exec(path);
  if (!match) return null;
  const [,group='workspace',id='']=match;
  const q=ctx.query instanceof URLSearchParams?ctx.query:new URLSearchParams(ctx.query);
  const lookup=id||q.get('q')||'';
  const action=method==='GET' ? group==='workspace'?'open_workspace':(id&&detailActions[group])||listActions[group] : body.action;
  const entryAction=group==='workspace'?'open_workspace':listActions[group];
  const result=await transaction(database,async c=>{
    let p;
    try { p=await authenticate({request,database:c,audience:'staff',now}); }
    catch (error) {
      if (error.status!==401) throw error;
      await writeAudit(c,{action,objectId:group,reasonCode:error.code,outcome:'deny',now});
      return {error};
    }
    if (group==='access' && method==='POST' && p.role==='admin') {
      await c.query("SELECT pg_advisory_xact_lock(hashtextextended($1,0))",['staff-access:'+p.org]);
    }
    // Retain the current grant lock through the response projection and its audit record.
    const scope=await c.query('SELECT 1 FROM sec_people WHERE alias=$1 AND version=$2 AND active FOR SHARE',[p.alias,p.version]);
    const permitted=scope.rowCount===1&&allowed(entryAction,p.role);
    const withinLimit=permitted && method==='GET' && lookup ? await accountForLookup(c,p,now) : true;
    await c.query('SAVEPOINT staff_execution');
    try {
      if (!permitted) unavailable();
      if (!withinLimit) fail(429,'LOOKUP_LIMIT','Try this lookup again in a minute.');
      if (method==='POST') validateCommand(body);
      let response, audit;
      if (group==='workspace' && method==='GET') {
        response=await workspaceCounts(c,p);
        audit={objectId:'workspace',reasonCode:'scoped_query'};
      } else if (group==='access' && method==='POST' && !id) {
        response=await invite(c,p,body,now);
        audit=mutationAudit(action,body,{},response,p);
      } else {
        const after=q.get('cursor')||'';
        const limit=Number(q.get('limit')||40);
        if (lookup.length>100||after.length>100||!Number.isInteger(limit)||limit<1||limit>100||id&&after) fail(400,'INVALID_QUERY');
        const rows=await records(c,p,group,lookup,id?1:limit+1,after,method==='POST');
        if (id&&!rows.length) unavailable();
        if (method==='GET' && allowed(action,p.role)) {
          response=id?rows[0].item:{items:rows.slice(0,limit).map(r=>r.item),nextCursor:rows.length>limit?rows[limit-1].item.id:null};
          audit={objectId:id&&rows[0]?rows[0].item.id:group,reasonCode:'scoped_query'};
        } else if (method==='POST'&&id) {
          response=await perform(c,p,group,rows[0],body,services,now);
          audit=mutationAudit(action,body,rows[0].raw,response,p);
        } else fail(405,'METHOD_UNAVAILABLE');
      }
      await writeAudit(c,{actorId:p.alias,role:p.role,action,...audit,outcome:'allow',now});
      return {status:200,body:response};
    } catch (error) {
      if (!Number.isInteger(error.status)||error.status>=500) throw error;
      await c.query('ROLLBACK TO SAVEPOINT staff_execution');
      await writeAudit(c,{actorId:p.alias,role:p.role,action,objectId:group,reasonCode:error.code,outcome:'deny',now});
      return {error};
    }
  });
  if (result.error) throw result.error;
  return result;
}
