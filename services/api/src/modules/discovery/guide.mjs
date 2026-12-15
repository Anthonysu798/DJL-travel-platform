// Public editorial records only. No fare, availability or customer data.
import {createHash} from 'node:crypto';
import {invalid,optionalInteger,strictFields} from '../../validation/schema.mjs';
import {mediaURL} from './media.mjs';
import {published} from './feed.mjs';
const fold=s=>String(s??'').normalize('NFD').replace(/\p{M}/gu,'').trim().toLowerCase();
const cache=new WeakMap();
export async function currentGuide(database){
 const hit=cache.get(database);
 if(hit?.until>Date.now())return hit.promise;
 const promise=published(database).catch(error=>{cache.delete(database);throw error;});
 cache.set(database,{until:Date.now()+30000,promise});
 return promise;
}
export function guidePage({manifest,revision},config,query={}){
 strictFields(query,['q','cursor','limit','region','mood','locale']);
 const limit=optionalInteger(query.limit,{min:1,max:48,field:'limit'})??16;
 const {q,region,mood,locale='en'}=query;
 const key=createHash('sha256').update(JSON.stringify([revision,q,region,mood,locale])).digest('hex').slice(0,20);
 const [hash,index]=String(query.cursor??key+'.0').split('.');
 const offset=Number(index);
 if(hash!==key||!Number.isSafeInteger(offset)||offset<0||(query.cursor&&query.cursor!==key+'.'+offset))throw invalid('INVALID_QUERY','Invalid guide cursor.');
 const list=manifest.destinations.filter(d=>d.guide&&(!region||region===d.guide.region)&&(!mood||d.guide.moods.includes(mood))&&
 (!q||fold([d.name,d.country,d.code,d.guide.region,d.guide.plan,d.translations?.[locale]?.name,...d.guide.moods].join(' ')).includes(fold(q))));
 if(offset>list.length)throw invalid('INVALID_QUERY','Invalid guide cursor.');
 const items=list.slice(offset,offset+limit).map(d=>{
 const g=d.guide,p=d.photo;
 return {id:d.id,name:d.translations?.[locale]?.name??d.name,country:d.country,region:g.region,airport:d.code,nights:g.nights,moods:g.moods,gateway:g.gateway,idea:g.idea,plan:g.plan,
 photo:mediaURL(config,p.variants[960]),thumbnail:mediaURL(config,p.variants[320]),credit:p.credit,source:p.source,license:p.license,terms:p.terms??'',updated:g.updated,bundled:g.bundled===true};
 });
 return {revision,total:list.length,items,nextCursor:offset+limit<list.length?key+'.'+(offset+limit):null};
}
