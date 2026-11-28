import Link from "next/link";

import type { ChoresViewMode } from "@/lib/chores";
import { choresPageQuery } from "@/lib/chores";

const options: { mode: ChoresViewMode; label: string }[] = [
  { mode: "board", label: "看板" },
  { mode: "record", label: "记录" },
];

export function ChoresModeSwitch({ mode }: { mode: ChoresViewMode }) {
  return (
    <div
      role="group"
      aria-label="家务视图"
      className="section-segmented inline-flex gap-1"
    >
      {options.map((o) => {
        const active = o.mode === mode;
        return (
          <Link
            key={o.mode}
            aria-current={active ? "page" : undefined}
            href={`/library/family/chores${choresPageQuery({ mode: o.mode })}`}
            scroll={false}
            className="section-button section-tab"
          >
            {o.label}
          </Link>
        );
      })}
    </div>
  );
}
