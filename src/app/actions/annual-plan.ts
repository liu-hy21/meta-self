"use server";

import { revalidatePath } from "next/cache";
import { annualPlanUpdateSchema, getAnnualPlanForUser, saveAnnualPlanForUser } from "@/lib/annual-plan-service";
import type { AnnualPlanContent } from "@/lib/annual-plan";
import { getAppUserId } from "@/lib/user";

type SaveResult =
  | { status: "saved"; version: number }
  | { status: "conflict"; latest: { content: AnnualPlanContent; version: number } }
  | { status: "error"; message: string };

export async function saveAnnualPlan(input: unknown): Promise<SaveResult> {
  const parsed = annualPlanUpdateSchema.safeParse(input);
  if (!parsed.success) {
    return { status: "error", message: "需要三个板块，每个三个任务；板块最多80字，任务最多3000字。" };
  }

  const userId = await getAppUserId();
  try {
    const plan = await saveAnnualPlanForUser(userId, parsed.data);
    if (!plan) {
      const { content, version } = await getAnnualPlanForUser(userId);
      return { status: "conflict", latest: { content, version } };
    }
    revalidatePath("/");
    return { status: "saved", version: plan.version };
  } catch {
    return { status: "error", message: "保存失败，内容已保留，请重试。" };
  }
}
