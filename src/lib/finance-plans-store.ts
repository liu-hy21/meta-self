import { prisma } from "@/lib/db";
import { calculateQqqPlan, qqqDrawdownLevels, type QqqPlanRow } from "@/lib/finance-qqq-plan";
import { calculateGoldPlan } from "@/lib/finance-gold-plan";

export type FinancePlanKind = "qqq" | "gold";
type PlanInput = { highPrice: string; firstDrawdownPct: string; fifthDrawdownPct: string; cash: string };
type Plan = { highPrice: number; firstDrawdownPct: number; fifthDrawdownPct: number; cash: number };

export function formatFinancePlan(kind: FinancePlanKind, plan: Plan) {
  const drawdowns = qqqDrawdownLevels(plan.firstDrawdownPct, plan.fifthDrawdownPct);
  const calculate = kind === "qqq" ? calculateQqqPlan : calculateGoldPlan;
  const rows: QqqPlanRow[] = calculate(plan.highPrice, drawdowns, plan.cash);
  const apportionedCents = rows.map((row) => Math.floor(row.amount * 100));
  const byRemainder = rows.map((row, index) => ({ index, remainder: row.amount * 100 - apportionedCents[index] }))
    .sort((a, b) => b.remainder - a.remainder);
  const remaining = Math.round(plan.cash * 100) - apportionedCents.reduce((sum, cents) => sum + cents, 0);
  for (const { index } of byRemainder.slice(0, Math.max(0, remaining))) apportionedCents[index]++;
  return { ...plan, rows: rows.map((row, index) => ({ ...row, amountMinor: apportionedCents[index] })) };
}

export async function saveFinancePlan(userId: string, kind: FinancePlanKind, input: PlanInput) {
  if (Object.values(input).some((value) => !/^\d+(?:\.\d{1,2})?$/.test(value.trim()))) {
    return { ok: false as const, error: "请填写全部数值，最多保留两位小数。" };
  }
  const { highPrice, firstDrawdownPct, fifthDrawdownPct, cash } = {
    highPrice: Number(input.highPrice), firstDrawdownPct: Number(input.firstDrawdownPct),
    fifthDrawdownPct: Number(input.fifthDrawdownPct), cash: Number(input.cash),
  };
  let plan;
  try {
    plan = formatFinancePlan(kind, { highPrice, firstDrawdownPct, fifthDrawdownPct, cash });
  } catch (error) {
    return { ok: false as const, error: error instanceof Error ? error.message : "无法计算买入计划。" };
  }

  if (kind === "qqq") {
    const values = { highPriceUsd: highPrice, firstDrawdownPct, fifthDrawdownPct, cashUsd: cash };
    await prisma.financeQqqPlan.upsert({ where: { userId }, create: { userId, ...values }, update: values });
  } else {
    const values = { highPriceCny: highPrice, firstDrawdownPct, fifthDrawdownPct, cashCny: cash };
    await prisma.financeGoldPlan.upsert({ where: { userId }, create: { userId, ...values }, update: values });
  }
  return { ok: true as const, ...plan };
}
