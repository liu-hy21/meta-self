import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { createDotMemory } from "@/lib/dots-store";

export const runtime = "nodejs";

export const POST = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  const body = await readJson(request);
  if (!body || typeof body !== "object") throw new ApiError("INVALID_REQUEST");
  const { content, category, pinned } = body as { content?: unknown; category?: unknown; pinned?: unknown };
  if (typeof content !== "string" || !content.trim()) throw new ApiError("INVALID_REQUEST");
  return createDotMemory(user.id, {
    content,
    category: typeof category === "string" ? category : undefined,
    pinned: typeof pinned === "boolean" ? pinned : undefined,
    source: "user",
  });
});
