"use client";

import { useCopy } from "#copy";
import { useEffect, useRef, useState, type FormEvent } from "react";
import type { StaffCommand, StaffItem } from "@contract";
import { ArrowLeft, Check, Fingerprint } from "@/components/icons";
import { StatusChip } from "@/components/status-chip";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { FieldGroup } from "@/components/ui/field";
import { Separator } from "@/components/ui/separator";
import { Button } from "@/components/ui/button";
import { CaseActionFields } from "@/features/cases/actions";
import { RiskActionFields } from "@/features/risk/actions";
import { RefundActionFields } from "@/features/refunds/actions";
import { AccessActionFields } from "@/features/access/actions";
import { SupportActionFields } from "@/features/support/actions";
import { SupportThread } from "@/features/support/thread";
import { ApiError, client, message } from "@/lib/http";
import { passkeyError, passkeyProof } from "@/lib/passkey";
import { itemHref, label, modules, type Module } from "@/lib/modules";
import { RecordFields } from "./record-fields";
import { StaffFeedback } from "./staff-feedback";
import { Unavailable } from "./unavailable";
import { useFieldErrors, ValidationScope } from "@/components/form-validation";

const actionLabels: Record<string, string> = {
  assign: "Reassign case",
  add_note: "Add case note",
  reveal_contact: "Reveal contact details",
  request_refund: "Request refund",
  hold_release_or_decline: "Resolve hold",
  approve_or_reject: "Review refund request",
  invite_suspend_revoke: "Manage staff account",
  request_or_approve_grant: "Review access grant",
  reply_support_case: "Reply to traveler",
  resolve_support_case: "Mark resolved",
};

function fieldsFor(module: Module, action: string, kind: unknown) {
  if (module === "cases") return <CaseActionFields action={action} />;
  if (module === "risk") return <RiskActionFields />;
  if (module === "refunds") return <RefundActionFields />;
  if (module === "access") return <AccessActionFields action={action} kind={kind} />;
  if (module === "support") return <SupportActionFields action={action} />;
  return null;
}

function formCommand(item: StaffItem, action: string, input: FormData): StaffCommand {
  const command: StaffCommand = { action, version: item.version };
  const decision = input.get("decision");
  const target = input.get("target");
  const role = input.get("role");
  const reason = input.get("reason");
  const reply = input.get("message");
  if (typeof reply === "string" && reply.trim()) command.message = reply.trim();
  if (typeof decision === "string" && decision) command.decision = decision;
  if (typeof target === "string" && target.trim()) command.target = target.trim();
  if (typeof role === "string" && role) command.role = role;
  if (typeof reason === "string" && reason.trim()) command.reason = reason.trim();
  if (action === "reveal_contact") command.reason = "contact_followup";
  if (action === "request_refund") {
    const [units, fraction = ""] = String(input.get("amount")).split(".");
    command.amountMinor = Number(units) * 100 + Number(fraction.padEnd(2, "0"));
    command.currency = typeof item.fields.currency === "string" ? item.fields.currency : undefined;
  }
  return command;
}

export function RecordDetail({ module, initial }: {module: Module; initial: StaffItem}) {
  const tx=useCopy();
  const [item, setItem] = useState<StaffItem | null>(initial);
  const [feedback, setFeedback] = useState("");
  const [failure, setFailure] = useState("");
  const [action, setAction] = useState("");
  const [busy, setBusy] = useState(false);
  const [revealed, setRevealed] = useState("");
  const [replacement, setReplacement] = useState<StaffItem | null>(null);
  const working = useRef(false);
  const fields = useFieldErrors();
  const revealTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const lastReveal = useRef(0);
  // After an action completes its form unmounts; focus then moves to the result message
  // instead of falling back to the document body.
  const feedbackRef = useRef<HTMLDivElement>(null);
  const [focusFeedback, setFocusFeedback] = useState(0);

  useEffect(() => {
    if (focusFeedback) feedbackRef.current?.focus();
  }, [focusFeedback]);

  useEffect(() => {
    function clearContact() { lastReveal.current++; setRevealed(""); }
    function hidden() { if (document.visibilityState !== "visible") clearContact(); }
    document.addEventListener("visibilitychange", hidden);
    window.addEventListener("pagehide", clearContact);
    return () => {
      lastReveal.current++;
      if (revealTimer.current) clearTimeout(revealTimer.current);
      document.removeEventListener("visibilitychange", hidden);
      window.removeEventListener("pagehide", clearContact);
    };
  }, []);

  async function verify() {
    if (working.current) return;
    working.current = true;
    setBusy(true);
    setFeedback("");
    setFailure("");
    try {
      await client.stepUp(await passkeyProof({ purpose: "step_up" }));
      setFeedback("Passkey verified. Sensitive actions are available for five minutes.");
    } catch (error) {
      setFailure(passkeyError(error));
      if (error instanceof ApiError && error.status === 401) setItem(null);
    } finally {
      working.current = false;
      setBusy(false);
    }
  }

  async function refresh() {
    setRevealed("");
    setFailure("");
    try { setItem(await client[modules[module].get](initial.id)); }
    catch (error) {
      setFailure(message(error));
      if (error instanceof ApiError && [401, 403, 404].includes(error.status)) setItem(null);
    }
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const method = modules[module].act;
    if (!method || !item || working.current || !item.actions.includes(action)) return;
    if (!fields.validate(event.currentTarget)) return;
    working.current = true;
    setBusy(true);
    setFailure("");
    setFeedback("");
    setRevealed("");
    const revealRequest = ++lastReveal.current;
    const form = event.currentTarget;
    try {
      const updated = await client[method](item.id, formCommand(item, action, new FormData(form)));
      if (action === "reveal_contact") {
        const contact = updated.fields.contact;
        if (typeof contact === "string" && revealRequest === lastReveal.current && document.visibilityState === "visible") {
          setRevealed(contact);
          if (revealTimer.current) clearTimeout(revealTimer.current);
          revealTimer.current = setTimeout(() => { setRevealed(""); setFeedback("Contact details masked."); }, 12_000);
          setFeedback("Contact details temporarily visible.");
        }
      } else {
        if (updated.id === item.id) setItem(updated);
        else setReplacement(updated);
        setFeedback({assign: "Case reassigned.", add_note: "Case note added.", request_refund: "Refund request sent for review.",
          hold_release_or_decline: "Risk decision recorded.", approve_or_reject: "Refund decision recorded.",
          invite_suspend_revoke: "Staff account updated.", request_or_approve_grant: "Access decision recorded.",
          reply_support_case: "Reply sent to the traveler.", resolve_support_case: "Case marked resolved."}[action] || "Record updated.");
        setAction("");
        setFocusFeedback((count) => count + 1);
      }
    } catch (error) {
      setFailure(message(error));
      if (error instanceof ApiError && [401, 404].includes(error.status)) setItem(null);
    } finally {
      working.current = false;
      setBusy(false);
    }
  }

  if (!item) return <Unavailable />;

  const selectable = item.actions.filter((option) => actionLabels[option]);
  return <div className="staff-page">
    <Button variant="ghost" asChild className="queue-back">
      <a href={`/staff/${module}`}><ArrowLeft aria-hidden data-icon="inline-start" size={18} />{tx(modules[module].label)}</a>
    </Button>
    <div className="record-heading">
      <h1 className="page-title">{tx(module === "audit" ? label(item.title) : item.title)}</h1>
      <StatusChip status={item.status} />
    </div>
    {feedback && <StaffFeedback ref={feedbackRef}>{tx(feedback)}</StaffFeedback>}
    {failure && <StaffFeedback error>{tx(failure)}</StaffFeedback>}
    {replacement && <Button variant="outline" asChild className="w-fit">
      <a href={itemHref(module, replacement)}>{tx("Open access request")}</a>
    </Button>}
    <div className={selectable.length ? "work-detail" : "work-detail single"}>
      <Card className="record-card">
        <CardHeader>
          <CardTitle><h2 className="section-title">{tx(module === "refunds" ? "Refund and settlement" : module === "support" ? "Case and conversation" : "Record details")}</h2></CardTitle>
        </CardHeader>
        <CardContent className="card-body">
          <RecordFields item={item} module={module} revealed={revealed} />
          {module === "support" && <SupportThread item={item} />}
          {revealed && <Button variant="outline" className="w-fit" onClick={() => setRevealed("")}>{tx("Mask contact details")}</Button>}
          {module === "refunds" && <Button variant="outline" className="w-fit" onClick={refresh} disabled={busy}>{tx("Refresh status")}</Button>}
          {module !== "audit" && failure && module !== "refunds" && <Button variant="outline" className="w-fit" onClick={refresh}>{tx("Refresh record")}</Button>}
        </CardContent>
      </Card>
      {selectable.length > 0 && <Card className="actions-card">
        <CardHeader><CardTitle><h2 className="section-title">{tx("Available actions")}</h2></CardTitle></CardHeader>
        <CardContent className="card-body">
          <Button variant="outline" className="w-fit" onClick={verify} disabled={busy}>
            <Fingerprint aria-hidden data-icon="inline-start" size={18} />{tx("Verify passkey")}</Button>
          <Separator />
          <div className="action-options">
            {selectable.map((option) => <Button
              type="button"
              className="action-option"
              variant={action === option ? "selected" : "outline"}
              key={option}
              aria-pressed={action === option}
              disabled={busy}
              onClick={() => { setAction(option); setFailure(""); fields.clear(); }}
            ><span>{tx(actionLabels[option])}</span>{action === option && <Check aria-hidden size={18} className="action-option-check" />}</Button>)}
          </div>
          {action && <>
            <Separator />
            <form method="post" key={action} className="action-form" onSubmit={submit} onInput={fields.recheck} onChange={fields.recheck} onClick={fields.recheck} noValidate>
              <FieldGroup>
                <ValidationScope errors={fields.errors}>{fieldsFor(module, action, item.fields.type)}</ValidationScope>
                <Button disabled={busy} variant="accent" type="submit" className="action-submit">{tx(busy ? "Working…" : actionLabels[action])}</Button>
              </FieldGroup>
            </form>
          </>}
        </CardContent>
      </Card>}
    </div>
  </div>;
}
