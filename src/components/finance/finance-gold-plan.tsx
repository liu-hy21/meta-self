"use client";

import { useState, type FormEvent } from "react";
import { useTransition } from "react";
import { saveFinanceGoldPlan } from "@/app/actions/finance-gold-plan";
import { calculateGoldPlan, formatGoldDecimal, goldDrawdownLevels, type GoldPlanRow } from "@/lib/finance-gold-plan";
import type { GoldPlanInput } from "@/lib/finance-gold-plan";

const inputClass = "section-field w-full pr-9 tabular-nums";
const money = (n: number) => `¥${n.toLocaleString("zh-CN", { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
const percent = (n: number) => `${(n * 100).toFixed(2)}%`;
const decimal = /^(?:\d+)(?:\.\d{1,2})?$/;

export function FinanceGoldPlan({ initialPlan }: { initialPlan: GoldPlanInput | null }) {
  const [high, setHigh] = useState(initialPlan ? String(initialPlan.highPriceCny) : "");
  const [cash, setCash] = useState(initialPlan ? String(initialPlan.cashCny) : "");
  const [first, setFirst] = useState(initialPlan ? String(initialPlan.firstDrawdownPct) : "");
  const [fifth, setFifth] = useState(initialPlan ? String(initialPlan.fifthDrawdownPct) : "");
  const [rows, setRows] = useState<GoldPlanRow[] | null>(() => {
    if (!initialPlan) return null;
    return calculateGoldPlan(initialPlan.highPriceCny, goldDrawdownLevels(initialPlan.firstDrawdownPct, initialPlan.fifthDrawdownPct), initialPlan.cashCny);
  });
  const [error, setError] = useState("");
  const [isSaving, startSaving] = useTransition();
  const clearError = () => setError("");
  const displayedCents = rows ? (() => {
    const total = Math.round(rows.reduce((sum, row) => sum + row.amount, 0) * 100);
    const cents = rows.map((row) => Math.floor(row.amount * 100));
    const order = rows.map((row, index) => ({ index, remainder: row.amount * 100 - cents[index] })).sort((a, b) => b.remainder - a.remainder);
    for (let i = 0, remaining = total - cents.reduce((a, b) => a + b, 0); i < remaining; i++) cents[order[i].index]++;
    return cents;
  })() : [];

  function analyze(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (![high, cash, first, fifth].every((value) => decimal.test(value))) {
      setError("请填写全部数值，最多保留两位小数。");
      return;
    }
    try {
      const highPriceCny = Number(high);
      const firstDrawdownPct = Number(first);
      const fifthDrawdownPct = Number(fifth);
      const cashCny = Number(cash);
      const calculatedRows = calculateGoldPlan(highPriceCny, goldDrawdownLevels(firstDrawdownPct, fifthDrawdownPct), cashCny);
      setRows(calculatedRows);
      setError("");
      const payload = new FormData(event.currentTarget);
      startSaving(async () => {
        const result = await saveFinanceGoldPlan(payload);
        if (!result.ok) setError(result.error);
      });
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "无法计算买入计划。");
    }
  }

  return (
    <div className="mt-6 space-y-6">
      <div className="flex items-center justify-between gap-3">
        <h3 className="section-module-title">黄金买入计划</h3>
        <button type="submit" form="gold-plan-form" className="section-button section-button--primary" disabled={isSaving}>{isSaving ? "保存中" : "分析"}</button>
      </div>
      <form id="gold-plan-form" onSubmit={analyze} className="space-y-3" noValidate>
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
          <label className="block text-sm lg:col-span-1">高点价格
            <input name="highPriceCny" className={`${inputClass} mt-2`} inputMode="decimal" value={high} onChange={(e) => { setHigh(e.target.value); clearError(); }} placeholder="0.00" />
          </label>
          <div className="block text-sm lg:col-span-2">
            <span>买入区间</span>
            <div className="mt-2 grid grid-cols-2 gap-3">
              {([{ label: "第一档", value: first, set: setFirst }, { label: "第五档", value: fifth, set: setFifth }]).map(({ label, value, set }) => <label key={label} className="relative block"><span className="sr-only">{label}回撤</span>
                <span className="relative block"><input name={label === "第一档" ? "firstDrawdownPct" : "fifthDrawdownPct"} className={inputClass} inputMode="decimal" value={value} onChange={(e) => { set(e.target.value); clearError(); }} placeholder="0.00" /><span className="pointer-events-none absolute right-3 top-1/2 -translate-y-1/2 text-sm text-[var(--muted)]">%</span></span>
              </label>)}
            </div>
          </div>
          <label className="block text-sm">投入现金
            <input name="cashCny" className={`${inputClass} mt-2`} type="text" inputMode="decimal" autoComplete="off" value={cash} onChange={(e) => { setCash(e.target.value); clearError(); }} placeholder="0.00" />
          </label>
        </div>
        {error && <p role="alert" className="text-sm text-red-700">{error}</p>}
      </form>
      {rows && <>
        <div className="overflow-x-auto">
          <table className="finance-buy-plan-table w-full min-w-[850px] text-left text-sm tabular-nums">
            <thead><tr className="border-b border-[var(--ink)]/15 text-[var(--muted)]">
              <th scope="col" className="px-3 py-3 font-medium">回撤档</th><th scope="col" className="px-3 py-3 font-medium">触发价格</th><th scope="col" className="px-3 py-3 font-medium">买入比例</th><th scope="col" className="px-3 py-3 font-medium">买入克数</th><th scope="col" className="px-3 py-3 font-medium">本档买入</th><th scope="col" className="px-3 py-3 font-medium">平均成本</th><th scope="col" className="px-3 py-3 font-medium">到该档时浮亏</th>
            </tr></thead>
            <tbody>{rows.map((row, i) => <tr key={i} className="border-b border-[var(--ink)]/10 last:border-0">
              <th scope="row" className="whitespace-nowrap px-3 py-4 font-medium">第{i + 1}档 · {formatGoldDecimal(row.drawdown)}%</th>
              <td className="px-3 py-4"><span>{money(row.triggerPrice)}</span></td><td className="px-3 py-4">{percent(row.allocation)}</td><td className="px-3 py-4"><span>{Math.round(row.shares).toLocaleString("zh-CN")}</span></td>
              <td className="whitespace-nowrap px-3 py-4"><span className="font-medium text-[var(--ink)]">{money(displayedCents[i] / 100)}</span></td>
              <td className="px-3 py-4">{money(row.averageCost)}</td><td className="px-3 py-4">{percent(row.loss)}</td>
            </tr>)}</tbody>
          </table>
        </div>
      </>}
    </div>
  );
}
