"use client";

import { useCopy } from "#copy";
import { useState, type FormEvent } from "react";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Field, FieldGroup, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { client } from "@/lib/http";
import { passkeyError, passkeyProof } from "@/lib/passkey";
import { StaffFeedback } from "@/features/workspace/staff-feedback";
import { FieldMessage, useFieldErrors, useValidation, ValidationScope } from "@/components/form-validation";

export function InviteStaff() {
  const tx=useCopy();
  const [notice, setNotice] = useState("");
  const [error, setError] = useState("");
  const [pending, setPending] = useState(false);
  const fields = useFieldErrors();

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    setNotice("");
    setError("");
    if (!fields.validate(form)) return;
    const target = String(new FormData(form).get("alias") ?? "").trim();
    setPending(true);
    try {
      await client.stepUp(await passkeyProof({ purpose:"step_up" }));
      await client.inviteStaff({action:"invite_suspend_revoke",decision:"invite",version:0,target});
      setNotice("Staff invitation created.");
      form.reset();
    } catch (error) {
      setError(passkeyError(error));
    } finally {
      setPending(false);
    }
  }

  return <Card className="invite-card">
    <CardHeader><CardTitle><h2 className="section-title">{tx("Invite staff")}</h2></CardTitle></CardHeader>
    <CardContent>
      <form method="post" onSubmit={submit} onInput={fields.recheck} noValidate>
        <FieldGroup>
          <ValidationScope errors={fields.errors}><AliasField /></ValidationScope>
          {notice && <StaffFeedback>{tx(notice)}</StaffFeedback>}
          {error && <StaffFeedback error>{tx(error)}</StaffFeedback>}
          <Button className="w-fit" variant="accent" disabled={pending}>{tx(pending ? "Waiting for passkey…" : "Verify and invite")}</Button>
        </FieldGroup>
      </form>
    </CardContent>
  </Card>;
}

function AliasField() {
  const tx=useCopy();
  const v = useValidation();
  return <Field data-invalid={v.invalid("invite-staff-alias")}>
    <FieldLabel htmlFor="invite-staff-alias">{tx("Staff alias")}</FieldLabel>
    <Input {...v.control("invite-staff-alias", {
      missing: "Enter the alias of the person you’re inviting.",
      format: "Use 3–40 letters, numbers or underscores, starting with a letter.",
    })} name="alias" autoCapitalize="none" spellCheck={false} pattern="[a-zA-Z][a-zA-Z0-9_]{2,39}" required />
    <FieldMessage id="invite-staff-alias" />
  </Field>;
}
