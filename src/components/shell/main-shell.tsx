"use client";

import { Suspense, useCallback, useRef, useState } from "react";
import { useSectionDrawer } from "@/components/ui/use-section-drawer";
import { usePathname } from "next/navigation";
import { SectionTheme } from "@/components/ui/section-theme";
import { resolveUiSection } from "@/lib/ui-section";

import { EvidenceRail } from "@/components/shell/evidence-rail";
import { LogRailProvider } from "@/components/shell/log-rail-context";
import { LeftRail } from "@/components/shell/left-rail";
import { TopBar } from "@/components/shell/top-bar";
import type { BodyBoard } from "@/lib/queries/body";

export function MainShell({ board, children }: { board: BodyBoard; children: React.ReactNode }) {
  const pathname = usePathname();
  const section = resolveUiSection(pathname);
  const [navPath, setNavPath] = useState<string | null>(null);
  const navOpen = navPath === pathname;
  const navRef = useRef<HTMLDivElement>(null);
  const closeNav = useCallback(() => setNavPath(null), []);
  useSectionDrawer(navOpen, navRef, closeNav, "(max-width: 767px)", "[data-section-workspace]");
  return (
    <LogRailProvider defaultEvidence={board.evidence}>
      <div data-section-shell={section ?? (pathname === "/" ? "board" : undefined)} data-nav-open={navOpen} className="fixed inset-0 box-border min-h-0 overflow-hidden p-4">
        <div className="monitor flex h-full min-h-0 overflow-hidden">
          {navOpen ? <button type="button" className="section-nav-backdrop" aria-label="关闭导航" onClick={() => setNavPath(null)} /> : null}
          <div ref={navRef} role={navOpen ? "dialog" : undefined} aria-modal={navOpen || undefined} aria-label={navOpen ? "导航" : undefined} tabIndex={-1} className="section-navigation flex shrink-0">
            <LeftRail items={board.items} />
          </div>
          <SectionTheme section={section} className={`${section ? "relative" : ""} flex min-h-0 min-w-0 flex-1`}>
            <div className="flex min-h-0 min-w-0 flex-1 flex-col">
              <TopBar navigationToggle={section || pathname === "/" ? <button type="button" className="section-nav-toggle section-button" aria-label="打开导航" aria-expanded={navOpen} onClick={() => setNavPath(navOpen ? null : pathname)}><svg aria-hidden viewBox="0 0 20 20" className="size-4" fill="none" stroke="currentColor" strokeWidth="1.6"><path d="M3 5h14M3 10h14M3 15h14" /></svg></button> : null} />
              <div data-main-scroll className="min-h-0 flex-1 overflow-y-auto">{children}</div>
            </div>
            <Suspense fallback={null}>
              <EvidenceRail />
            </Suspense>
          </SectionTheme>
        </div>
      </div>
    </LogRailProvider>
  );
}
