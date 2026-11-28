"use server";

import { revalidatePath } from "next/cache";

import { prisma } from "@/lib/db";
import { calculateQqqPlan, qqqDrawdownLevels } from "@/lib/finance-qqq-plan";
import { getAppUserId } from "@/lib/user";

export type SaveFinanceQqqPlanResult = { ok: true } | { ok: false; error: string };

function readNumber(formData: FormData, key: string) {
  const raw = String(formData.get(key) ?? "").trim();
  if (!/^(?:\d+)(?:\.\d{1,2})?$/.test(raw)) return null;
  const value = Number(raw);
  return Number.isFinite(value) ? value : null;
}

export async function saveFinanceQqqPlan(formData: FormData): Promise<SaveFinanceQqqPlanResult> {
  const highPriceUsd = readNumber(formData, "highPriceUsd");
  const firstDrawdownPct = readNumber(formData, "firstDrawdownPct");
  const fifthDrawdownPct = readNumber(formData, "fifthDrawdownPct");
  const cashUsd = readNumber(formData, "cashUsd");

  if (highPriceUsd == null || firstDrawdownPct == null || fifthDrawdownPct == null || cashUsd == null) {
    return { ok: false, error: "请填写全部数值，最多保留两位小数。" };
  }

  try {
    const drawdowns = qqqDrawdownLevels(firstDrawdownPct, fifthDrawdownPct);
    calculateQqqPlan(highPriceUsd, drawdowns, cashUsd);
    const userId = await getAppUserId();
    await prisma.financeQqqPlan.upsert({
      where: { userId },
      create: { userId, highPriceUsd, firstDrawdownPct, fifthDrawdownPct, cashUsd },
      update: { highPriceUsd, firstDrawdownPct, fifthDrawdownPct, cashUsd },
    });
    revalidatePath("/finance/profile");
    return { ok: true };
  } catch (cause) {
    return { ok: false, error: cause instanceof Error ? cause.message : "无法保存买入计划。" };
  }
}
