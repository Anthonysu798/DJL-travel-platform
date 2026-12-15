import { requestCopy } from "@/i18n/server";
import { allowed, modules, type Module } from "@/lib/modules";
import { getSession, serverClient } from "@/lib/server-http";
import { ApiError, message } from "@/lib/http";
import { RecordDetail } from "./record-detail";
import { Unavailable } from "./unavailable";

export async function ScopedRecord({ module, id, type }: {module: Module; id: string; type?: "grant" | "member"}) {
  const {tx}=await requestCopy();
  const session = await getSession();
  if (!session || !allowed(module, session.role)) return <Unavailable />;
  try {
    const item = await (await serverClient())[modules[module].get](id);
    if (type && item.fields.type !== type) return <Unavailable />;
    return <RecordDetail module={module} key={item.id} initial={item} />;
  } catch (error) {
    return error instanceof ApiError && [401, 403, 404].includes(error.status) ? <Unavailable /> :
      <Unavailable message={tx(message(error))} href={`/staff/${module}`} linkText={tx("Return to queue")} />;
  }
}
