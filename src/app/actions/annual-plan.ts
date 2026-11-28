"use server";
import { Prisma } from "@prisma/client";
import { revalidatePath } from "next/cache";
import { prisma } from "@/lib/db";
import { getAppUserId } from "@/lib/user";
import { annualPlanSchema } from "@/lib/annual-plan";
export async function saveAnnualPlan(input: unknown): Promise<{ ok: boolean; error?: string }> {
  const parsed = annualPlanSchema.safeParse(input);
  if (!parsed.success) return { ok: false, error: "需要三个板块，每个三个任务；板块最多80字，任务最多3000字。" };
  try {
    const userId = await getAppUserId();
    const where = { userId_year: { userId, year: 2027 } };
    try {
      await prisma.annualPlan.upsert({ where, create: { userId, year: 2027, content: parsed.data }, update: { content: parsed.data } });
    } catch (error) {
      if (!(error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002")) throw error;
      await prisma.annualPlan.update({ where, data: { content: parsed.data } });
    }
    revalidatePath("/");
    return { ok: true };
  } catch { return { ok: false, error: "保存失败，内容已保留，请重试。" }; }
}
