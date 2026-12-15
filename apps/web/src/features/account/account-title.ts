// Distinct document titles for the three states of /account (WCAG 2.4.2): the signed-in
// dashboard, the sign-in form and the create-account form. The root layout's template adds
// the site name; documentTitle() mirrors it for client-side tab switches.

export type AccountView = "dashboard" | "signin" | "create";

export const accountTitles: Record<AccountView, string> = {
  dashboard: "Account",
  signin: "Sign in",
  create: "Create an account",
};

export const siteTitleSuffix = " | DJL Travel";

export function authMode(mode: string): "signin" | "create" {
  return mode === "create" ? "create" : "signin";
}

export function accountView(signedIn: boolean, mode: string): AccountView {
  return signedIn ? "dashboard" : authMode(mode);
}

export function documentTitle(view: AccountView) {
  return accountTitles[view] + siteTitleSuffix;
}
