// One icon family for both web apps: Hugeicons, free Stroke Rounded (@hugeicons/core-free-icons),
// exposed under stable local names so staff call sites never import an icon set directly.
// Same wrap() pattern as apps/web/src/components/icons.tsx. HugeiconsIcon has no hooks,
// so these render in server and client components alike. Icons are decorative: every call
// site passes aria-hidden and keeps its accessible name in text.
import type { ComponentProps, ComponentType } from "react";
import { HugeiconsIcon } from "@hugeicons/react";
import * as H from "@hugeicons/core-free-icons";

type IconData = ComponentProps<typeof HugeiconsIcon>["icon"];
export type IconProps = Omit<ComponentProps<typeof HugeiconsIcon>, "icon" | "ref"> & { weight?: "light" | "regular" | "bold" };
export type Icon = ComponentType<IconProps>;

const strokes = { light: 1.25, regular: undefined, bold: 2.2 } as const;

function wrap(icon: IconData): Icon {
  function StaffIcon({ weight = "regular", strokeWidth, ...props }: IconProps) {
    return <HugeiconsIcon icon={icon} strokeWidth={strokeWidth ?? strokes[weight]} {...props} />;
  }
  return StaffIcon;
}

// Modules and navigation
export const Workspace = wrap(H.DashboardSquare01Icon);
export const LifeBuoy = wrap(H.LifebuoyIcon);
export const ShieldCheck = wrap(H.SecurityCheckIcon);
export const Wallet = wrap(H.Wallet01Icon);
export const StaffAccess = wrap(H.UserShield01Icon);
export const Audit = wrap(H.Audit01Icon);
export const MessageInbox = wrap(H.CustomerSupportIcon);

// Actions and states
export const ArrowLeft = wrap(H.ArrowLeft02Icon);
export const ArrowUpRight = wrap(H.ArrowUpRight01Icon);
export const Search = wrap(H.Search01Icon);
export const Fingerprint = wrap(H.FingerPrintIcon);
export const KeyRound = wrap(H.Key01Icon);
export const AlertCircle = wrap(H.AlertCircleIcon);
export const CheckCircle = wrap(H.CheckmarkCircle02Icon);
export const LogOut = wrap(H.Logout01Icon);
export const Inbox = wrap(H.InboxIcon);
export const Clock = wrap(H.Clock01Icon);
export const Check = wrap(H.Tick02Icon);
export const ChevronDown = wrap(H.ArrowDown01Icon);
export const ChevronLeft = wrap(H.ArrowLeft01Icon);
export const ChevronRight = wrap(H.ArrowRight01Icon);
export const MoreHorizontal = wrap(H.MoreHorizontalIcon);

// shadcn/ui primitives keep their upstream names so checkbox.tsx and pagination.tsx match apps/web.
export const CheckIcon = Check;
export const ChevronDownIcon = ChevronDown;
export const ChevronLeftIcon = ChevronLeft;
export const ChevronRightIcon = ChevronRight;
export const MoreHorizontalIcon = MoreHorizontal;
