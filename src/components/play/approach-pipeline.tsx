"use client";

import { useState } from "react";
import Link from "next/link";
import { SectionCard } from "@/components/ui/section-ui";
import { stages } from "../../../ios/MetaSelfCore/Sources/MetaSelfCore/Resources/PlayGuide.json";

export function ApproachPipeline() {
  const [selected, setSelected] = useState(0);
  const stage = stages[selected];
  return <div className="grid gap-6">
    <nav aria-label="搭讪流程" className="grid grid-cols-2 gap-3 md:grid-cols-4 xl:grid-cols-7">
      {stages.map((item, index) => <button key={item.title} type="button" aria-current={selected === index ? "step" : undefined} onClick={() => setSelected(index)} className={`section-inset-card text-left focus-visible:outline-2 focus-visible:outline-offset-4 ${selected === index ? "!bg-[var(--section-selected)]" : "hover:!bg-[var(--section-selected)]"}`}><span className="mb-3 block text-xs text-[var(--section-muted)]">{String(index + 1).padStart(2, "0")}</span><span className="text-sm font-semibold">{item.title}</span></button>)}
    </nav>
    <SectionCard title={stage.title} actions={<span className="text-sm text-[var(--section-muted)]">{stage.time}</span>}>
      <p className="mb-6 text-sm leading-7">{stage.goal}</p>
      <div className="grid items-start gap-6 lg:grid-cols-2">
        <ol className="grid list-decimal gap-3 pl-5 text-sm leading-7">{stage.actions.map((action) => <li key={action}>{action}</li>)}</ol>
        <div className="grid gap-6"><blockquote className="section-inset-card text-sm leading-7">{stage.example}</blockquote><div><h3 className="section-module-title">继续的条件</h3><p className="mt-3 text-sm leading-7">{stage.next}</p></div><div><h3 className="section-module-title">结束与边界</h3><p className="mt-3 text-sm leading-7 text-[var(--section-muted)]">{stage.stop}</p></div></div>
      </div>
      <div className="mt-6 flex flex-wrap items-center justify-between gap-3 border-t border-[var(--section-line)] pt-6">
        {stage.link ? <Link className="section-button" href={`/play?tab=rhythm&rhythmAdd=${stage.link}`}>记录自己的做法</Link> : <Link className="section-button" href="/play?tab=places">查看去哪玩</Link>}
        <div className="flex gap-3"><button className="section-button disabled:opacity-40" disabled={selected === 0} onClick={() => setSelected(selected - 1)}>上一步</button><button className="section-button section-button--primary disabled:opacity-40" disabled={selected === stages.length - 1} onClick={() => setSelected(selected + 1)}>下一步</button></div>
      </div>
    </SectionCard>
  </div>;
}
