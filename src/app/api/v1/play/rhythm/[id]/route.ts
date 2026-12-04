import { requireMobileUser } from "@/lib/api-v1/auth";
import { saveMobilePlayRhythm } from "@/lib/api-v1/play-rhythm";
import { ApiError, apiRoute } from "@/lib/api-v1/response";

export const PATCH = apiRoute(async (request, { params }: { params: Promise<{ id: string }> }) => {
  const user = await requireMobileUser(request);
  const { id } = await params;
  if (id.length > 191) throw new ApiError("INVALID_REQUEST");
  return saveMobilePlayRhythm(user.id, request, id);
});
