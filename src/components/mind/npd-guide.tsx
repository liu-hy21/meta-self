import { SectionCard } from "@/components/ui/section-ui";

const harm = [
  ["贬低与羞辱", "反复嘲讽、否定能力，或在他人面前让你难堪。你可能开始怀疑自己，回避表达。"],
  ["否认与推责", "反复否认发生过的事，把自己的行为归咎于你。区分事实分歧与持续否认、扭曲经历的模式。"],
  ["控制与隔离", "限制社交、金钱或隐私，要求不断报备。你可能逐渐失去自主选择和支持。"],
  ["越界与利用", "拒绝后仍施压，用内疚或威胁要求你付出。关系中的资源与责任长期失衡。"],
];
const traits = [
  ["夸大的自我重要感", "夸大能力或成就，期待被视为优越、特殊的人。"],
  ["持续需要赞赏", "强烈依赖关注和认可，受到批评时可能表现出愤怒、羞耻或退缩。"],
  ["特权感与利用他人", "期待特殊待遇，可能利用他人实现自己的目标。"],
  ["共情困难", "难以识别或顾及他人的需要和感受；也可能伴随嫉妒和傲慢。"],
];
const responses = [
  ["被辱骂或贬低", "我愿意讨论具体事情，但不接受辱骂。继续这样，我会结束这次对话。", "在安全的情况下结束对话，避免反复证明自己的价值。"],
  ["被逼迫立即答应", "我现在不作决定，考虑后再回复。", "把决定留给自己；必要时改用书面沟通，明确时间和范围。"],
  ["事实被反复否认", "我们对这件事的说法不同，后续以书面约定为准。", "在安全、合法的前提下保存原始信息和时间线，区分原话、事实与自己的推测。"],
  ["边界被持续侵犯", "这件事我已经拒绝了，我不会继续讨论。", "根据实际情况减少接触；职场可使用正式沟通或申诉渠道，并寻找可信任的支持。"],
];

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
    <p className="text-sm leading-7 text-[var(--section-muted)]">NPD 指自恋型人格障碍，需要专业评估。自恋特质、伤害性行为和 NPD 不等同；保护自己的边界，不需要先证明对方患病。</p>
    <div className="grid items-start gap-6 lg:grid-cols-2">
      <SectionCard title="对他人的伤害"><ReadingRows rows={harm} /></SectionCard>
      <SectionCard title="症状与特征"><ReadingRows rows={traits} /><p className="mt-6 text-sm leading-7 text-[var(--section-muted)]">以上是部分临床特征，不能用作打分诊断。需考虑长期、跨情境的表现及功能受损程度。</p></SectionCard>
    </div>
    <SectionCard title="如何识别">
      <div className="grid gap-6 md:grid-cols-3">{[
        ["看事实", "具体说了什么、做了什么？把原话和行为与对动机的猜测分开。"],
        ["看模式", "这是偶发冲突，还是反复发生？是否愿意承担责任，并持续改变行为？"],
        ["看边界", "在已经表达拒绝后，是否尊重你的决定？你能否安全地表达不同意见？"],
      ].map(([title, body]) => <div key={title}><h3 className="text-sm font-semibold">{title}</h3><p className="mt-3 text-sm leading-7 text-[var(--section-muted)]">{body}</p></div>)}</div>
    </SectionCard>
    <div id="npd-response" className="scroll-mt-6"><SectionCard title="应对与反击">
      <div className="grid gap-6 md:grid-cols-2">{responses.map(([title, phrase, action]) => <article className="section-inset-card" key={title}>
        <h3 className="text-sm font-semibold">{title}</h3>
        <blockquote className="my-3 border-l-2 border-[var(--section-accent)] pl-3 text-sm leading-7">“{phrase}”</blockquote>
        <p className="text-sm leading-7 text-[var(--section-muted)]">{action}</p>
      </article>)}</div>
      <details className="mt-6 border-t border-[var(--section-line)] pt-6"><summary className="cursor-pointer text-sm font-semibold">出现威胁、跟踪或暴力时</summary><p className="mt-3 text-sm leading-7">优先去安全的地方，并联系可信任的人或当地紧急服务。不要为了验证对方是否为 NPD 而试探或激怒对方。离开、留证或减少接触都应结合实际风险制定计划；如果设备可能被监控，使用安全设备寻求支持。</p></details>
    </SectionCard></div>
    <details className="text-sm text-[var(--section-muted)]"><summary className="cursor-pointer">参考资料</summary><ul className="mt-3 grid gap-3">
      <li><a className="underline underline-offset-4" href="https://www.mayoclinic.org/diseases-conditions/narcissistic-personality-disorder/symptoms-causes/syc-20366662" target="_blank" rel="noreferrer">梅奥诊所 · NPD 症状与成因</a></li>
      <li><a className="underline underline-offset-4" href="https://medlineplus.gov/ency/article/000934.htm" target="_blank" rel="noreferrer">MedlinePlus · NPD 专业评估</a></li>
      <li><a className="underline underline-offset-4" href="https://www.thehotline.org/what-is-a-safety-plan/" target="_blank" rel="noreferrer">The Hotline · 安全计划</a></li>
    </ul></details>
  </section>;
}
