"use client";
import {useEffect, useState, useRef} from "react";
import type {Destination, DiscoveryHome, FareWatch, FareWatchRequest, HistoryEntry, HistoryEntryRequest, InboxItem} from "@contract";
import Link from "next/link";
import {client,ApiError} from "@/lib/http";
import {useCopy} from "@/i18n/client";
import {isSearchKind} from "@/lib/products";
import {dateOnly} from "@/lib/format";
import {destinationLink,flightLink,historyLink,photoPath} from "./platform";

// Coalesce the initial guest lookup across the inbox and the card strip.
// A second 401 arriving late must not replace a newly issued guest cookie.
let guestLookup: ReturnType<typeof client.favorites> | undefined;
function favorites(signed:boolean) {
  if(signed)return client.favorites();
  return guestLookup ??= client.favorites().catch(async e=>{
    if(!(e instanceof ApiError)||e.status!==401)throw e;
    await client.guestSession({});
    return client.favorites();
  }).finally(()=>{guestLookup=undefined});
}
export function Discover({feed,signed,library=false}:{feed:DiscoveryHome;signed:boolean;library?:boolean}){
  const tx=useCopy();
  const [likes,setLikes]=useState<string[]>([]);
  const [only,setOnly]=useState(library);
  const [ready,setReady]=useState(false);
  const [error,setError]=useState(false);
  const [busy,setBusy]=useState(false);
  const [week,setWeek]=useState(0);
  const [imageErrors,setImageErrors]=useState<string[]>([]);
  const current=useRef(0);
  useEffect(()=>{
    setReady(false);
    setLikes([]);
    const refresh=()=>{
      const n=++current.current;
      favorites(signed).then(r=>{
        if(n===current.current){setLikes(r.items.map(i=>i.id));setReady(true);setError(false)}
      }).catch(()=>{
        if(n!==current.current)return;
        setReady(false);setLikes([]);setError(true);
      });
    };
    refresh();window.addEventListener("focus",refresh);
    return ()=>{current.current++;window.removeEventListener("focus",refresh)};
  },[signed]);
  async function toggle(d:Destination){
    if(busy||!ready)return;
    const n=++current.current;
    const saved=likes.includes(d.id);
    setBusy(true);setError(false);
    setLikes(saved?likes.filter(id=>id!==d.id):[d.id,...likes]);
    try{
      const next=await (saved?client.deleteFavorite("travel","destination",d.id):client.saveFavorite("travel","destination",d.id,{}));
      if(n===current.current)setLikes(next.items.map(i=>i.id));
    }catch{if(n===current.current){setLikes(likes);setError(true)}}
    finally{setBusy(false)}
  }
  const selected=feed.defaults.weekends[week];
  return <section className="wrap home-section djl-discovery" id="destinations">
    <div className="home-head"><h2 className="home-title">{tx(only?"Saved destinations":"Popular destinations")}</h2>
      <button className="pill-link" aria-pressed={only} onClick={()=>setOnly(!only)}>{tx(only?"View all destinations":"Saved destinations")} ({likes.length})</button></div>
    {error&&<p role="alert">{tx("Couldn’t update. Please retry.")} <button onClick={()=>location.reload()}>{tx("Retry")}</button></p>}
    {only&&ready&&!likes.length&&<p>{tx("No saved destinations")}</p>}
    <div className="discovery-strip">
      {feed.destinations.filter(d=>!only||likes.includes(d.id)).map(d=>{
        const href=destinationLink(d,feed),saved=likes.includes(d.id);
        if(!href)return null;
        return <article key={d.id}>
          <Link href={href} prefetch={false}>
            {!imageErrors.includes(d.id)&&photoPath(d.image.url)&&
              // eslint-disable-next-line @next/next/no-img-element
              <img src={photoPath(d.image.url)} alt={d.image.alt} loading="lazy" onError={()=>setImageErrors(ids=>[...ids,d.id])}/>}
            <strong>{tx(d.name)}</strong><small>{tx(d.region)} · {tx(d.country)}</small>
          </Link>
          <button aria-pressed={saved} aria-label={tx(saved?"Remove from saved":"Save")+" "+d.name} disabled={!ready||busy} onClick={()=>toggle(d)}>{saved?"♥":"♡"}</button>
        </article>
      })}
    </div>
    {!library&&<>
    <div className="home-head"><h2 className="home-title">{tx("Continue planning")}</h2><Link href="/saved">{tx("Notifications")} ↗</Link></div>
    <div className="discovery-plans">{feed.plans.map(p=>{
      const d=feed.destinations.find(a=>a.id===p.destinationId);
      if(!d)return null;
      const href=destinationLink(d,{...feed,defaults:{...feed.defaults,stayStart:p.start,stayEnd:p.end,flightDate:p.start,guests:p.guests,weekends:[p]}});
      return href&&<Link key={p.destinationId} href={href} prefetch={false}>{tx(d.name)} · {tx(dateOnly(p.start))} ↗</Link>
    })}</div>
    {isSearchKind("cars") && feed.drives.length > 0 && selected && <>
    <h2 className="home-title">{tx("Weekend drives")}</h2>
    <div className="discovery-plans">{feed.defaults.weekends.map((w,i)=><button key={w.start} aria-pressed={week===i} onClick={()=>setWeek(i)}>{tx(dateOnly(w.start))} – {tx(dateOnly(w.end))}</button>)}</div>
    <div className="discovery-plans">{feed.drives.map(d=><Link key={d.code+d.place} prefetch={false} href={"/cars?"+new URLSearchParams({pickup:d.code,pickupDate:selected.start,dropoffDate:selected.end})}>{tx(d.city)} → {tx(d.place)} · {d.code} ↗</Link>)}</div>
    </>}
    </>}
  </section>
}

export function Library({offerMerge,signed}:{offerMerge:boolean;signed:boolean}){
  const tx=useCopy();
  const [show,setShow]=useState(offerMerge);
  const [history,setHistory]=useState<HistoryEntry[]>([]);
  const [sync,setSync]=useState(false);
  const [watches,setWatches]=useState<FareWatch[]>([]);
  const [events,setEvents]=useState<InboxItem[]>([]);
  const [cursor,setCursor]=useState<string|null>(null);
  const [count,setCount]=useState(0);
  const [error,setError]=useState(false);
  const [busy,setBusy]=useState(false);
  const revision = useRef(0);
  const changing = useRef(false);
  function clearPrivate() {
    setHistory([]); setSync(false); setWatches([]); setEvents([]);
    setCursor(null); setCount(0);
  }
  async function load(next?:string) {
    const request = ++revision.current;
    try {
      const account = signed
        ? await Promise.all([client.preferences(),client.searchHistory(),client.fareWatches()])
        : null;
      if (!signed) await favorites(false);
      if (request !== revision.current) return;
      const n = await client.notifications(next ? {cursor:next} : {});
      if (request !== revision.current) return;
      if (account) {
        const [p,h,w] = account;
        setHistory(h.items); setSync(p.syncHistory); setWatches(w.items);
      }
      setCount(n.unreadCount);
      setEvents(old => next ? [...old,...n.items] : n.items);
      setCursor(n.nextCursor); setError(false);
    } catch {
      if (request !== revision.current) return;
      clearPrivate(); setError(true);
    }
  }
  useEffect(()=>{
    clearPrivate();
    const refresh=()=>{if(!document.hidden && !changing.current) void load()};
    refresh();window.addEventListener("focus",refresh);const interval=setInterval(refresh,60000);
    return ()=>{revision.current++;clearInterval(interval);window.removeEventListener("focus",refresh)};
  },[signed]);
  async function change(task:()=>Promise<unknown>,next?:string){
    if(changing.current)return;
    const request = ++revision.current;
    changing.current=true;setBusy(true);setError(false);
    try{
      await task();
      if(request===revision.current)await load(next);
    }catch(e){
      if(request===revision.current){
        if(e instanceof ApiError && [401,403].includes(e.status))clearPrivate();
        setError(true);
      }
    }finally{
      changing.current=false;setBusy(false);
    }
  }
  return <section className="wrap djl-library">
    {error&&<p role="alert">{tx("Couldn’t update. Please retry.")} <button onClick={()=>change(async()=>{})}>{tx("Retry")}</button></p>}
    {show&&<div><h2>{tx("Save guest favorites to your account?")}</h2>
      <button disabled={busy} onClick={()=>change(async()=>{await client.mergeFavorites({consent:true});setShow(false);location.reload()})}>{tx("Add favorites")}</button>
      <button onClick={()=>setShow(false)}>{tx("Not now")}</button></div>}
    <h2>{tx("Notifications")} ({count})</h2>
    {count>0&&<button disabled={busy} onClick={()=>change(()=>client.readAllNotifications({}))}>{tx("Mark all as read")}</button>}
    {!events.length&&<p>{tx("No new notifications")}</p>}
    {events.map(n=>{
      const w=watches.find(v=>v.id===n.resourceId);
      return <div key={n.id}><a href={w?flightLink(w):n.target==="saved"?"#destinations":"/trips"} onClick={e=>{
          if(n.read||e.metaKey||e.ctrlKey||e.shiftKey)return;
          e.preventDefault();
          const href=e.currentTarget.href;
          void change(()=>client.readNotification(n.id,{})).then(()=>location.assign(href));
        }}>
        {n.read?"":"● "}{tx(n.title)} · {tx(n.detail)}</a>
        {!n.read&&<button disabled={busy} onClick={()=>change(()=>client.readNotification(n.id,{}))}>{tx("Mark as read")}</button>}
        <button disabled={busy} onClick={()=>change(()=>client.dismissNotification(n.id))}>{tx("Remove notification")}</button></div>
    })}
    {cursor&&<button disabled={busy} onClick={()=>change(async()=>{},cursor)}>{tx("Load more")}</button>}
    {signed&&<><h2>{tx("Fare alerts")}</h2>
    {!watches.length&&<p>{tx("No fare alerts yet.")}</p>}
    {watches.map(w=><div key={w.id}><Link prefetch={false} href={flightLink(w)}>{w.origin} → {w.destination} · {tx(dateOnly(w.startDate))}</Link><button disabled={busy} onClick={()=>change(()=>client.unwatchFare(w.id))}>{tx("Stop watching")}</button></div>)}
    <h2>{tx("Recent searches")}</h2>
    <label><input type="checkbox" checked={sync} disabled={busy} onChange={()=>change(()=>client.updatePreferences({syncHistory:!sync}))}/> {tx("Sync search history")}</label>
    <p>{tx("Keep new searches across devices for up to 90 days.")}</p>
    {history.map(h=><div key={h.id}><Link href={historyLink(h)} prefetch={false}>{h.place} · {tx(dateOnly(h.start))}</Link><button disabled={busy} onClick={()=>change(()=>client.deleteSearch(h.id))}>{tx("Remove")}</button></div>)}
    {history.length>0&&<button disabled={busy} onClick={()=>change(()=>client.clearSearches())}>{tx("Clear search history")}</button>}</>}
  </section>
}

export function SearchActions({entry,watch}:{entry:HistoryEntryRequest;watch?:FareWatchRequest}){
  const tx=useCopy();
  const [state,setState]=useState("Watch fare");
  useEffect(()=>{
    let active=true;
    client.preferences().then(p=>{if(active&&p.syncHistory)return client.saveSearch(entry)}).catch(()=>{});
    return ()=>{active=false};
  },[entry]);
  if(!watch)return null;
  return <div className="discovery-plans"><button onClick={async()=>{
    try{await client.watchFare(watch);setState("Watching fare")}
    catch(e){setState(e instanceof ApiError&&e.status===401?"Sign in to watch fares.":"Couldn’t update. Please retry.")}
  }}>{tx(state)}</button><Link href="/saved">{tx("Fare alerts")}</Link></div>
}
