import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { listRecentRelationPhotos } from "@/lib/relation/photo-service";

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return listRecentRelationPhotos(user.id);
});
