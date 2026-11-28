"use client";

import Link from "next/link";
import { useEffect, useRef, useState, useTransition } from "react";
import { addFamilyShopping, saveFamilyLazyPlan, setFamilyShoppingCompleted } from "@/app/actions/family-lazy";
import { SectionCard, sectionButton, sectionField, sectionPrimaryButton } from "@/components/ui/section-ui";
import { SectionDropdown } from "@/components/ui/section-dropdown";
import { lazyCategories, normalizeShoppingName, parseIngredients, type LazyPlanView, type ShoppingView } from "@/lib/family-lazy";
import "./lazy-world.css";

export function LazyWorld({ plans, shopping }: { plans: LazyPlanView[]; shopping: ShoppingView[] }) {
  const [pending, startTransition] = useTransition();
  const [error, setError] = useState("");
  const [undo, setUndo] = useState<ShoppingView | null>(null);
  const [editor, setEditor] = useState<LazyPlanView | "new" | null>(null);
  const [filter, setFilter] = useState("全部");
  const [showShopping, setShowShopping] = useState(false);
  const shoppingInput = useRef<HTMLInputElement>(null);
  const undoButton = useRef<HTMLButtonElement>(null);
  useEffect(() => { if (undo && !pending) undoButton.current?.focus(); }, [undo, pending]);
  const activeNames = new Set(shopping.map((item) => item.normalized));
  const categories = lazyCategories.filter((category) => plans.some((plan) => plan.category === category));
  const activeFilter = categories.some((category) => category === filter) ? filter : "全部";
  function run(action: () => Promise<{ ok: boolean; error?: string }>, success?: () => void) {
    setError("");
    startTransition(async () => {
      try {
        const result = await action();
        if (result.ok) success?.();
        else setError(result.error ?? "操作失败，请重试");
      } catch { setError("连接失败，请重试，未保存的内容已保留"); }
    });
  }

  return <div className="lazy-world">
    <div className="lazy-toolbar">
      <h1 className="text-xl font-semibold">懒人世界</h1>
      <button className={sectionButton} onClick={() => { setShowShopping(true); requestAnimationFrame(() => shoppingInput.current?.focus()); }}>＋ 补货</button>
    </div>
    {error && <p className="lazy-error" role="alert">{error}</p>}
    {undo && <div className="lazy-feedback" role="status"><span>已买到 {undo.name}</span><button ref={undoButton} disabled={pending} className={sectionButton} onClick={() => run(() => setFamilyShoppingCompleted(undo.id, false), () => setUndo(null))}>撤销</button><button className={sectionButton} aria-label="关闭完成提示" onClick={() => setUndo(null)}>×</button></div>}
    <div className={`lazy-layout ${shopping.length || showShopping ? "lazy-layout--shopping" : ""}`}>
      {(shopping.length > 0 || showShopping) && <SectionCard title="现在要做" className="lazy-shopping">
        <ul className="lazy-shopping-list">
          {shopping.map((item) => <li key={item.id}><label><input type="checkbox" checked={false} disabled={pending} onChange={() => run(() => setFamilyShoppingCompleted(item.id, true), () => setUndo(item))} /><span>{item.name}</span></label></li>)}
        </ul>
        <form className="lazy-add-shopping" onSubmit={(event) => {
          event.preventDefault();
          const input = shoppingInput.current;
          if (input) run(() => addFamilyShopping(input.value), () => { input.value = ""; input.focus(); });
        }}>
          <input ref={shoppingInput} disabled={pending} className={sectionField} required maxLength={120} aria-label="补货物品" placeholder="要买什么？" />
          <button disabled={pending} className={sectionPrimaryButton}>加入</button>
        </form>
        {!shopping.length && <button className={`${sectionButton} mt-3`} onClick={() => setShowShopping(false)}>收起</button>}
      </SectionCard>}
      <div className="lazy-plans">
        <div className="lazy-toolbar"><h2 className="section-module-title">常用方案</h2><button className={sectionPrimaryButton} disabled={editor !== null} onClick={() => setEditor("new")}>＋ 新增方案</button></div>
        {categories.length > 1 && <div className="lazy-filters" aria-label="筛选场景">{["全部", ...categories].map((category) => <button key={category} className={sectionButton} aria-pressed={activeFilter === category} onClick={() => setFilter(category)}>{category}</button>)}</div>}
        {editor && <PlanEditor key={editor === "new" ? "new" : editor.id} plan={editor === "new" ? null : editor} pending={pending} onCancel={() => setEditor(null)} onSave={(data) => run(() => saveFamilyLazyPlan(data), () => { setEditor(null); setFilter("全部"); })} />}
        {plans.filter((plan) => activeFilter === "全部" || plan.category === activeFilter).map((plan) => <SectionCard key={plan.id} className="lazy-plan">
          <details open={plans.length === 1 ? true : undefined}>
            <summary><span className="section-module-title">{plan.name}</span><span aria-hidden className="lazy-chevron">⌄</span></summary>
            <div className="lazy-plan-actions"><button className={sectionButton} disabled={editor !== null} onClick={() => setEditor(plan)}>编辑</button>{plan.dishId && <Link className={sectionButton} href={`/library/family/kitchen?mode=record&dx=${encodeURIComponent(plan.dishId)}`}>厨房做法 ↗</Link>}</div>
            <div className="lazy-recipe">
              <section><h3 className="section-module-title">{plan.category === "吃饭" ? "原材料" : "准备物品"}</h3>
                <ul className="lazy-ingredients">{parseIngredients(plan.materials).map((item) => {
                  const added = activeNames.has(normalizeShoppingName(item.name));
                  return <li key={item.name}><div><span>{item.name}</span>{item.amount && <span className="lazy-amount">{item.amount}</span>}</div><button className={sectionButton} aria-label={`${added ? "已加入" : "补货"} ${item.name}`} disabled={pending || added} onClick={() => run(() => addFamilyShopping(item.name))}>{added ? "已加入" : "补货"}</button></li>;
                })}</ul>
                {!plan.materials && <p className="lazy-empty">暂无物品</p>}
              </section>
              <section><h3 className="section-module-title">{plan.category === "吃饭" ? "烹饪流程" : "做法"}</h3>
                <ol className="lazy-steps">{plan.steps.split(/\n+/).map((step) => step.trim()).filter(Boolean).map((step, index) => <li key={index}><span aria-hidden className="lazy-step-number">{index + 1}</span><p>{step.replace(/^\d+[、.．）)]\s*/, "")}</p></li>)}</ol>
                {!plan.steps && <p className="lazy-empty">暂无做法</p>}
              </section>
            </div>
          </details>
        </SectionCard>)}
        {!plans.length && !editor && <SectionCard><button className={sectionButton} onClick={() => setEditor("new")}>添加第一个方案</button></SectionCard>}
      </div>
    </div>
  </div>;
}

function PlanEditor({ plan, pending, onCancel, onSave }: { plan: LazyPlanView | null; pending: boolean; onCancel: () => void; onSave: (data: FormData) => void }) {
  const [category, setCategory] = useState(plan?.category ?? "吃饭");
  return <SectionCard title={plan ? "编辑方案" : "新增方案"}>
    <form onSubmit={(event) => { event.preventDefault(); onSave(new FormData(event.currentTarget)); }}>
      <fieldset disabled={pending} className="lazy-editor">
      <input type="hidden" name="id" value={plan?.id ?? ""} />
      <label htmlFor="lazy-plan-name">名称</label><input autoFocus id="lazy-plan-name" className={sectionField} name="name" defaultValue={plan?.name ?? ""} required maxLength={80} />
      {plan ? <input type="hidden" name="category" value={category} /> : <><label htmlFor="lazy-plan-category">场景</label><SectionDropdown id="lazy-plan-category" name="category" label="场景" value={category} onChange={setCategory} options={lazyCategories.map((value) => ({ value, label: value }))} /></>}
      <label htmlFor="lazy-plan-materials">{category === "吃饭" ? "原材料" : "准备物品"}</label><textarea id="lazy-plan-materials" className={sectionField} name="materials" defaultValue={plan?.materials ?? ""} rows={5} placeholder="每行一种物品，可在名称后填写用量" maxLength={20000} />
      <label htmlFor="lazy-plan-steps">{category === "吃饭" ? "烹饪流程" : "做法"}</label><textarea id="lazy-plan-steps" className={sectionField} name="steps" defaultValue={plan?.steps ?? ""} rows={6} placeholder="每行一个步骤" maxLength={20000} />
      <div className="lazy-editor-footer"><button type="button" className={sectionButton} disabled={pending} onClick={onCancel}>取消</button><button className={sectionPrimaryButton} disabled={pending}>{pending ? "保存中…" : "保存方案"}</button></div>
      </fieldset>
    </form>
  </SectionCard>;
}
