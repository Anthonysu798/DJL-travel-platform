import {cookies} from "next/headers";
import {notFound} from "next/navigation";
import Link from "next/link";
import {requestCopy} from "@/i18n/server";
import {getSession,origin,serverClient} from "@/lib/server-http";
import {profileHeaders,sessionCookieName} from "@/lib/gateway";
import {Discover,Library} from "@/features/home/platform-controls";
import {platformEnabled} from "@/features/home/platform";

export const dynamic="force-dynamic";
export const metadata={robots:{index:false,follow:false}};
export default async function Saved(){
  if(!platformEnabled)notFound();
  const {locale,tx}=await requestCopy();
  const session=await getSession();
  const guest=(await cookies()).get(sessionCookieName("djl_travel_guest",process.env))?.value;
  let merge=false;
  if(session && guest && /^[a-f0-9]{64}$/.test(guest)){
    const response=await fetch(origin()+"/v1/favorites",{headers:{...profileHeaders(),"X-DJL-Guest":guest},cache:"no-store",redirect:"error",signal:AbortSignal.timeout(4000)}).catch(()=>null);
    merge=!!(response?.ok&&(await response.json()).items?.length);
  }
  const feed=await (await serverClient(true)).discoveryHome({locale}).catch(()=>null);
  return <><div className="wrap djl-library"><h1>{tx("Saved destinations")}</h1>
    {!session&&<Link className="pill-link" href="/account?next=/saved">{tx("Sign in")}</Link>}</div>
    <Library key={session?.alias??"guest"} signed={!!session} offerMerge={merge}/>
    {feed?<Discover key={session?.alias??"guest"} library signed={!!session} feed={feed}/>:<p className="wrap">{tx("Couldn’t load destinations.")}</p>}</>;
}
