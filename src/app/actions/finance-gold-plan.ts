"use server";

import { revalidatePath } from "next/cache";
import { saveFinancePlan } from "@/lib/finance-plans-store";
import { getAppUserId } from "@/lib/user";

export type SaveFinanceGoldPlanResult = { ok: true } | { ok: false; error: string };

export async function saveFinanceGoldPlan(formData: FormData): Promise<SaveFinanceGoldPlanResult> {
  const userId = await getAppUserId();
  try {
    const result = await saveFinancePlan(userId, "gold", {
      highPrice: String(formData.get("highPriceCny") ?? ""),
      firstDrawdownPct: String(formData.get("firstDrawdownPct") ?? ""),
      fifthDrawdownPct: String(formData.get("fifthDrawdownPct") ?? ""),
      cash: String(formData.get("cashCny") ?? ""),
    });
    if (!result.ok) return result;
    revalidatePath("/finance/profile");
    return { ok: true };
  } catch (cause) {
    return { ok: false, error: cause instanceof Error ? cause.message : "无法保存买入计划。" };
  }
}
