import {mediaURL} from './media.mjs';
import {unavailable} from '../../errors.mjs';

const day = 86400000;
export async function published(db) {
  const {rows:[release]}=await db.query('SELECT revision,manifest FROM discovery_releases WHERE current_release');
  if(!release)throw unavailable();
  return release;
}

// Aggregate daily counts only. Individual customer queries are never recorded here.
export async function countDestination(db, query, now) {
  const value=query.destination?.trim();
  if(!value || query.cursor) return;
  await db.query(`INSERT INTO destination_metrics(destination_id,day,searches)
    SELECT d->>'id',$2::date,1 FROM discovery_releases r, jsonb_array_elements(r.manifest->'destinations') d
    WHERE r.current_release AND (lower(d->>'name')=lower($1) OR (d->>'code'=upper($1) AND d->>'action'='search_flights'))
    ON CONFLICT(day,destination_id) DO UPDATE SET searches=destination_metrics.searches+1`,[value,now.toISOString().slice(0,10)]);
}

export async function rankDestinations(db,now) {
  await db.query(`WITH demand AS (
    SELECT destination_id, sum(exp(-0.08*($1::date-day))*searches) AS n FROM destination_metrics
    WHERE day BETWEEN $1::date-29 AND $1::date GROUP BY 1
  ), likes AS (
    SELECT destination_id,sum(exp(-0.08*($1::date-created_at::date))) AS n FROM platform_favorites
    WHERE created_at >= $1::date-29 GROUP BY 1
  ), totals AS (
    SELECT id,coalesce(demand.n,0) AS searches,coalesce(likes.n,0) AS saves FROM destinations
    LEFT JOIN demand ON demand.destination_id=id LEFT JOIN likes ON likes.destination_id=id WHERE active
  )
  INSERT INTO discovery_rank SELECT id,
    0.6*searches/greatest(10,max(searches) over())+0.4*saves/greatest(5,max(saves) over()), now()
  FROM totals ON CONFLICT(destination_id) DO UPDATE SET score=excluded.score,refreshed_at=excluded.refreshed_at`,
  [now.toISOString().slice(0,10)]);
  await db.query('DELETE FROM destination_metrics WHERE day < $1::date-30',[now.toISOString().slice(0,10)]);
}
export async function home(db,config,now,locale='en') {
  const {revision,manifest:m}=await published(db);
  const rows=await db.query('SELECT destination_id,score FROM discovery_rank');
  const score=new Map(rows.rows.map(r=>[r.destination_id,r.score]));
  const byId=new Map(m.destinations.map(({id,name,region,country,action,code,photo,translations})=>{
    const translated=Object.hasOwn(translations??{},locale)?translations[locale]:null;
    const url=w=>mediaURL(config,photo.variants[w]);
    return [id,{id,name:translated?.name??name,region,country,action,code,
      image:{url:url(640),small:url(320),large:url(960),alt:translated?.alt??photo.alt,credit:photo.credit}}];
  }));
  const popular=m.collections.popular.map((id,i)=>({id,rank:(score.get(id)??0)+.20/(i+1)}))
    .sort((a,b)=>b.rank-a.rank).map(r=>byId.get(r.id));
  const date=n=>new Date(+now+day*n).toISOString().slice(0,10);
  const first=1+(11-now.getUTCDay())%7;
  const {origin,destination,pickup,flightLead,stayLead,nights,guests,weekendCount}=m.defaults;
  const defaults={origin,destination,pickup,guests,flightDate:date(flightLead),stayStart:date(stayLead),stayEnd:date(stayLead+nights),
    weekends:Array.from({length:weekendCount},(_,i)=>({start:date(first+7*i),end:date(first+7*i+2)}))};
  const routes=m.routes.map(([from,id])=>{const d=byId.get(id);return {origin:from,destination:d.code,city:d.name,image:d.image}});
  const drives=m.drives.map(([city,id])=>{const d=byId.get(id);return {city,place:d.name,code:d.code,image:d.image}});
  const plans=m.plans.map(([destinationId,offset,length])=>({destinationId,start:date(offset),end:date(offset+length),guests}));
  return {feed:{revision,defaults,routes,drives,plans,destinations:popular},byId,collections:m.collections};
}
