"use server";

import { revalidatePath } from "next/cache";
import { saveFinancePlan } from "@/lib/finance-plans-store";
import { getAppUserId } from "@/lib/user";

export type SaveFinanceQqqPlanResult = { ok: true } | { ok: false; error: string };

export async function saveFinanceQqqPlan(formData: FormData): Promise<SaveFinanceQqqPlanResult> {
  const userId = await getAppUserId();
  try {
    const result = await saveFinancePlan(userId, "qqq", {
      highPrice: String(formData.get("highPriceUsd") ?? ""),
      firstDrawdownPct: String(formData.get("firstDrawdownPct") ?? ""),
      fifthDrawdownPct: String(formData.get("fifthDrawdownPct") ?? ""),
      cash: String(formData.get("cashUsd") ?? ""),
    });
    if (!result.ok) return result;
    revalidatePath("/finance/profile");
    return { ok: true };
  } catch (cause) {
    return { ok: false, error: cause instanceof Error ? cause.message : "无法保存买入计划。" };
  }
}
