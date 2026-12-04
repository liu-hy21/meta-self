import { AnnualPlanBoard } from "@/components/board/annual-plan-board";
import { getAnnualPlanForUser } from "@/lib/annual-plan-service";
import { getAppUserId } from "@/lib/user";

export default async function BodyTodayPage() {
  const plan = await getAnnualPlanForUser(await getAppUserId());
  return <AnnualPlanBoard initial={plan.content} initialVersion={plan.version} />;
}
