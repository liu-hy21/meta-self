import { SectionCard } from "@/components/ui/section-ui";

import guide from "../../../ios/MetaSelfCore/Sources/MetaSelfCore/Resources/MindGuide.json";

const { harm, traits, recognition, responses } = guide;

function ReadingRows({ rows }: { rows: string[][] }) {
  return <div className="divide-y divide-[var(--section-line)]">{rows.map(([title, body]) => <details key={title} className="py-4 first:pt-0 last:pb-0">
    <summary className="cursor-pointer text-sm font-medium focus-visible:outline-2 focus-visible:outline-offset-4">{title}</summary>
    <p className="mt-3 text-sm leading-7 text-[var(--section-muted)]">{body}</p>
  </details>)}</div>;
}

export function MindNpdGuide() {
  return <section className="grid gap-6" aria-labelledby="npd-heading">
    <div className="flex flex-wrap items-center justify-between gap-3">
      <h2 id="npd-heading" className="section-module-title">NPD · 识别与应对</h2>
      <a href="#npd-response" className="section-button">查看应对</a>
    </div>
    <p className="text-sm leading-7 text-[var(--section-muted)]">{guide.introduction}</p>
    <div className="grid items-start gap-6 lg:grid-cols-2">
      <SectionCard title="对他人的伤害"><ReadingRows rows={harm} /></SectionCard>
      <SectionCard title="症状与特征"><ReadingRows rows={traits} /><p className="mt-6 text-sm leading-7 text-[var(--section-muted)]">{guide.traitsNote}</p></SectionCard>
    </div>
    <SectionCard title="如何识别">
      <div className="grid gap-6 md:grid-cols-3">{recognition.map(([title, body]) => <div key={title}><h3 className="text-sm font-semibold">{title}</h3><p className="mt-3 text-sm leading-7 text-[var(--section-muted)]">{body}</p></div>)}</div>
    </SectionCard>
    <div id="npd-response" className="scroll-mt-6"><SectionCard title="应对与反击">
      <div className="grid gap-6 md:grid-cols-2">{responses.map(([title, phrase, action]) => <article className="section-inset-card" key={title}>
        <h3 className="text-sm font-semibold">{title}</h3>
        <blockquote className="my-3 border-l-2 border-[var(--section-accent)] pl-3 text-sm leading-7">“{phrase}”</blockquote>
        <p className="text-sm leading-7 text-[var(--section-muted)]">{action}</p>
      </article>)}</div>
      <details className="mt-6 border-t border-[var(--section-line)] pt-6"><summary className="cursor-pointer text-sm font-semibold">出现威胁、跟踪或暴力时</summary><p className="mt-3 text-sm leading-7">{guide.safety}</p></details>
    </SectionCard></div>
    <details className="text-sm text-[var(--section-muted)]"><summary className="cursor-pointer">参考资料</summary><ul className="mt-3 grid gap-3">
      {guide.references.map(({ title, url }) => <li key={url}><a className="underline underline-offset-4" href={url} target="_blank" rel="noreferrer">{title}</a></li>)}
    </ul></details>
  </section>;
}
