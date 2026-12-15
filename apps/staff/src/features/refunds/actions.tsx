"use client";

import { useCopy } from "#copy";
import { Field, FieldLabel } from "@/components/ui/field";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { FieldMessage, useValidation } from "@/components/form-validation";

export function RefundActionFields() {
  const tx=useCopy();
  const v = useValidation();
  return <Field data-invalid={v.invalid("refund-decision")}>
    <FieldLabel htmlFor="refund-decision">{tx("Decision")}</FieldLabel>
    <NativeSelect {...v.control("refund-decision", { missing: "Choose whether to approve or reject the refund." })} name="decision" required defaultValue="">
      <NativeSelectOption value="" disabled>{tx("Choose a decision")}</NativeSelectOption>
      <NativeSelectOption value="approve">{tx("Approve refund")}</NativeSelectOption>
      <NativeSelectOption value="reject">{tx("Reject refund")}</NativeSelectOption>
    </NativeSelect>
    <FieldMessage id="refund-decision" />
  </Field>;
}
