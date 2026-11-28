"use client";

import { createPortal } from "react-dom";
import { useCallback, useEffect, useId, useRef, useState, type KeyboardEvent } from "react";
import { useUiSection } from "@/components/ui/section-theme";

type Option = { value: string; label: string };
export type SectionDropdownProps = {
  options: Option[]; value?: string; defaultValue?: string; onChange?: (value: string) => void;
  id?: string; name?: string; compact?: boolean; label: string; disabled?: boolean; tone?: "default" | "dark";
};

export function SectionDropdown({ options, value, defaultValue, onChange, name, id: triggerId, compact = false, label, disabled = false, tone = "default" }: SectionDropdownProps) {
  const section = useUiSection();
  const [localValue, setLocalValue] = useState(defaultValue ?? options[0]?.value ?? "");
  const current = value ?? localValue;
  const [position, setPosition] = useState<{ left: number; top: number; width: number; maxHeight: number } | null>(null);
  const trigger = useRef<HTMLButtonElement>(null);
  const menu = useRef<HTMLDivElement>(null);
  const id = useId();
  const selected = options.find((option) => option.value === current);
  const close = (focus = false) => { setPosition(null); if (focus) trigger.current?.focus(); };
  const measure = useCallback(() => {
    const rect = trigger.current!.getBoundingClientRect();
    const width = Math.min(Math.max(rect.width, 144), window.innerWidth - 16);
    const below = window.innerHeight - rect.bottom - 12;
    const above = rect.top - 12;
    const height = Math.min(240, options.length * 40 + 8);
    const opensBelow = below >= height || below >= above;
    const maxHeight = Math.min(height, opensBelow ? below : above);
    return { left: Math.max(8, Math.min(rect.left, window.innerWidth - width - 8)), top: opensBelow ? rect.bottom + 4 : Math.max(8, rect.top - maxHeight - 4), width, maxHeight: Math.max(40, maxHeight) };
  }, [options.length]);
  const show = () => {
    if (disabled || !options.length) return;
    setPosition(measure());
  };

  useEffect(() => {
    if (!position) return;
    if (!menu.current?.contains(document.activeElement)) (menu.current?.querySelector<HTMLButtonElement>('[aria-selected="true"]') ?? menu.current?.querySelector<HTMLButtonElement>("button"))?.focus({ preventScroll: true });
    const outside = (event: PointerEvent) => {
      if (!trigger.current?.contains(event.target as Node) && !menu.current?.contains(event.target as Node)) setPosition(null);
    };
    const scroll = (event: Event) => {
      if (menu.current?.contains(event.target as Node)) return;
      const rect = trigger.current?.getBoundingClientRect();
      if (!rect || rect.bottom < 0 || rect.top > window.innerHeight) { setPosition(null); return; }
      const next = measure();
      setPosition((current) => current && current.left === next.left && current.top === next.top && current.width === next.width && current.maxHeight === next.maxHeight ? current : next);
    };
    const resize = () => setPosition(null);
    document.addEventListener("pointerdown", outside);
    window.addEventListener("scroll", scroll, true);
    window.addEventListener("resize", resize);
    return () => {
      document.removeEventListener("pointerdown", outside);
      window.removeEventListener("scroll", scroll, true);
      window.removeEventListener("resize", resize);
    };
  }, [position, measure]);

  function navigate(event: KeyboardEvent<HTMLDivElement>) {
    const buttons = [...(menu.current?.querySelectorAll<HTMLButtonElement>("[role=option]") ?? [])];
    const index = buttons.indexOf(document.activeElement as HTMLButtonElement);
    if (event.key === "Escape") { event.preventDefault(); close(true); }
    if (event.key === "Tab") close(true);
    const offset = event.key === "ArrowDown" ? 1 : event.key === "ArrowUp" ? -1 : 0;
    if (offset || event.key === "Home" || event.key === "End") {
      event.preventDefault();
      buttons[event.key === "Home" ? 0 : event.key === "End" ? buttons.length - 1 : (index + offset + buttons.length) % buttons.length]?.focus();
    }
  }

  return <>
    {name ? <input type="hidden" name={name} value={current} disabled={disabled} /> : null}
    <button ref={trigger} id={triggerId} type="button" disabled={disabled} aria-label={label} aria-haspopup="listbox" aria-expanded={Boolean(position)} aria-controls={position ? id : undefined}
      data-tone={tone} className={`section-dropdown-trigger ${compact ? "section-dropdown-trigger--compact" : ""}`}
      onClick={() => position ? close() : show()} onKeyDown={(event) => { if (["ArrowDown", "ArrowUp"].includes(event.key)) { event.preventDefault(); show(); } }}>
      <span>{selected?.label ?? "请选择"}</span>
      <svg aria-hidden viewBox="0 0 20 20" className="size-4 shrink-0" fill="none" stroke="currentColor" strokeWidth="1.6"><path d={position ? "m5 12 5-5 5 5" : "m5 8 5 5 5-5"} /></svg>
    </button>
    {position && createPortal(<div data-section-theme={section ?? "play"} data-tone={tone} ref={menu} id={id} role="listbox" aria-label={label} className="section-dropdown-menu" style={position} onKeyDown={navigate}>
      {options.map((option) => <button key={option.value} type="button" role="option" aria-selected={option.value === current} onClick={() => { setLocalValue(option.value); onChange?.(option.value); close(true); }}>
        <span>{option.label}</span>{option.value === current ? <span aria-hidden>✓</span> : null}
      </button>)}
    </div>, document.body)}
  </>;
}
