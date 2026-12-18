import { requireMobileUser } from "@/lib/api-v1/auth";
import { listIdeas } from "@/lib/api-v1/idea-assets";
import { apiRoute } from "@/lib/api-v1/response";

export const runtime = "nodejs";

export const HEAD = apiRoute(async (request) => {
  await requireMobileUser(request);
  return new Response(null, { headers: { "X-MetaSelf-Ideas": "1", "X-MetaSelf-Ideas-Text": "1" } });
});

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return listIdeas(id, request.headers.get("X-MetaSelf-Ideas-Text") === "1");
});
