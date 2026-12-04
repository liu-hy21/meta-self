import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { workAssetResponse } from "@/lib/work-asset-store";

export const runtime = "nodejs";

export const GET = apiRoute(async (request, context: { params: Promise<{ id: string }> }) => {
  const { id: userId } = await requireMobileUser(request);
  const { id } = await context.params;
  const response = await workAssetResponse(userId, id);
  if (!response) throw new ApiError("NOT_FOUND");
  return response;
});
