import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { listRecentBodyMeasures } from "@/lib/body-measure-store";

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return listRecentBodyMeasures(user.id);
});
