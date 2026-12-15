import type { Metadata } from "next";
import { RecordQueue } from "@/features/workspace/record-queue";

// Generic per-route title: never a record ID or customer identifier.
export const metadata: Metadata = { title: "Audit history" };

export default async function Page({searchParams}: {searchParams: Promise<Record<string, string | string[] | undefined>>}) {
  return <RecordQueue module="audit" search={await searchParams} />;
}
