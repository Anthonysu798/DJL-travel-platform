"use client";

import { useCopy } from "#copy";
import { Checkbox } from "@/components/ui/checkbox";
import { Field, FieldLabel } from "@/components/ui/field";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { FieldMessage, useValidation } from "@/components/form-validation";
import { label } from "@/lib/modules";

const roles = ["support", "manager", "risk_analyst", "finance", "admin", "auditor"];

export function AccessActionFields({ action, kind }: {action: string; kind: unknown}) {
  const tx=useCopy();
  const v = useValidation();
  if (action === "invite_suspend_revoke") return <Field data-invalid={v.invalid("account-action")}>
    <FieldLabel htmlFor="account-action">{tx("Account action")}</FieldLabel>
    <NativeSelect {...v.control("account-action", { missing: "Choose whether to suspend the account or revoke the grant." })} name="decision" required defaultValue="">
      <NativeSelectOption value="" disabled>{tx("Choose an action")}</NativeSelectOption>
      <NativeSelectOption value="suspend">{tx("Suspend staff account")}</NativeSelectOption>
      <NativeSelectOption value="revoke">{tx("Revoke grant")}</NativeSelectOption>
    </NativeSelect>
    <FieldMessage id="account-action" />
  </Field>;
  if (kind === "member") return <>
    <input type="hidden" name="decision" value="request" />
    <Field data-invalid={v.invalid("requested-role")}>
      <FieldLabel htmlFor="requested-role">{tx("Requested role")}</FieldLabel>
      <NativeSelect {...v.control("requested-role", { missing: "Choose the role to request." })} name="role" required defaultValue="">
        <NativeSelectOption value="" disabled>{tx("Choose a role")}</NativeSelectOption>
        {roles.map((role) => <NativeSelectOption value={role} key={role}>{tx(label(role))}</NativeSelectOption>)}
      </NativeSelect>
      <FieldMessage id="requested-role" />
    </Field>
  </>;
  return <>
    <input type="hidden" name="decision" value="approve" />
    <div className="confirmation-group">
      <Field orientation="horizontal" className="confirmation-field" data-invalid={v.invalid("confirm-grant")}>
        <Checkbox {...v.control("confirm-grant", { missing: "Confirm you reviewed the role, account and expiry before approving." })} required />
        <FieldLabel htmlFor="confirm-grant">{tx("I reviewed this request’s role, account and expiry.")}</FieldLabel>
      </Field>
      <FieldMessage id="confirm-grant" />
    </div>
  </>;
}
