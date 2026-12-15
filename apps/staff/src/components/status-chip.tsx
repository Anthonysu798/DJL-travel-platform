import { useCopy } from "#copy";
import { Badge } from "@/components/ui/badge";
import { label } from "@/lib/module-rules";
import { statusTone } from "@/lib/status";

// A status pill: the label is always visible text, the tone only adds colour (surface.css).
export function StatusChip({ status }: { status: string }) {
  const tx=useCopy();
  return <Badge className="status" data-status={status} data-tone={statusTone(status)}>{tx(label(status))}</Badge>;
}
