import type { ReactNode } from "react";

export const sectionModuleTitle = "section-module-title";
export const sectionCard = "section-card";
export const sectionSurface = "section-surface";
export const sectionInsetCard = "section-inset-card";
export const sectionField = "section-field";
export const sectionButton = "section-button";
export const sectionPrimaryButton = "section-button section-button--primary";

export function SectionCard({ title, actions, tone = "default", children, className = "" }: {
  title?: ReactNode; actions?: ReactNode; tone?: "default" | "emphasis"; children: ReactNode; className?: string;
}) {
  return <section className={`section-card section-card--${tone} ${className}`}>
    {title || actions ? <header className="section-card-heading"><h2 className={sectionModuleTitle}>{title}</h2>{actions}</header> : null}
    {children}
  </section>;
}

export function SectionStatus({ tone, children }: { tone: "success" | "danger" | "neutral"; children: ReactNode }) {
  return <span className={`section-status section-status--${tone}`}><span aria-hidden className="section-status-dot" />{children}</span>;
}
