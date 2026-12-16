"use client";

import { useCopy } from "#copy";
import { useEffect, useRef, useState, type FormEvent } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { LayoutGroup, motion, useReducedMotion } from "motion/react";
import { ArrowRight, BadgeCheck, Check, Eye, EyeOff, LogOut, Luggage, ReceiptText } from "@/components/icons";
import type { Account } from "@contract";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import { Field, FieldGroup, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { TravelerNotice } from "@/components/traveler-notice";
import { FieldError, invalidProps, useFieldErrors, type FieldRules } from "@/components/form-validation";
import { ApiError, client, countdownMessage, message } from "@/lib/http";
import { RetryNote } from "@/components/retry-note";
import { useRetryCountdown } from "@/lib/use-retry-countdown";
import { endTravelerSession, notifySessionChange } from "@/lib/browser-session";
export { endTravelerSession };
import { documentTitle } from "./account-title";
import { useReady } from "@/lib/use-ready";
import { fieldMessages, newPasswordShort } from "@/lib/field-messages";

function destination(next: string | null, fallback = "/account") {
  return next || fallback;
}

function EmailField({ id, autoComplete, error }: { id: string; autoComplete: string; error?: string }) {
  const tx=useCopy();
  return <Field data-invalid={error ? true : undefined}>
    <FieldLabel htmlFor={id}>{tx("Email")}</FieldLabel>
    <Input id={id} name="email" type="email" inputMode="email" autoComplete={autoComplete} spellCheck={false}
      autoCapitalize="none" required maxLength={254} placeholder={tx("name@example.com")} {...invalidProps(id, error)} />
    <FieldError id={id} message={tx(error)} />
  </Field>;
}

function PasswordField({ id, autoComplete, onValue, describedBy, error }: {
  id: string; autoComplete: "current-password" | "new-password"; onValue?: (value: string) => void; describedBy?: string; error?: string;
}) {
  const tx=useCopy();
  const [shown, setShown] = useState(false);
  return <Field data-invalid={error ? true : undefined}>
    <FieldLabel htmlFor={id}>{tx("Password")}</FieldLabel>
    <div className="password-input">
      <Input id={id} name="password" type={shown ? "text" : "password"} autoComplete={autoComplete} required
        maxLength={128} spellCheck={false} autoCapitalize="none" {...invalidProps(id, error, describedBy)}
        onChange={(event) => onValue?.(event.currentTarget.value)} />
      <button type="button" className="password-toggle" aria-pressed={shown} aria-controls={id}
        aria-label={tx(shown ? "Hide password" : "Show password")} onClick={() => setShown((value) => !value)}>
        {shown ? <EyeOff size={18} aria-hidden /> : <Eye size={18} aria-hidden />}
      </button>
    </div>
    <FieldError id={id} message={tx(error)} />
  </Field>;
}

function credentials(form: HTMLFormElement) {
  const data = new FormData(form);
  return { ...(data.get("code") ? {code: String(data.get("code"))} : {}), email: String(data.get("email") ?? "").trim(), password: String(data.get("password") ?? "") };
}

/**
 * The notice for a refused sign-in or sign-up. With Retry-After, a password lock (TOO_MANY_ATTEMPTS) and a RATE_LIMITED
 * refusal read "Too many attempts." beside the countdown, which alone gives the time (the seconds left on the lock),
 * as on mobile (countdownMessage, PM decisions 53 and 62). A lock without Retry-After keeps its own sentence here,
 * because the server's fixed "Wait 15 minutes" may not match the time left.
 */
export function authErrorMessage(error: unknown) {
  if (error instanceof ApiError && error.code === "TOO_MANY_ATTEMPTS" && !error.retryAfter) {
    return "Too many sign-in attempts. Password sign-in is paused for this account. Try again later.";
  }
  return countdownMessage(error);
}

/** A 429 or 503 with Retry-After holds the submit; true when a wait started. */
function startWait(retry: ReturnType<typeof useRetryCountdown>, error: unknown) {
  return error instanceof ApiError && (error.status === 429 || error.status === 503) ? retry.start(error.retryAfter) : false;
}

/**
 * A refusal notice tied to a Retry-After wait (a password lock, a busy service) is cleared when the wait ends
 * and the submit is enabled again, so the page never says "paused" next to a working button.
 */
function useNoticeForWait(retry: ReturnType<typeof useRetryCountdown>) {
  const [error, setError] = useState("");
  const [tied, setTied] = useState(false);
  useEffect(() => {
    if (tied && !retry.waiting) { setError(""); setTied(false); }
  }, [tied, retry.waiting]);
  const show = (text: string, waitStarted = false) => { setError(text); setTied(waitStarted); };
  return { error, show };
}

const signInRules: FieldRules = {
  email: { missing: fieldMessages.signInEmailMissing },
  password: { missing: fieldMessages.signInPasswordMissing },
};

function EmailSignInForm({ next }: { next: string | null }) {
  const tx=useCopy();
  const ready = useReady();
  const [working, setWorking] = useState(false);
  const fields = useFieldErrors(signInRules);
  const retry = useRetryCountdown();
  const { error, show: setError } = useNoticeForWait(retry);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (working || retry.waiting) return;
    setError("");
    if (!fields.validate(event.currentTarget)) return;
    setWorking(true);
    setError("");
    try {
      const session = await client.signInWithPassword(credentials(event.currentTarget));
      notifySessionChange(session.alias);
      window.location.assign(destination(next));
    } catch (error) {
      setError(authErrorMessage(error), startWait(retry, error));
      setWorking(false);
    }
  }

  return <form method="post" onSubmit={submit} onInput={fields.recheck} noValidate className="auth-form">
    {error && <TravelerNotice role="alert">{tx(error)}</TravelerNotice>}
    <FieldGroup>
      <EmailField id="signin-email" autoComplete="username" error={fields.errors.email} />
      <PasswordField id="signin-password" autoComplete="current-password" error={fields.errors.password} />
      <details><summary>Use an authenticator code</summary><Input aria-label="Authenticator code" name="code" inputMode="numeric" autoComplete="one-time-code" maxLength={6} /></details>
    </FieldGroup>
    <Button type="submit" variant="accent" size="lg" className="auth-submit" disabled={!ready || working || retry.waiting}
      aria-describedby={retry.waiting ? "signin-retry" : undefined}>
      {tx(working ? "Signing in…" : "Sign in with email")}{!working && <ArrowRight data-icon="inline-end" aria-hidden />}
    </Button>
    <RetryNote id="signin-retry" retry={retry} className="field-hint tabular m-0" />
  </form>;
}

function SyntheticSignInForm({ next }: { next: string | null }) {
  const tx=useCopy();
  const ready = useReady();
  const [working, setWorking] = useState(false);
  const [error, setError] = useState("");

  async function signIn(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (working) return;
    setWorking(true);
    setError("");
    try {
      const alias = String(new FormData(event.currentTarget).get("profile"));
      const session = await client.signIn({ alias, audience: "traveler" });
      notifySessionChange(session.alias);
      window.location.assign(destination(next));
    } catch (error) {
      setError(message(error));
      setWorking(false);
    }
  }

  return <form method="post" onSubmit={signIn} className="synthetic-form">
    {error && <TravelerNotice role="alert">{tx(error)}</TravelerNotice>}
    <Field>
      <FieldLabel htmlFor="account-profile">{tx("Traveler")}</FieldLabel>
      <div className="synthetic-row">
        <NativeSelect id="account-profile" name="profile" defaultValue="traveler_A" aria-describedby="account-profile-hint">
          <NativeSelectOption value="traveler_A">{tx("Traveler A")}</NativeSelectOption>
          <NativeSelectOption value="traveler_B">{tx("Traveler B")}</NativeSelectOption>
        </NativeSelect>
        <Button type="submit" variant="outline" className="synthetic-submit" disabled={!ready || working}>
          {tx(working ? "Signing in…" : "Sign in")}
        </Button>
      </div>
      <p className="field-hint" id="account-profile-hint">{tx("Test profiles. No password needed.")}</p>
    </Field>
  </form>;
}

const passwordMinimum = 15;

const createRules: FieldRules = {
  email: { missing: fieldMessages.newAccountEmailMissing },
  password: {
    missing: fieldMessages.newPasswordMissing,
    // The API's wording for a password over 128 characters (PM decision 40).
    tooLong: fieldMessages.newPasswordLong,
    check: (value) => {
      const short = passwordMinimum - [...value.normalize("NFKC")].length;
      return short > 0 ? newPasswordShort(short) : undefined;
    },
  },
};

function CreateAccountForm({ next }: { next: string | null }) {
  const tx=useCopy();
  const ready = useReady();
  const [working, setWorking] = useState(false);
  const [length, setLength] = useState(0);
  const long = length >= passwordMinimum;
  const fields = useFieldErrors(createRules);
  const retry = useRetryCountdown();
  const { error, show: setError } = useNoticeForWait(retry);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (working || retry.waiting) return;
    setError("");
    if (!fields.validate(event.currentTarget)) return;
    setWorking(true);
    try {
      const session = await client.createTraveler(credentials(event.currentTarget));
      notifySessionChange(session.alias);
      window.location.assign(destination(next, "/account?welcome=1"));
    } catch (error) {
      setError(authErrorMessage(error), startWait(retry, error));
      setWorking(false);
    }
  }

  return <form method="post" onSubmit={submit} onInput={fields.recheck} noValidate className="auth-form">
    {error && <TravelerNotice role="alert">{tx(error)}</TravelerNotice>}
    <FieldGroup>
      <EmailField id="create-email" autoComplete="email" error={fields.errors.email} />
      <div className="grid gap-2">
        <PasswordField id="create-password" autoComplete="new-password" describedBy="create-password-rule" error={fields.errors.password}
          onValue={(value) => setLength([...value.normalize("NFKC")].length)} />
        <p className="password-rule" id="create-password-rule" data-met={long} data-invalid={fields.errors.password ? true : undefined}>
          <span className="password-rule-icon" aria-hidden="true">{long ? <Check size={13} strokeWidth={3} /> : null}</span>{tx("At least")} {passwordMinimum} {tx("characters. A short phrase of unrelated words works well.")}</p>
      </div>
    </FieldGroup>
    <Button type="submit" variant="accent" size="lg" className="auth-submit" disabled={!ready || working || retry.waiting}
      aria-describedby={retry.waiting ? "create-retry" : undefined}>
      {tx(working ? "Creating account…" : "Create account")}{!working && <ArrowRight data-icon="inline-end" aria-hidden />}
    </Button>
    <RetryNote id="create-retry" retry={retry} className="field-hint tabular m-0" />
    <ul className="benefit-list">
      {benefits.map(({ icon: Icon, text }) => <li key={text}><span><Icon size={18} aria-hidden /></span>{tx(text)}</li>)}
    </ul>
  </form>;
}

const benefits = [
  { icon: Luggage, text: "Every booking, receipt and cancellation in My trips" },
  { icon: ReceiptText, text: "Save traveler details to speed up checkout" },
];

export function AuthScreen({ next, initialMode, allowFixtures = false }: { next: string | null; initialMode: "signin" | "create"; allowFixtures?: boolean }) {
  const tx=useCopy();
  const [mode, setMode] = useState(initialMode);
  const reduceMotion = useReducedMotion();
  // The server titles the first render; a tab switch retitles the document to match what is shown.
  const switched = useRef(false);
  useEffect(() => {
    if (!switched.current && mode === initialMode) return;
    switched.current = true;
    document.title = documentTitle(mode).split(" | ").map(part=>tx(part)).join(" | ");
  }, [mode, initialMode, tx]);
  const tabs = [["signin", "Sign in"], ["create", "Create account"]] as const;

  return <div className="auth-card" data-arrival data-auth-mode={mode}>
    <div className="title-block">
      <h1 className="page-title">{tx(mode === "signin" ? "Welcome back" : "Create your account")}</h1>
      <p className="lead">{tx(mode === "signin" ? "Sign in to book, see your trips and manage cancellations." : "Keep your bookings, receipts and cancellations together.")}</p>
    </div>
    <LayoutGroup id="auth-tabs">
      <div className="auth-tabs" role="tablist" aria-label={tx("Account access")}>
        {tabs.map(([id, label]) => <div key={id} role="tab" tabIndex={mode === id ? 0 : -1} aria-selected={mode === id} aria-controls={`auth-${id}`}
          id={`tab-${id}`} className="auth-tab" onClick={() => setMode(id)}
          onKeyDown={(event) => {
            if (["ArrowLeft", "ArrowRight"].includes(event.key)) { const other = id === "signin" ? "create" : "signin"; setMode(other); document.getElementById(`tab-${other}`)?.focus(); }
            if (event.key === "Enter" || event.key === " ") { event.preventDefault(); setMode(id); }
          }}>
          {mode === id && <motion.span className="auth-tab-pill" layoutId="auth-tab-pill" aria-hidden="true"
            transition={reduceMotion ? { duration: 0 } : { type: "spring", stiffness: 480, damping: 38 }} />}
          <span>{tx(label)}</span>
        </div>)}
      </div>
    </LayoutGroup>
    <div role="tabpanel" id={`auth-${mode}`} aria-labelledby={`tab-${mode}`}>
      {mode === "signin" ? <div className="auth-methods">
        <EmailSignInForm next={next} />
        {allowFixtures && <>
          <p className="auth-divider"><span>{tx("or use a test traveler")}</span></p>
          <SyntheticSignInForm next={next} />
        </>}
      </div> : <CreateAccountForm next={next} />}
    </div>
    <p className="auth-switch">
      {tx(mode === "signin" ? "New to DJL Travel?" : "Already have an account?")}{tx(" ")}
      <button type="button" className="text-link" onClick={() => setMode(mode === "signin" ? "create" : "signin")}>
        {tx(mode === "signin" ? "Create an account" : "Sign in instead")}
      </button>
    </p>
    <p className="auth-foot"><BadgeCheck size={15} aria-hidden /> {tx("Your password is protected with a salted hash.")}</p>
  </div>;
}

export function SignOutButton() {
  const tx=useCopy();
  const ready = useReady();
  const [working, setWorking] = useState(false);
  function signOut() {
    setWorking(true);
    void endTravelerSession();
  }
  return <Button variant="outline" className="dash-signout" data-tip={tx("Sign out")} onClick={signOut} disabled={!ready || working}><span className="ac-glyph"><LogOut data-icon="inline-start" aria-hidden /></span><span className="ac-label">{tx("Sign out")}</span></Button>;
}

// Saved details mirror the server: with consent ticked both name and email are required (the API
// refuses a partial profile); unticked, the form clears what is on file and needs neither.
export const savedNameMax = 90;
export const savedEmailMax = 254;
/** The server's saved-email shape (services/api/src/security/core.mjs), checked after trimming. */
export const savedEmailPattern = /^[^@]+@[^@]+\.[^@.]+$/;
export const savedEmailMessage = fieldMessages.savedEmailInvalid;
// Line breaks and hidden characters, which the API refuses in a saved name (security/names.mjs isSafeName).
const hiddenCharacters = /[\p{Cc}\p{Cf}]/u;

const detailsRules: FieldRules = {
  name: {
    missing: fieldMessages.savedNameMissing,
    tooLong: fieldMessages.savedNameLong,
    // The mobile app's rules and wording (PM decision 40): hidden characters first, then too short.
    check: (value) => hiddenCharacters.test(value) ? fieldMessages.travelerNameHidden
      : value.trim().length < 2 ? fieldMessages.savedNameShort : undefined,
  },
  email: {
    missing: fieldMessages.savedEmailMissing,
    email: fieldMessages.emailShape,
    tooLong: fieldMessages.emailLong,
    check: (value) => savedEmailPattern.test(value.trim()) ? undefined : savedEmailMessage,
  },
};

export function TravelerDetailsForm({ saved }: { saved: Account | null }) {
  const tx=useCopy();
  const router = useRouter();
  const ready = useReady();
  const [working, setWorking] = useState(false);
  const [error, setError] = useState("");
  const [feedback, setFeedback] = useState("");
  const [consent, setConsent] = useState(Boolean(saved?.saved));
  const fields = useFieldErrors(detailsRules);

  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (working) return;
    setError("");
    setFeedback("");
    if (consent && !fields.validate(event.currentTarget)) return;
    fields.setErrors({});
    setWorking(true);
    const form = new FormData(event.currentTarget);
    try {
      await client.saveAccount(consent
        ? { saved: true, name: String(form.get("name")).trim(), email: String(form.get("email")).trim() }
        : { saved: false });
      setFeedback(consent ? "Traveler details saved." : "Saved traveler details cleared.");
      router.refresh();
    } catch (error) {
      // The server's email refusal belongs on the email field, like the client-side check.
      if (error instanceof ApiError && error.status === 400 && error.code === "INVALID_DETAILS" && error.message === savedEmailMessage) {
        fields.setErrors({ email: savedEmailMessage });
        document.getElementById("account-email")?.focus();
      } else {
        setError(message(error));
      }
    } finally {
      setWorking(false);
    }
  }

  function toggleConsent(checked: boolean) {
    setConsent(checked);
    if (!checked) fields.setErrors({});
  }

  return <form key={JSON.stringify(saved)} method="post" onSubmit={save} onInput={fields.recheck} noValidate className="stack">
    {error && <TravelerNotice role="alert">{tx(error)}</TravelerNotice>}
    {feedback && <TravelerNotice role="status">{tx(feedback)}</TravelerNotice>}
    <FieldGroup>
      <div className="grid gap-4 sm:grid-cols-2">
        <Field data-invalid={fields.errors.name ? true : undefined}>
          <FieldLabel htmlFor="account-name">{tx("Full name")}</FieldLabel>
          <Input id="account-name" name="name" defaultValue={saved?.name} autoComplete="name" maxLength={savedNameMax}
            required={consent} {...invalidProps("account-name", fields.errors.name)} />
          <FieldError id="account-name" message={fields.errors.name} />
        </Field>
        <Field data-invalid={fields.errors.email ? true : undefined}>
          <FieldLabel htmlFor="account-email">{tx("Email")}</FieldLabel>
          <Input id="account-email" name="email" type="email" autoComplete="email" defaultValue={saved?.email} maxLength={savedEmailMax}
            spellCheck={false} autoCapitalize="none" required={consent} {...invalidProps("account-email", fields.errors.email)} />
          <FieldError id="account-email" message={fields.errors.email} />
        </Field>
      </div>
      <Field orientation="horizontal" className="consent-field">
        <Checkbox id="account-consent" name="consent" value="on" checked={consent} onCheckedChange={(state) => toggleConsent(state === true)} />
        <FieldLabel htmlFor="account-consent">{tx("Save these details for future checkouts")}</FieldLabel>
      </Field>
    </FieldGroup>
    <Button type="submit" variant="accent" className="w-fit" disabled={!ready || working}>{tx(working ? "Saving…" : "Save changes")}</Button>
  </form>;
}
