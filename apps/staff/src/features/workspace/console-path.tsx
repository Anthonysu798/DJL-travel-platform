"use client";
import { useCopy } from "#copy";
import { usePathname } from "next/navigation";
import { Workspace, ChevronRight } from "@/components/icons";
import { isModule, modules } from "@/lib/modules";

export function ConsolePath() {
  const tx=useCopy();
  const path = usePathname()?.split("/") ?? [];
  const module = path[2];
  return (
    <div className="ops-path">
      <Workspace aria-hidden size={17} />
      <a href="/staff">{tx("Operations")}</a>
      <ChevronRight aria-hidden size={14} />
      {isModule(module) ? (
        <>
          <a href={"/staff/" + module}>{tx(modules[module].label)}</a>
          {path[3] && (
            <>
              <ChevronRight aria-hidden size={14} />{tx("Record")}</>
          )}
        </>
      ) : (
        <span>{tx("Overview")}</span>
      )}
    </div>
  );
}
