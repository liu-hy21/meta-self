import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { getOpsSummaryForMobile, runOpsDiagnostics } from "@/lib/ops-analytics";

export const runtime = "nodejs";

export const POST = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  await runOpsDiagnostics(user.id, true);
  return getOpsSummaryForMobile(user.id, "24h");
});
