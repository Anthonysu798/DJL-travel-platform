"use client";

import { useCopy } from "#copy";
import { Field, FieldLabel } from "@/components/ui/field";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { Textarea } from "@/components/ui/textarea";
import { FieldMessage, useValidation } from "@/components/form-validation";

export function RiskActionFields() {
  const tx=useCopy();
  const v = useValidation();
  return <>
    <Field data-invalid={v.invalid("risk-decision")}>
      <FieldLabel htmlFor="risk-decision">{tx("Decision")}</FieldLabel>
      <NativeSelect {...v.control("risk-decision", { missing: "Choose whether to release the hold or decline the booking." })} name="decision" required defaultValue="">
        <NativeSelectOption value="" disabled>{tx("Choose a decision")}</NativeSelectOption>
        <NativeSelectOption value="release">{tx("Release hold")}</NativeSelectOption>
        <NativeSelectOption value="decline">{tx("Decline booking")}</NativeSelectOption>
      </NativeSelect>
      <FieldMessage id="risk-decision" />
    </Field>
    <Field data-invalid={v.invalid("risk-reason")}>
      <FieldLabel htmlFor="risk-reason">{tx("Decision reason")}</FieldLabel>
      <Textarea {...v.control("risk-reason", { missing: "Give a reason for this decision." })} name="reason" required maxLength={300} />
      <FieldMessage id="risk-reason" />
    </Field>
  </>;
}
