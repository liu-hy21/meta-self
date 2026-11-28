"use server";

import { revalidatePath } from "next/cache";

import { prisma } from "@/lib/db";
import { calculateGoldPlan, goldDrawdownLevels } from "@/lib/finance-gold-plan";
import { getAppUserId } from "@/lib/user";

export type SaveFinanceGoldPlanResult = { ok: true } | { ok: false; error: string };

function readNumber(formData: FormData, key: string) {
  const raw = String(formData.get(key) ?? "").trim();
  if (!/^(?:\d+)(?:\.\d{1,2})?$/.test(raw)) return null;
  const value = Number(raw);
  return Number.isFinite(value) ? value : null;
}

export async function saveFinanceGoldPlan(formData: FormData): Promise<SaveFinanceGoldPlanResult> {
  const highPriceCny = readNumber(formData, "highPriceCny");
  const firstDrawdownPct = readNumber(formData, "firstDrawdownPct");
  const fifthDrawdownPct = readNumber(formData, "fifthDrawdownPct");
  const cashCny = readNumber(formData, "cashCny");

  if (highPriceCny == null || firstDrawdownPct == null || fifthDrawdownPct == null || cashCny == null) {
    return { ok: false, error: "请填写全部数值，最多保留两位小数。" };
  }

  try {
    const drawdowns = goldDrawdownLevels(firstDrawdownPct, fifthDrawdownPct);
    calculateGoldPlan(highPriceCny, drawdowns, cashCny);
    const userId = await getAppUserId();
    await prisma.financeGoldPlan.upsert({
      where: { userId },
      create: { userId, highPriceCny, firstDrawdownPct, fifthDrawdownPct, cashCny },
      update: { highPriceCny, firstDrawdownPct, fifthDrawdownPct, cashCny },
    });
    revalidatePath("/finance/profile");
    return { ok: true };
  } catch (cause) {
    return { ok: false, error: cause instanceof Error ? cause.message : "无法保存买入计划。" };
  }
}
