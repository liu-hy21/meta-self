"use client";

import { useState } from "react";
import Link from "next/link";
import { SectionCard } from "@/components/ui/section-ui";

const stages = [
  { title: "朋友圈展示面", time: "出门前", goal: "让别人看见真实、具体的生活。", actions: ["头像清晰自然；简介留一个真实兴趣，方便别人开启话题。", "整理近期的日常、兴趣、朋友活动和作品。保留有内容的照片，不用凑数量。", "配文写发生了什么、自己的感受，少用空泛口号。朋友出镜先征求同意。"], example: "周末第一次做番茄牛肉，汤很成功，牛肉下次晚点放。", next: "主页能让人知道你喜欢什么，也有可以接话的内容。", stop: "不借车、盗图或编造职业与消费；不要公开自己或朋友的实时行踪。", link: "moments" },
  { title: "去哪搭讪", time: "选择场景", goal: "从你本来就想参与的活动里认识人。", actions: ["优先朋友聚会、兴趣课程、读书会、运动社群等允许自然交流的公共活动。", "选自己真正感兴趣、能重复参与的地方，共同经历更容易形成话题。", "先观察对方是否方便：正在交谈、戴耳机、赶路或专注工作时不打断。"], example: "先正常参与活动，在休息或交流环节聊刚才的共同体验。", next: "双方都有空，也有自然的共同话题。", stop: "不尾随，不堵住去路；不把服务人员的职业礼貌当成兴趣。", link: null },
  { title: "怎么开场", time: "先说一句", goal: "让对方可以轻松接话，也可以轻松结束。", actions: ["从眼前的活动或共同体验切入，提一个容易回答的问题。", "保持正常距离，简短介绍自己；先听回答，再分享一点自己的看法。", "根据回应继续，不连续盘问住址、收入、感情经历等私人信息。"], example: "你好，刚才那个分享挺有意思。你是第一次来这个活动吗？", next: "对方愿意展开回答，也主动接话或问你问题。", stop: "明确拒绝、转身离开或持续简短回应，就说“好的，祝你玩得开心”并结束。", link: null },
  { title: "搭讪时长", time: "看回应，不硬撑", goal: "留下轻松的交流，不把认识变成占用。", actions: ["可把最初 30–60 秒当作观察窗口，不设必须聊满的时长。", "双方投入时，初次聊几分钟即可；活动开始、朋友回来时自然结束。", "有共同话题且双方愿意，再问是否交换联系方式；也可以留下自己的联系方式让对方决定。"], example: "跟你聊得挺开心。我得回活动了，你愿意加个微信以后聊这个吗？", next: "对方自愿交换联系方式，或愉快地结束这次交流。", stop: "不愿交换就不追问原因，也不换渠道继续找人。时间只是练习参考，不是成功公式。", link: null },
  { title: "双向筛选", time: "几次互动中观察", goal: "判断是否适合继续认识，也让对方了解你。", actions: ["看双方是否都有主动性，能否尊重拒绝、时间和隐私。", "逐渐了解兴趣、作息和关系期待；以实际行为是否一致为依据。", "留意相处后的感受：自在、好奇，还是持续勉强和消耗。"], example: "我周末更喜欢运动和做饭，你一般怎么安排休息时间？", next: "双方都有继续了解的意愿，期待没有明显冲突。", stop: "不靠试探、贬低或故意冷落测试别人；明显不合适就礼貌结束。", link: "judge" },
  { title: "如何聊天", time: "接上共同话题", goal: "有来有回地了解，而不是维持消息数量。", actions: ["第一条说明自己是谁，接上见面时的话题；不套用群发式问候。", "用“回应对方 + 分享一点自己 + 一个相关问题”展开，不连续抛问题。", "按双方节奏回复；没有回复先留空间，不连发催促。"], example: "我是今天读书会的那位。你提到的书我翻了简介，那个观点挺有意思，你最喜欢哪一章？", next: "双方会分享细节，也愿意主动延续话题。", stop: "持续不回应或明确无意继续，就停止联系；不要把回复速度当成感情测试。", link: "chat" },
  { title: "邀约与复盘", time: "有共同兴趣之后", goal: "提出一次清楚、容易拒绝的邀请。", actions: ["围绕聊过的兴趣，给出具体活动、时间和公共地点，初次安排轻量。", "提前确认，尊重对方自行往返；变更计划先商量。", "结束后只复盘自己的行为：是否倾听、是否尊重边界、哪里更自然。"], example: "周六下午我想去看那个展，你有兴趣一起吗？没空也没关系。", next: "双方明确同意再确认安排；未接受就各自继续生活。", stop: "拒绝后不讨价还价。不要把认识的人当作转化指标，也不记录不必要的隐私。", link: "advance" },
];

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
