import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { listWorkDailyLogs, upsertWorkDailyLog } from "@/lib/mcp/p0-domains";

export const runtime = "nodejs";

export const GET = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  const result = await listWorkDailyLogs(user.id, { limit: 200 });
  return result.items;
});

export const POST = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  const body = await readJson(request);
  if (!body || typeof body !== "object") throw new ApiError("INVALID_REQUEST");
  const { dateKey, content } = body as { dateKey?: unknown; content?: unknown };
  if (typeof content !== "string" || !content.trim()) throw new ApiError("INVALID_REQUEST");
  return upsertWorkDailyLog(user.id, {
    date_key: typeof dateKey === "string" ? dateKey : undefined,
    content,
  });
});
