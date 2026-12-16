"use client";

import { useCopy } from "#copy";
import { Field, FieldDescription, FieldLabel } from "@/components/ui/field";
import { Textarea } from "@/components/ui/textarea";
import { FieldMessage, useValidation } from "@/components/form-validation";

export function SupportActionFields({ action }: {action: string}) {
  const tx = useCopy();
  const v = useValidation();
  if (action === "reply_support_case") return <Field data-invalid={v.invalid("support-reply")}>
    <FieldLabel htmlFor="support-reply">{tx("Reply to the traveler")}</FieldLabel>
    <Textarea {...v.control("support-reply", { missing: "Write the reply before sending it." })} name="message" required maxLength={2000} rows={6} />
    <FieldDescription>{tx("The traveler sees this as a reply from the support team, never your account name.")}</FieldDescription>
    <FieldMessage id="support-reply" />
  </Field>;
  return <p className="action-note">{tx("The traveler can still reply, which reopens the case.")}</p>;
}
