// Module rules plus their icons. Pure helpers live in module-rules.ts and are re-exported here
// so existing imports keep working.
import { Audit, LifeBuoy, MessageInbox, ShieldCheck, StaffAccess, Wallet, type Icon } from "@/components/icons";
import { moduleRules } from "./module-rules";

export { allowed, initials, isModule, itemHref, label, moduleOrder, money, type Module } from "./module-rules";

export const modules = {
  cases: { ...moduleRules.cases, icon: LifeBuoy },
  support: { ...moduleRules.support, icon: MessageInbox },
  risk: { ...moduleRules.risk, icon: ShieldCheck },
  refunds: { ...moduleRules.refunds, icon: Wallet },
  access: { ...moduleRules.access, icon: StaffAccess },
  audit: { ...moduleRules.audit, icon: Audit },
} as const satisfies Record<keyof typeof moduleRules, { icon: Icon }>;
