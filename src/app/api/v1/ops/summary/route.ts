import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { getOpsSummaryForMobile } from "@/lib/ops-analytics";

export const runtime = "nodejs";

export const GET = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  const url = new URL(request.url);
  return getOpsSummaryForMobile(user.id, url.searchParams.get("window"));
});
