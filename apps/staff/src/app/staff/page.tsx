import type { Metadata } from "next";
import { headers } from "next/headers";
import { redirect } from "next/navigation";
import { SignInView } from "@/features/workspace/sign-in-view";
import { WorkspaceHome } from "@/features/workspace/workspace-home";
import { getSession, serverClient } from "@/lib/server-http";
import { allowed, isModule, modules } from "@/lib/modules";

export const metadata: Metadata = { title: "Staff workspace" };

export default async function StaffWorkspace() {
  const host = (await headers()).get("host");
  const numericPort = /^127\.0\.0\.1:([1-9][0-9]{0,4})$/.exec(host ?? "")?.[1];
  if (numericPort) redirect(`http://localhost:${numericPort}/staff`);
  const session = await getSession();
  if (!session) return <SignInView />;
  const api = await serverClient();
  const counts = (await api.workspace()).counts;
  const permitted = Object.keys(counts)
    .filter(isModule)
    .filter((module) => allowed(module, session.role));
  const primary = permitted[0];
  const preview = primary ? await api[modules[primary].list]({}).catch(() => null) : undefined;
  return <WorkspaceHome preview={preview} permitted={permitted} counts={counts} />;
}
