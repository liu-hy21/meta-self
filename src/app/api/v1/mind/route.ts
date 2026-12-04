import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { readMindWorkspace } from "@/lib/mind-workspace";

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const page = Number(new URL(request.url).searchParams.get("page") ?? "1");
  if (!Number.isSafeInteger(page) || page < 1 || page > 1_000_000) throw new ApiError("INVALID_REQUEST");
  return readMindWorkspace(id, page);
});
