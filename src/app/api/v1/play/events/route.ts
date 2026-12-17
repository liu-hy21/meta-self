import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { listMobileCityEvents } from "@/lib/city-events";

export const runtime = "nodejs";

export const GET = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  return listMobileCityEvents(user.id);
});
