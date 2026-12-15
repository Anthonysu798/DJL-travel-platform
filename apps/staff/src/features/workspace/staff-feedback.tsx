import type { ReactNode, Ref } from "react";
import { AlertCircle, CheckCircle } from "@/components/icons";
import { Alert, AlertDescription } from "@/components/ui/alert";

// One feedback line. Errors are role=alert on the danger surface; everything else is a polite
// role=status. Pass a ref to let the caller move focus here (it then becomes focusable).
export function StaffFeedback({ children, error = false, ref }: { children: ReactNode; error?: boolean; ref?: Ref<HTMLDivElement> }) {
  return <Alert ref={ref} tabIndex={ref ? -1 : undefined} role={error ? "alert" : "status"} variant={error ? "destructive" : "default"} className="staff-feedback">
    {error ? <AlertCircle aria-hidden size={18} /> : <CheckCircle aria-hidden size={18} />}
    <AlertDescription>{children}</AlertDescription>
  </Alert>;
}
