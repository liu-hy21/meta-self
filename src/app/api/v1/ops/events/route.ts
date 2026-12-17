import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { queryOpsEvents } from "@/lib/ops-analytics";

export const runtime = "nodejs";

export const GET = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  const url = new URL(request.url);
  const limit = Number(url.searchParams.get("limit") ?? "50");
  return queryOpsEvents(user.id, {
    source: url.searchParams.get("source") || undefined,
    level: url.searchParams.get("level") || undefined,
    limit: Number.isFinite(limit) ? limit : 50,
  });
});
