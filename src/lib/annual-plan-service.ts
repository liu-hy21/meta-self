import { Prisma } from "@prisma/client";
import { annualPlanSchema, emptyAnnualPlan, type AnnualPlanContent } from "@/lib/annual-plan";
import { prisma } from "@/lib/db";
import { z } from "zod";

const year = 2027;
const planFields = { content: true, version: true, updatedAt: true, updatedBy: true } as const;

export const annualPlanUpdateSchema = z.object({
  content: annualPlanSchema,
  version: z.number().int().min(0).max(2_147_483_646),
});

type PlanUpdate = { content: AnnualPlanContent; version: number };

export async function getAnnualPlanForUser(userId: string) {
  const plan = await prisma.annualPlan.findUnique({
    where: { userId_year: { userId, year } },
    select: planFields,
  });
  const parsed = annualPlanSchema.safeParse(plan?.content);
  return {
    year,
    content: parsed.success ? parsed.data : emptyAnnualPlan(),
    version: plan?.version ?? 0,
    updatedAt: plan?.updatedAt.toISOString() ?? null,
    updatedBy: plan?.updatedBy ?? null,
  };
}

export async function saveAnnualPlanForUser(userId: string, { content, version }: PlanUpdate) {
  const updatedAt = new Date();
  if (version === 0) {
    try {
      await prisma.annualPlan.create({
        data: { userId, year, content, updatedBy: userId, updatedAt },
      });
    } catch (error) {
      if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002") return null;
      throw error;
    }
  } else {
    // MySQL update() may return a preselected row even when its version no longer matches.
    const { count } = await prisma.annualPlan.updateMany({
      where: { userId, year, version },
      data: { content, updatedBy: userId, updatedAt, version: { increment: 1 } },
    });
    if (count !== 1) return null;
  }
  return { year, content, version: version + 1, updatedAt: updatedAt.toISOString(), updatedBy: userId };
}
