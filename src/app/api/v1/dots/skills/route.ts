import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { createDotSkill } from "@/lib/dots-store";

export const runtime = "nodejs";

export const POST = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  const body = await readJson(request);
  if (!body || typeof body !== "object") throw new ApiError("INVALID_REQUEST");
  const { name, prompt, schedule, enabled } = body as {
    name?: unknown;
    prompt?: unknown;
    schedule?: unknown;
    enabled?: unknown;
  };
  if (typeof name !== "string" || !name.trim() || typeof prompt !== "string" || !prompt.trim()) {
    throw new ApiError("INVALID_REQUEST");
  }
  return createDotSkill(user.id, {
    name,
    prompt,
    schedule: typeof schedule === "string" ? schedule : undefined,
    enabled: typeof enabled === "boolean" ? enabled : undefined,
  });
});
