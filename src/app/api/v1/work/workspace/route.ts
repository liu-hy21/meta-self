import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { readWorkWorkspace } from "@/lib/work-store";

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return readWorkWorkspace(id);
});
