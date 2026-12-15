import type { ComponentProps } from "react";
import { Alert, AlertDescription } from "@/components/ui/alert";

type TravelerNoticeProps = Omit<ComponentProps<typeof Alert>, "variant">;

export function TravelerNotice({ children, role, ...props }: TravelerNoticeProps) {
  return <Alert variant={role === "alert" ? "destructive" : "default"} role={role} {...props}>
    <AlertDescription>{children}</AlertDescription>
  </Alert>;
}
