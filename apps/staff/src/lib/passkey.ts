import type { PasskeyChallengeRequest } from "@contract";
import { ApiError, client, message } from "@/lib/http";

function decode(value: string): Uint8Array<ArrayBuffer> {
  const base64 = value.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(value.length / 4) * 4, "=");
  return Uint8Array.from(atob(base64), character => character.charCodeAt(0));
}

function encode(value: ArrayBuffer): string {
  return btoa(String.fromCharCode(...new Uint8Array(value))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function requirePasskeySupport() {
  if (!window.PublicKeyCredential || !window.isSecureContext) {
    throw new Error("Open the staff console at localhost in a browser with passkey support.");
  }
}

export async function passkeyProof(request: PasskeyChallengeRequest) {
  requirePasskeySupport();
  const setup = await client.passkeyChallenge(request);
  if (!setup.credentialId) throw new Error("Register a passkey for this staff account first.");
  const credential = await navigator.credentials.get({ publicKey: {
    challenge: decode(setup.challenge), rpId: setup.rpId, timeout: 90_000, userVerification: "required",
    allowCredentials: [{ id: decode(setup.credentialId), type: "public-key" }],
  } }) as PublicKeyCredential | null;
  const response = credential?.response as AuthenticatorAssertionResponse | undefined;
  if (!credential || !response) throw new Error("Passkey verification was cancelled.");
  return {
    challengeId: setup.id, credentialId: encode(credential.rawId), clientData: encode(response.clientDataJSON),
    authenticatorData: encode(response.authenticatorData), signature: encode(response.signature),
    ...(response.userHandle ? { userHandle: encode(response.userHandle) } : {}),
  };
}

export async function enrollPasskey(alias: string, recoveryCode: string) {
  requirePasskeySupport();
  const setup = await client.passkeyChallenge({purpose: "enroll", alias, recoveryCode});
  if (!setup.userHandle) throw new Error("Passkey enrollment could not be started.");
  const credential = await navigator.credentials.create({ publicKey: {
    challenge: decode(setup.challenge), timeout: 90_000,
    rp: { name: "DJL Travel Staff", id: setup.rpId },
    user: { id: decode(setup.userHandle), name: alias, displayName: alias.replace(/_/g, " ") },
    pubKeyCredParams: [{ type: "public-key", alg: -7 }, { type: "public-key", alg: -257 }],
    authenticatorSelection: { userVerification: "required", residentKey: "preferred" },
    attestation: "none",
  } }) as PublicKeyCredential | null;
  const response = credential?.response as AuthenticatorAttestationResponse | undefined;
  if (!credential || !response?.attestationObject) {
    throw new Error("Use a modern browser and passkey provider to enroll this account.");
  }
  await client.enrollPasskey({
    challengeId: setup.id, credentialId: encode(credential.rawId),
    clientData: encode(response.clientDataJSON), attestationObject: encode(response.attestationObject),
  });
}

export function passkeyError(error: unknown): string {
  if (error instanceof DOMException) return "The browser did not complete passkey verification. Try again with your device unlocked.";
  // A refusal from the API reads as everywhere else in the app (RATE_LIMITED included, PM decision 130 (7)).
  if (error instanceof ApiError) return message(error);
  return error instanceof Error ? error.message : "Passkey verification could not be completed.";
}
