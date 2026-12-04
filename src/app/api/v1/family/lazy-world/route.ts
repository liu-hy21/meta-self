import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { getFamilyLazyPlans, listFamilyShopping, mobileLazyPlan } from "@/lib/family-lazy-store";

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const [plans, shopping] = await Promise.all([
    getFamilyLazyPlans(user.id),
    listFamilyShopping(user.id, { includeCompleted: true }),
  ]);
  return { plans: plans.map(mobileLazyPlan), shopping };
});
