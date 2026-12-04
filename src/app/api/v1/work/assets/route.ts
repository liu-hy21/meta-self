import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { listWorkAssets, saveWorkAsset } from "@/lib/work-asset-store";

export const runtime = "nodejs";

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return listWorkAssets(id);
});

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return saveWorkAsset(id, request);
});
