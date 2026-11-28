import { AnnualPlanBoard } from "@/components/board/annual-plan-board";
import { prisma } from "@/lib/db";
import { annualPlanSchema, emptyAnnualPlan } from "@/lib/annual-plan";
import { getAppUser } from "@/lib/user";

export default async function BodyTodayPage() {
  const user = await getAppUser();
  const plan = await prisma.annualPlan.findUnique({ where: { userId_year: { userId: user.id, year: 2027 } } });
  const parsed = annualPlanSchema.safeParse(plan?.content);
  return <AnnualPlanBoard initial={parsed.success ? parsed.data : emptyAnnualPlan()} />;
}
