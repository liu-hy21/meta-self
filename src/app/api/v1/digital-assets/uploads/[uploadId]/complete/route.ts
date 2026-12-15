import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { completeDigitalAssetUpload } from "@/lib/digital-assets";

export const runtime = "nodejs";

type Context = { params: Promise<{ uploadId: string }> };

export const POST = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  const { uploadId } = await params;
  const result = await completeDigitalAssetUpload(user.id, uploadId);
  if (result.ok) return result.asset;
  if (result.error === "NOT_FOUND") throw new ApiError("NOT_FOUND");
  if (result.error === "CONFLICT") throw new ApiError("OPERATION_CONFLICT");
  throw new ApiError("INVALID_DIGITAL_ASSET");
});
