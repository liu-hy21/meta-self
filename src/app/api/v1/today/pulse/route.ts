import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { listTodayPulsesForMobile } from "@/lib/today-pulse";

export const runtime = "nodejs";

export const GET = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  return listTodayPulsesForMobile(user.id);
});
