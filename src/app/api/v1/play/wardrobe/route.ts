import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { listWardrobe } from "@/lib/api-v1/wardrobe";

export const runtime = "nodejs";

export const HEAD = apiRoute(async (request) => {
  await requireMobileUser(request);
  return new Response(null, { headers: { "X-MetaSelf-Wardrobe": "1" } });
});

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return listWardrobe(user.id);
});
