"use client";
import { useLayoutEffect, useRef, useState, useTransition } from "react";
import { saveAnnualPlan } from "@/app/actions/annual-plan";
import type { AnnualPlanContent } from "@/lib/annual-plan";
import "./annual-plan-board.css";

export function AnnualPlanBoard({ initial, initialVersion }: { initial: AnnualPlanContent; initialVersion: number }) {
  const [content, setContent] = useState(initial);
  const [version, setVersion] = useState(initialVersion);
  const [conflict, setConflict] = useState<{ content: AnnualPlanContent; version: number } | null>(null);
  const [message, setMessage] = useState("");
  const [pending, startTransition] = useTransition();
  function change(group: number, value: string, task?: number, step?: number) {
    setContent(current => current.map((item, index) => index !== group ? item : task === undefined ? { ...item, name: value } : { ...item, tasks: item.tasks.map((entry, n) => n !== task ? entry : step === undefined ? { ...entry, title: value } : { ...entry, steps: entry.steps.map((text, s) => s === step ? value : text) }) }));
    if (!conflict) setMessage("未保存");
  }

  function submit(expectedVersion: number) {
    startTransition(async () => {
      try {
        const result = await saveAnnualPlan({ content, version: expectedVersion });
        if (result.status === "saved") {
          setVersion(result.version);
          setConflict(null);
          setMessage("已保存");
        } else if (result.status === "conflict") {
          setConflict(result.latest);
          setMessage("服务器上的规划已更新，当前草稿仍保留。");
        } else {
          setMessage(result.message);
        }
      } catch {
        setMessage("连接失败，内容已保留，请重试。");
      }
    });
  }

  return <form className="annual-board" onSubmit={event => {
    event.preventDefault();
    if (!pending && !conflict) submit(version);
  }}>
    <header className="annual-header">
      <h1>2027 年三三制年度规划</h1>
      <div className="annual-actions">
        <span role="status">{message}</span>
        {conflict ? <>
          <button type="button" disabled={pending} onClick={() => {
            setContent(conflict.content);
            setVersion(conflict.version);
            setConflict(null);
            setMessage("已载入服务器版本");
          }}>载入服务器版本</button>
          <button type="button" disabled={pending} onClick={() => submit(conflict.version)}>
            {pending ? "保存中…" : "用草稿覆盖"}
          </button>
        </> : <button disabled={pending}>{pending ? "保存中…" : "保存规划"}</button>}
      </div>
    </header>
    <fieldset disabled={pending} className="annual-fields"><table className="annual-table">
      <caption className="sr-only">三个年度板块，每个板块三个子任务，每个子任务三项拆解</caption>
      <colgroup><col className="annual-col-group" /><col className="annual-col-task" /><col /></colgroup>
      <thead><tr><th scope="col">年度板块</th><th scope="col">子任务</th><th scope="col">三项拆解</th></tr></thead>
      {content.map((group, index) => <tbody key={index}>{group.tasks.map((task, taskIndex) => <tr key={taskIndex}>
        {taskIndex === 0 && <th rowSpan={3} scope="rowgroup" className="annual-group"><label htmlFor={`group-${index}`} className="annual-number">0{index + 1}</label><PlanField id={`group-${index}`} label={`板块${index + 1}名称`} placeholder={`填写板块${index + 1}`} value={group.name} maxLength={80} onChange={value => change(index, value)} /></th>}
        <td className="annual-task"><label htmlFor={`task-${index}-${taskIndex}`} className="annual-task-number">{index + 1}.{taskIndex + 1}</label><PlanField id={`task-${index}-${taskIndex}`} label={`板块${index + 1}子任务${taskIndex + 1}`} placeholder="填写子任务" value={task.title} onChange={value => change(index, value, taskIndex)} /></td>
        <td className="annual-steps">{task.steps.map((step, stepIndex) => <div className="annual-step" key={stepIndex}><label htmlFor={`step-${index}-${taskIndex}-${stepIndex}`}>{stepIndex + 1}</label><PlanField id={`step-${index}-${taskIndex}-${stepIndex}`} label={`板块${index + 1}子任务${taskIndex + 1}拆解${stepIndex + 1}`} placeholder="填写具体行动" value={step} onChange={value => change(index, value, taskIndex, stepIndex)} /></div>)}</td>
      </tr>)}</tbody>)}
    </table></fieldset>
  </form>;
}

function PlanField({ id, label, placeholder, value, maxLength = 3000, onChange }: { id: string; label: string; placeholder: string; value: string; maxLength?: number; onChange: (value: string) => void }) {
  const ref = useRef<HTMLTextAreaElement>(null);
  useLayoutEffect(() => {
    const field = ref.current;
    if (!field) return;
    const resize = () => { field.style.height = "0px"; field.style.height = `${field.scrollHeight + 2}px`; };
    resize();
    let width = field.clientWidth;
    const observer = new ResizeObserver(() => { if (field.clientWidth !== width) { width = field.clientWidth; resize(); } });
    observer.observe(field);
    return () => observer.disconnect();
  }, [value]);
  return <textarea ref={ref} id={id} aria-label={label} placeholder={placeholder} value={value} maxLength={maxLength} rows={1} onChange={event => onChange(event.target.value)} />;
}
