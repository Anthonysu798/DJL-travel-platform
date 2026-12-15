import type { Metadata } from "next";
import { ScopedRecord } from "@/features/workspace/scoped-record";

// Generic per-route title: never a record ID or customer identifier.
export const metadata: Metadata = { title: "Access request" };

export default async function Page({params}: {params: Promise<{id: string}>}) {
  return <ScopedRecord module="access" type="grant" id={(await params).id} />;
}
