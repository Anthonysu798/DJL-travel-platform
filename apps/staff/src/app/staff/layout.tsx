import { requestCopy } from "@/i18n/server";
import "../console.css";
import { Fingerprint, Search } from "@/components/icons";
import { getSession } from "@/lib/server-http";
import { allowed, moduleOrder } from "@/lib/modules";
import { StaffHeader } from "@/features/workspace/staff-header";
import { WorkspaceNav } from "@/features/workspace/workspace-nav";
import { SessionGuard } from "@/features/workspace/session-guard";

export const dynamic = "force-dynamic";

export default async function StaffLayout({ children }: { children: React.ReactNode }) {
  const {tx}=await requestCopy();
  const session = await getSession();
  const permitted = session ? moduleOrder.filter((module) => allowed(module, session.role)) : [];
  const content = (
    <div className={session ? "ops-console" : "ops-entry"}>
      <StaffHeader session={session} />
      <div className={`staff-frame ${session ? "" : "unsigned"}`}>
        {session && (
          <aside className="ops-side">
            <p>{tx("Operations")}</p>
            <WorkspaceNav permitted={permitted} />
            {permitted[0] && (
              <a
                className="ops-lookup"
                aria-label={tx("Find a record")}
                href={"/staff/" + permitted[0] + "#filter-" + permitted[0]}
              >
                <Search size={18} aria-hidden />{tx("Find a record")}</a>
            )}
            <div className="ops-session">
              <Fingerprint size={24} aria-hidden />
              <strong>{tx("Passkey session")}</strong>
              <span>{tx("Signed out after 15 minutes of inactivity.")}</span>
            </div>
          </aside>
        )}
        <main className="staff-content" id="staff-main" tabIndex={-1}>
          {children}
        </main>
      </div>
    </div>
  );
  return session ? <SessionGuard session={session}>{content}</SessionGuard> : content;
}
