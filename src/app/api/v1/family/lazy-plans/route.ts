import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { saveMobileLazyPlan } from "@/lib/api-v1/lazy-plan";

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return saveMobileLazyPlan(id, request);
});
