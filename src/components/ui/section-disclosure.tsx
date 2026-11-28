"use client";

import { useId, useState, type ReactNode } from "react";

export function SectionDisclosure({ label, children }: { label: string; children: ReactNode }) {
  const [expanded, setExpanded] = useState(false);
  const id = useId();
  return <div className="section-upload-disclosure" data-expanded={expanded}>
    <button type="button" className="section-button section-upload-toggle" aria-expanded={expanded} aria-controls={id} onClick={() => setExpanded(!expanded)}>{expanded ? "收起上传" : label}</button>
    <div id={id} className="section-upload-content">{children}</div>
  </div>;
}
