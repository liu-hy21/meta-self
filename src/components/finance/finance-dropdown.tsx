"use client";

import { SectionDropdown, type SectionDropdownProps } from "@/components/ui/section-dropdown";

export function FinanceDropdown(props: Omit<SectionDropdownProps, "tone">) {
  return <SectionDropdown {...props} tone="dark" />;
}
