import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { deleteDigitalAsset, streamDigitalAssetFile } from "@/lib/digital-assets";

export const runtime = "nodejs";

type Context = { params: Promise<{ id: string }> };

export const GET = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  const { id } = await params;
  const response = await streamDigitalAssetFile(user.id, id);
  if (!response) throw new ApiError("NOT_FOUND");
  return response;
});

export const DELETE = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  const { id } = await params;
  const ok = await deleteDigitalAsset(user.id, id);
  if (!ok) throw new ApiError("NOT_FOUND");
  return { deleted: true, id };
});
