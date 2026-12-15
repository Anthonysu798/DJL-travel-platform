import { useCopy } from "#copy";
import { AlertCircle } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { StaffFeedback } from "./staff-feedback";

// A calm, centred stop: what happened, and the one way forward.
export function StatePanel({ title, children }: { title: string; children: React.ReactNode }) {
  const tx=useCopy();
  return <div className="staff-page state-panel">
    <span className="state-icon" aria-hidden="true"><AlertCircle size={24} /></span>
    <h1 className="page-title">{tx(title)}</h1>
    {children}
  </div>;
}

export function Unavailable({
  title = "Record unavailable",
  message = "This record is unavailable.",
  href = "/staff",
  linkText = "Return to workspace",
}: { title?: string; message?: string; href?: string; linkText?: string }) {
  const tx=useCopy();
  return <StatePanel title={tx(title)}>
    <StaffFeedback error>{tx(message)}</StaffFeedback>
    <Button className="w-fit" variant="outline" asChild><a href={href}>{tx(linkText)}</a></Button>
  </StatePanel>;
}
