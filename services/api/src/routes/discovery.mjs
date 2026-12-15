import {guidePage,currentGuide} from '../modules/discovery/guide.mjs';
import {createHash} from 'node:crypto';
import {ServiceError,unavailable} from '../errors.mjs';
import {home} from '../modules/discovery/feed.mjs';
import {servePhoto} from '../modules/discovery/media.mjs';
import {catalogRoutes} from './catalog.mjs';

export function discoveryRoutes(deps){
  const {database,config}=deps;
  const search=catalogRoutes(deps);
  let active;
  async function deals(feed,now){
    const key=feed.revision+feed.defaults.flightDate;
    if(active?.key===key && (active.pending || active.until>+now)) return active.result;
    const entry={key,pending:true,until:+now+120000};
    active=entry;
    entry.result=Promise.allSettled(feed.routes.map(async ({origin,destination})=>{
      const response=await search({method:'GET',path:'/v1/flights',now,query:{
        origin,destination,journey:'one-way',startDate:feed.defaults.flightDate,cabin:'economy',guests:'1',sort:'price',limit:'50'}});
      return response.body.items.find(item=>item.capabilities.includes('book')&&
        (!item.details.expiresAt||Date.parse(item.details.expiresAt)>+now));
    })).then(answers=>{
      if(answers.every(a=>a.status==='rejected')) throw new ServiceError('PROVIDER_UNAVAILABLE',503);
      const items=answers.flatMap(a=>a.status==='fulfilled'&&a.value?[a.value]:[]);
      for(const item of items)if(item.details.expiresAt)entry.until=Math.min(entry.until,Date.parse(item.details.expiresAt));
      return {items,nextCursor:null};
    }).catch(e=>{entry.until=0; throw e}).finally(()=>{entry.pending=false});
    return entry.result;
  }
  return async ({method,path,query,now})=>{
    if(method!=='GET'||!/^\/v1\/(?:media\/[^/]+|discovery\/(?:guide|home|flight-deals|weekend-drives|collections\/[^/]+)|destinations(?:\/[^/]+)?)$/.test(path))return null;
    if(!config.discoveryEnabled) throw unavailable();
    if(path==='/v1/discovery/guide')return {status:200,body:guidePage(await currentGuide(database),config,query)};
    if(path.startsWith('/v1/media/'))return servePhoto(config,path.slice(10));
    const {feed,byId,collections}=await home(database,config,now,query.locale);
    let body;
    if(path==='/v1/discovery/flight-deals')return {status:200,body:await deals(feed,now)};
    if(path==='/v1/discovery/home')body=feed;
    else if(path==='/v1/discovery/weekend-drives')body={items:feed.drives};
    else if(path==='/v1/destinations')body={items:[...byId.values()]};
    else if(['/v1/destinations/popular','/v1/discovery/collections/popular'].includes(path))body={items:feed.destinations};
    else{
      const id=path.split('/').at(-1);
      if(path.startsWith('/v1/destinations/'))body=byId.get(id);
      else if(Object.hasOwn(collections,id))body={items:collections[id].map(slug=>byId.get(slug))};
      if(!body)throw unavailable();
    }
    return {status:200,body,etag:'"'+createHash('sha256').update(JSON.stringify(body)).digest('hex')+'"'};
  };
}
