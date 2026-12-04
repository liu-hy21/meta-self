import { getAnnualPlanForUser } from "@/lib/annual-plan-service";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const { year, version, updatedAt } = await getAnnualPlanForUser(user.id);
  return { annualPlan: { year, version, updatedAt } };
});
