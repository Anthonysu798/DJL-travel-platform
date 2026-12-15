"use client";

import { useCopy } from "#copy";
import { useEffect, useState, type FormEvent } from "react";
import { staffSession } from "@/lib/browser-session";
import { KeyRound, LogOut } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Field, FieldGroup, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { client } from "@/lib/http";
import { enrollPasskey, passkeyError, passkeyProof } from "@/lib/passkey";
import { StaffFeedback } from "./staff-feedback";
import { FieldMessage, useFieldErrors, useValidation, ValidationScope } from "@/components/form-validation";

export function StaffLogin() {
  const tx=useCopy();
  const [error, setError] = useState("");
  const [feedback, setFeedback] = useState("");
  const [pending, setPending] = useState(false);
  const [enrollment, setEnrollment] = useState(false);
  const fields = useFieldErrors();

  async function handle(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    setError("");
    setFeedback("");
    if (!fields.validate(form)) return;
    const values = new FormData(form);
    const alias = String(values.get("alias") ?? "").trim();
    setPending(true);
    try {
      if (enrollment) {
        await enrollPasskey(alias, String(values.get("recoveryCode") ?? "").trim());
        staffSession.changed();
        setEnrollment(false);
        setFeedback("Passkey registered. Sign in to continue.");
      } else {
        const proof = await passkeyProof({ purpose: "sign_in", alias });
        await client.signIn({ alias, audience: "staff", proof });
        staffSession.changed();
        window.location.replace("/staff");
      }
    } catch (error) {
      setError(passkeyError(error));
    } finally {
      const code = form.elements.namedItem("recoveryCode");
      if (code instanceof HTMLInputElement) code.value = "";
      setPending(false);
    }
  }

  return <Card className="staff-login">
    <CardHeader>
      <CardTitle><h2 className="section-title">{tx(enrollment ? "Register a staff passkey" : "Staff sign-in")}</h2></CardTitle>
      <CardDescription>{tx(enrollment
        ? "Enter the recovery code issued by your local operator."
        : "Use the passkey registered to your staff alias.")}</CardDescription>
    </CardHeader>
    <CardContent>
      <form method="post" onSubmit={handle} onInput={fields.recheck} noValidate>
        <FieldGroup>
          <ValidationScope errors={fields.errors}><SignInFields enrollment={enrollment} /></ValidationScope>
          {error && <StaffFeedback error>{tx(error)}</StaffFeedback>}
          {feedback && <StaffFeedback>{tx(feedback)}</StaffFeedback>}
          <div className="signin-actions">
            <Button variant="accent" className="signin-submit" disabled={pending}>
              <KeyRound aria-hidden data-icon="inline-start" size={18} />
              {tx(pending ? "Waiting for passkey…" : enrollment ? "Register passkey" : "Sign in with passkey")}
            </Button>
            <Button type="button" variant="outline" className="signin-switch" disabled={pending} onClick={() => {
              setEnrollment(!enrollment); setError(""); setFeedback(""); fields.clear();
            }}>{tx(enrollment ? "Return to sign-in" : "Register or recover a passkey")}</Button>
          </div>
        </FieldGroup>
      </form>
    </CardContent>
  </Card>;
}

function SignInFields({ enrollment }: { enrollment: boolean }) {
  const tx=useCopy();
  const v = useValidation();
  return <>
    <Field data-invalid={v.invalid("sign-in-staff-alias")}>
      <FieldLabel htmlFor="sign-in-staff-alias">{tx("Staff alias")}</FieldLabel>
      <Input {...v.control("sign-in-staff-alias", {
        missing: "Enter your staff alias.",
        short: "Staff aliases are at least 3 characters.",
      })} name="alias" autoComplete="username" autoCapitalize="none" spellCheck={false} minLength={3} maxLength={40} required />
      <FieldMessage id="sign-in-staff-alias" />
    </Field>
    {enrollment && <Field data-invalid={v.invalid("staff-recovery-code")}>
      <FieldLabel htmlFor="staff-recovery-code">{tx("Local recovery code")}</FieldLabel>
      <Input {...v.control("staff-recovery-code", { missing: "Enter the recovery code from your local operator." })}
        name="recoveryCode" type="password" autoComplete="off" required />
      <FieldMessage id="staff-recovery-code" />
    </Field>}
  </>;
}

export function StaffSignOut() {
  const tx=useCopy();
  return <Button variant="outline" className="staff-signout" onClick={staffSession.signOut}>
    <LogOut aria-hidden data-icon="inline-start" size={17} />{tx("Sign out")}
  </Button>;
}

export function StaffSessionCover() {
  const tx = useCopy();
  useEffect(() => staffSession.observe(() => {
    document.body.inert = true;
    document.body.hidden = true;
    window.location.replace("/staff");
  }), []);
  return <>
  <div id="session-return" hidden tabIndex={-1} aria-live="polite" aria-atomic="true">
    <p data-phase="checking" role="status">{tx("Checking staff access…")}</p>
    <div data-phase="idle">
      <p>{tx("Resume this session?")}</p>
      <Button>{tx("Continue")}</Button>
    </div>
    <div data-phase="offline">
      <p role="alert">{tx("Check your connection and try again.")}</p>
      <Button>{tx("Try again")}</Button>
    </div>
  </div>
  <div id="session-transition" hidden tabIndex={-1} aria-live="polite" aria-atomic="true">
    <p role="status">{tx("Signing out…")}</p>
    <div className="retry">
      <p role="alert">{tx("Sign-out is incomplete. Check your connection and try again.")}</p>
      <Button onClick={staffSession.signOut}>{tx("Try again")}</Button>
    </div>
  </div>
  </>;
}

