"use client";

import { createContext, useContext, type ReactNode } from "react";
import type { UiSection } from "@/lib/ui-section";

const SectionContext = createContext<UiSection | null>(null);
export const useUiSection = () => useContext(SectionContext);

export function SectionTheme({ section, children, className = "" }: { section: UiSection | null; children: ReactNode; className?: string }) {
  return (
    <SectionContext.Provider value={section}>
      <div data-section-workspace data-section-theme={section ?? undefined} className={`section-theme ${className}`}>{children}</div>
    </SectionContext.Provider>
  );
}
