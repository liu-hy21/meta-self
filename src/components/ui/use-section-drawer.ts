"use client";

import { useEffect, type RefObject } from "react";

/** Activate focus containment only while the responsive drawer is actually overlaid. */
export function useSectionDrawer(open: boolean, ref: RefObject<HTMLElement | null>, onClose: () => void, query: string, backgroundSelector: string) {
  useEffect(() => {
    if (!open) return;
    const media = window.matchMedia(query);
    if (!media.matches) return;
    const previous = document.activeElement as HTMLElement | null;
    const background = document.querySelector<HTMLElement>(backgroundSelector);
    const previousInert = background?.inert ?? false;
    if (background) background.inert = true;
    const focusable = () => [...(ref.current?.querySelectorAll<HTMLElement>('a[href],button:not(:disabled),input:not(:disabled),textarea:not(:disabled),select:not(:disabled),[tabindex="0"]') ?? [])].filter((el) => el.getClientRects().length > 0);
    (focusable()[0] ?? ref.current)?.focus({ preventScroll: true });
    const onKey = (event: KeyboardEvent) => {
      if (event.defaultPrevented) return;
      // A nested settings dialog owns its own keyboard interaction.
      const nested = (document.activeElement as HTMLElement | null)?.closest('[role="dialog"]');
      if (nested && nested !== ref.current && !ref.current?.contains(nested)) return;
      if (event.key === "Escape") { event.preventDefault(); onClose(); }
      if (event.key === "Tab") {
        const nodes = focusable(), first = nodes[0], last = nodes.at(-1);
        if (!first) { event.preventDefault(); ref.current?.focus(); }
        else if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last?.focus(); }
        else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
      }
    };
    const onResize = () => { if (!media.matches) onClose(); };
    document.addEventListener("keydown", onKey);
    media.addEventListener("change", onResize);
    return () => {
      document.removeEventListener("keydown", onKey);
      media.removeEventListener("change", onResize);
      if (background) background.inert = previousInert;
      if (previous?.isConnected) previous.focus({ preventScroll: true });
    };
  }, [open, ref, onClose, query, backgroundSelector]);
}
