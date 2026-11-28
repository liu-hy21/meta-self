import Link from "next/link";

import type { PlayTab } from "@/lib/play-rhythm";

const tabs: { key: PlayTab; label: string; href: string }[] = [
  { key: "approach", label: "搭讪", href: "/play" },
  { key: "places", label: "去哪玩", href: "/play?tab=places" },
  { key: "rhythm", label: "玩的节奏", href: "/play?tab=rhythm" },
];

export function PlayTabs({ current }: { current: PlayTab }) {
  return (
    <nav aria-label="玩商分区" className="flex flex-wrap gap-2">
      {tabs.map((tab) => {
        const active = tab.key === current;
        return (
          <Link key={tab.key} href={tab.href} aria-current={active ? "page" : undefined} className="section-button section-tab">
            {tab.label}
          </Link>
        );
      })}
    </nav>
  );
}
