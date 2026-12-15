"use client";

import { useCopy } from "#copy";
import { Checkbox } from "@/components/ui/checkbox";
import { Field, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { Textarea } from "@/components/ui/textarea";
import { FieldMessage, useValidation } from "@/components/form-validation";

export function CaseActionFields({ action }: {action: string}) {
  const tx=useCopy();
  const v = useValidation();
  if (action === "assign") return <Field data-invalid={v.invalid("case-assignee")}>
    <FieldLabel htmlFor="case-assignee">{tx("Team member alias")}</FieldLabel>
    <Input {...v.control("case-assignee", { missing: "Enter the alias of the team member taking this case." })}
      name="target" placeholder={tx("e.g. support_peer")} required maxLength={40} />
    <FieldMessage id="case-assignee" />
  </Field>;
  if (action === "add_note") return <Field data-invalid={v.invalid("case-note")}>
    <FieldLabel htmlFor="case-note">{tx("Case note")}</FieldLabel>
    <Textarea {...v.control("case-note", { missing: "Write the note before adding it to the case." })} name="reason" required maxLength={500} />
    <FieldMessage id="case-note" />
  </Field>;
  if (action === "request_refund") return <>
    <Field data-invalid={v.invalid("refund-amount")}>
      <FieldLabel htmlFor="refund-amount">{tx("Refund amount")}</FieldLabel>
      <Input {...v.control("refund-amount", { missing: "Enter the refund amount.", format: "Enter an amount like 25 or 25.50." })}
        name="amount" inputMode="decimal" placeholder="0.00" required pattern="[0-9]+([.][0-9]{1,2})?" />
      <FieldMessage id="refund-amount" />
    </Field>
    <Field data-invalid={v.invalid("refund-reason")}>
      <FieldLabel htmlFor="refund-reason">{tx("Reason for the refund")}</FieldLabel>
      <Textarea {...v.control("refund-reason", { missing: "Give a reason for the refund." })} name="reason" required maxLength={300} />
      <FieldMessage id="refund-reason" />
    </Field>
  </>;
  return <div className="confirmation-group">
    <Field orientation="horizontal" className="confirmation-field" data-invalid={v.invalid("confirm-contact-purpose")}>
      <Checkbox {...v.control("confirm-contact-purpose", { missing: "Confirm you need the contact details for this case." })} required />
      <FieldLabel htmlFor="confirm-contact-purpose">{tx("I need the contact details to follow up on this case.")}</FieldLabel>
    </Field>
    <FieldMessage id="confirm-contact-purpose" />
  </div>;
}
