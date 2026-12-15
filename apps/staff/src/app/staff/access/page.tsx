import type { Metadata } from "next";
import { InviteStaff } from "@/features/access/invite-staff";
import { getSession } from "@/lib/server-http";
import { RecordQueue } from "@/features/workspace/record-queue";

// Generic per-route title: never a record ID or customer identifier.
export const metadata: Metadata = { title: "Staff access" };

export default async function Page({searchParams}: {searchParams: Promise<Record<string, string | string[] | undefined>>}) {
  const session = await getSession();
  return <div className="staff-page">
    <RecordQueue module="access" search={await searchParams} />
    {session?.role === "admin" && <InviteStaff />}
  </div>;
}
