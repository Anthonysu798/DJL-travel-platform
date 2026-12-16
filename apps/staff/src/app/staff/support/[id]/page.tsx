import type { Metadata } from "next";
import { ScopedRecord } from "@/features/workspace/scoped-record";

// Generic per-route title: never a record ID or customer identifier.
export const metadata: Metadata = { title: "Support case" };

export default async function Page({params}: {params: Promise<{id: string}>}) {
  return <ScopedRecord module="support" id={(await params).id} />;
}
