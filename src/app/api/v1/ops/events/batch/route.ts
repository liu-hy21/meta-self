import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { recordOpsEventBatch } from "@/lib/ops-telemetry";

export const runtime = "nodejs";

export const POST = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  const body = await readJson(request);
  if (!body || typeof body !== "object") throw new ApiError("INVALID_REQUEST");
  const { events } = body as { events?: unknown };
  if (!Array.isArray(events)) throw new ApiError("INVALID_REQUEST");
  return recordOpsEventBatch(user.id, events);
});
