// Offline publication. Only local files in the manifest's photos directory are accepted.
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {mkdir,readFile,realpath,writeFile} from 'node:fs/promises';
import {dirname,join,resolve} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {transaction} from '../src/modules/transaction.mjs';
import {localMedia,widths} from '../src/modules/discovery/media.mjs';
import {hasRentalLocation} from '../src/integrations/travel/shared/rental-locations.mjs';
const defaultManifest=fileURLToPath(new URL('../../../packages/travel-data/catalog.json',import.meta.url));
const hash=value=>createHash('sha256').update(value).digest('hex');
const ensure=(ok,msg)=>{if(!ok)throw new Error('Invalid catalog: '+msg)};
const text=x=>typeof x==='string'&&x.trim()&&x.length<=300;
const airport=x=>typeof x==='string'&&/^[A-Z]{3}$/.test(x);
export function validate(m){
  const ids=new Set();
  for(const d of m.destinations) {
    ensure(/^[a-z0-9-]{1,100}$/.test(d.id)&&!ids.has(d.id),'duplicate or invalid slug');
    ids.add(d.id);
    ensure([d.name,d.region,d.country].every(text)&&airport(d.code),'place');
    ensure(['search_cars','search_flights','search_hotels'].includes(d.action),'action');
    ensure(d.action!=='search_cars'||hasRentalLocation(d.code),'counter');
    if(d.guide){
      const g=d.guide;
      ensure([g.region,g.idea,g.plan,g.updated].every(text)&&typeof g.gateway==='boolean'&&Number.isInteger(g.nights)&&[2,3,4,6].includes(g.nights)&&Array.isArray(g.moods)&&g.moods.length&&g.moods.every(text),'editorial guide');
    }
    const p=d.photo;
    ensure(/^[a-z0-9-]+\.(webp|jpg|png)$/.test(p.file)&&[p.alt,p.source,p.license,p.credit].every(text)&&new URL(p.source).protocol==='https:','rights');
    for(const [locale,v] of Object.entries(d.translations??{}))ensure(/^(en|es|fr|zh-Hans|zh-Hant)$/.test(locale)&&text(v.name)&&text(v.alt),'translation');
  }
  const positive=n=>Number.isInteger(n)&&n>0&&n<=365;
  const defaults=m.defaults;
  ensure(airport(defaults.origin)&&airport(defaults.destination)&&defaults.origin!==defaults.destination&&hasRentalLocation(defaults.pickup),'defaults');
  ensure(['stayLead','flightLead','weekendCount','guests','nights'].every(k=>positive(defaults[k]))&&defaults.guests<=4&&defaults.nights<=30&&defaults.weekendCount<=8,'date bounds');
  ensure(m.collections.popular.length&&m.routes.length>0&&m.routes.length<=12&&m.drives.length&&m.plans.length,'collections');
  for(const [name,items] of Object.entries(m.collections))ensure(/^[a-z0-9-]+$/.test(name)&&!['routes','drives','plans'].includes(name)&&new Set(items).size===items.length&&items.every(x=>ids.has(x)),'collection');
  for(const [origin,id] of m.routes)ensure(airport(origin)&&ids.has(id)&&origin!==m.destinations.find(d=>d.id===id).code,'route');
  for(const [city,id] of m.drives)ensure(text(city)&&ids.has(id)&&hasRentalLocation(m.destinations.find(d=>d.id===id).code),'drive');
  for(const [id,offset,nights] of m.plans)ensure(ids.has(id)&&positive(offset)&&positive(nights)&&nights<=30,'plan');
}
export async function prepare(path=defaultManifest,{write=false,dir=process.env.DJL_MEDIA_ROOT||localMedia,bucket=process.env.DJL_MEDIA_BUCKET}={}){
  const manifest=JSON.parse(await readFile(path,'utf8'));
  validate(manifest);
  const photos=await realpath(join(dirname(path),'photos'));
  if(write)await mkdir(dir,{recursive:true});
  for(const d of manifest.destinations){
    const p=d.photo;
    const filename=await realpath(join(photos,p.file));
    ensure(dirname(filename)===photos,'image path');
    const bytes=await readFile(filename);
    ensure(bytes.length>0&&bytes.length<20000000,'image size');
    p.digest=hash(bytes); p.variants={};
    for(const width of widths){
      const key=p.digest+'-'+width;
      p.variants[width]=key;
      if(!write)continue;
      const image=execFileSync('magick',['-limit','memory','128MiB',filename+'[0]','-auto-orient','-strip','-resize',width+'x>','-quality','84','webp:-'],{maxBuffer:16000000});
      const dest=join(dir,key+'.webp');
      await writeFile(dest,image);
      if(bucket){
        ensure(/^[a-z0-9.-]+$/.test(bucket)&&process.env.DJL_MEDIA_ORIGIN?.startsWith('https://'),'bucket and media origin');
        execFileSync('aws',['s3','cp',dest,'s3://'+bucket+'/'+key+'.webp','--content-type','image/webp','--cache-control','public,max-age=31536000,immutable',...(process.env.DJL_S3_ENDPOINT?['--endpoint-url',process.env.DJL_S3_ENDPOINT]:[])],{stdio:'pipe'});
      }
    }
  }
  return {manifest,revision:hash(JSON.stringify(manifest))};
}
export async function publish(database,prepared,{bootstrap=false}={}){
  return transaction(database,async c=>{
    await c.query("SELECT pg_advisory_xact_lock(hashtext('discovery-publish'))");
    if(bootstrap){
      const active=await c.query('SELECT revision FROM discovery_releases WHERE current_release');
      if(active.rowCount)return active.rows[0].revision;
    }
    const {revision,manifest:m}=prepared;
    if(!m){
      const r=await c.query('SELECT manifest FROM discovery_releases WHERE revision=$1',[revision]);
      ensure(r.rowCount,'rollback revision');
      prepared.manifest=r.rows[0].manifest;
    }else{
      await c.query('INSERT INTO discovery_releases(revision,manifest) VALUES ($1,$2) ON CONFLICT DO NOTHING',[revision,m]);
      for(const d of m.destinations){
        const p=d.photo;
        await c.query('INSERT INTO destinations(id) VALUES ($1) ON CONFLICT DO NOTHING',[d.id]);
        await c.query('INSERT INTO media_assets VALUES($1,$2,$3,$4,$5,$6) ON CONFLICT DO NOTHING',[p.digest,p.source,p.credit,p.license,p.variants,p.focus??{x:.5,y:.5}]);
        await c.query('INSERT INTO destination_media VALUES ($1,$2,$3) ON CONFLICT DO NOTHING',[revision,d.id,p.digest]);
        for(const [lang,v] of Object.entries({en:{name:d.name,alt:p.alt},...d.translations}))
          await c.query('INSERT INTO destination_translations VALUES($1,$2,$3,$4,$5) ON CONFLICT DO NOTHING',[revision,d.id,lang,v.name,v.alt]);
      }
      for(const [key,items] of Object.entries({...m.collections,routes:m.routes,drives:m.drives,plans:m.plans})){
        await c.query('INSERT INTO discovery_collections VALUES ($1,$2) ON CONFLICT DO NOTHING',[revision,key]);
        for(const [i,item] of items.entries())await c.query('INSERT INTO discovery_items VALUES($1,$2,$3,$4,$5) ON CONFLICT DO NOTHING',[revision,key,i,typeof item==='string'?item:item[key==='plans'?0:1],JSON.stringify(item)]);
      }
    }
    await c.query('UPDATE discovery_releases SET current_release=false WHERE current_release');
    await c.query('UPDATE discovery_releases SET current_release=true WHERE revision=$1',[revision]);
    await c.query('UPDATE destinations SET active=(id=ANY($1::text[]))',[prepared.manifest.destinations.map(d=>d.id)]);
    return revision;
  });
}
if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url){
  const [mode='preview',arg]=process.argv.slice(2);
  ensure(['preview','bootstrap','publish','rollback','history'].includes(mode),'mode');
  if(mode==='preview'||mode==='publish'){
    const release=await prepare(arg?resolve(arg):defaultManifest,{write:mode==='publish'});
    if(mode==='publish'){const db=(await import('../src/db.mjs')).openDatabase();try{await publish(db,release)}finally{await db.end()}}
    console.log(mode,release.revision,release.manifest.destinations.length,'destinations');
  }else{
    const db=(await import('../src/db.mjs')).openDatabase();
    try{
      if(mode==='bootstrap'){
        const active=await db.query('SELECT revision FROM discovery_releases WHERE current_release');
        if(!active.rowCount)await publish(db,await prepare(defaultManifest,{write:true}),{bootstrap:true});
      }else if(mode==='history')console.table((await db.query('SELECT revision,published_at,current_release FROM discovery_releases ORDER BY published_at DESC')).rows);
      else console.log('activated',await publish(db,{revision:arg}));
    }finally{await db.end()}
  }
}
