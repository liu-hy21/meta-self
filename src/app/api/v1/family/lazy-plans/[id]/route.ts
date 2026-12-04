import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { saveMobileLazyPlan } from "@/lib/api-v1/lazy-plan";

export const PATCH = apiRoute(async (request, { params }: { params: Promise<{ id: string }> }) => {
  const user = await requireMobileUser(request);
  const { id } = await params;
  if (id.length > 191) throw new ApiError("INVALID_REQUEST");
  return saveMobileLazyPlan(user.id, request, id);
});
