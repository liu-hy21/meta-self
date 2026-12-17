import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { updateDotMemory } from "@/lib/dots-store";

export const runtime = "nodejs";

export const PATCH = apiRoute(async (request: Request, context: { params: Promise<{ id: string }> }) => {
  const user = await requireMobileUser(request);
  const { id } = await context.params;
  const body = await readJson(request);
  if (!body || typeof body !== "object") throw new ApiError("INVALID_REQUEST");
  const updated = await updateDotMemory(user.id, id, body as never);
  if (!updated) throw new ApiError("NOT_FOUND");
  return updated;
});
