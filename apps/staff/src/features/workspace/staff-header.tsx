import { useCopy } from "#copy";
import {LanguagePicker} from "@/i18n/client";
import { BrandMark } from "@/components/brand-mark";
import { Badge } from "@/components/ui/badge";
import { initials, label } from "@/lib/module-rules";
import { ConsolePath } from "./console-path";
import { StaffSignOut } from "./session-controls";

type Identity = { alias: string; role: string };

// The staff topbar: the traveler wordmark language on the left (the link's accessible name starts
// with the visible "DJL Staff" text, WCAG 2.5.3 label in name); on the right the signed-in
// identity (not a control) and a visible Sign out button. Rendered without a form or search.
export function StaffHeader({ session }: { session: Identity | null }) {
  const tx=useCopy();
  const profile = process.env.DJL_REQUIRE_PROFILE;
  const notice = profile === "mock" ? tx("Internal test · Mock bookings · No charges")
    : profile === "sandbox" ? tx("Supplier sandbox · Test payments only") : null;
  return (
    <header className="staff-head">
      <a href="/staff" className="staff-logo" aria-label={tx("DJL Staff home")}
        aria-describedby={notice ? "staff-environment" : undefined} title={notice ?? undefined}>
        <BrandMark />
        <span className="staff-brand-name">
          <span className="staff-wordmark"><b>DJL</b> {tx("Staff")}</span>
          {notice && <small className="staff-test-mode" aria-hidden="true">{tx("Test mode")}</small>}
        </span>
      </a>
      {notice && <span id="staff-environment" className="sr-only">{notice}</span>}
      {session && <ConsolePath />}<LanguagePicker/>
      {session && (
        <div className="staff-user">
          <span className="staff-identity">
            <span className="staff-avatar" aria-hidden="true">
              {tx(initials(session.alias))}
            </span>
            <span className="staff-alias">{session.alias}</span>
            <Badge variant="outline" className="staff-role">
              {tx(label(session.role))}
            </Badge>
          </span>
          <StaffSignOut />
        </div>
      )}
    </header>
  );
}
