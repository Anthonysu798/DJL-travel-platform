import {origin} from "@/lib/server-http";

// This is a public image endpoint, never a general URL proxy.
export async function GET(_: Request, {params}: {params:Promise<{id:string}>}) {
  const {id} = await params;
  if (!/^[a-f0-9]{64}-(320|640|960|1440)$/.test(id)) return new Response(null,{status:404});
  const cdn=process.env.DJL_MEDIA_ORIGIN;
  if(cdn && !/^https:\/\/[^@?#]+$/.test(cdn))return new Response(null,{status:503});
  const url=cdn?cdn.replace(/\/$/,"")+"/"+id+".webp":origin()+"/v1/media/"+id;
  const source = await fetch(url,{redirect:"error",signal:AbortSignal.timeout(8000)}).catch(()=>null);
  if (!source?.ok || source.headers.get("content-type") !== "image/webp") return new Response(null,{status:404});
  return new Response(source.body,{headers:{"Content-Type":"image/webp","Cache-Control":"public, max-age=31536000, immutable","X-Content-Type-Options":"nosniff"}});
}
