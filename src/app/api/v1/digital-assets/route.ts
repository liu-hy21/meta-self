import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { digitalAssetSizeLimit, listDigitalAssets, saveDigitalAssetDirect } from "@/lib/digital-assets";

export const runtime = "nodejs";

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return listDigitalAssets(user.id);
});

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const form = await request.formData().catch(() => null);
  const op = z.uuid().safeParse(form?.get("operationId"));
  const file = form?.get("file");
  const nameField = form?.get("originalName");
  if (!form || !op.success || !(file instanceof File) || file.size <= 0 || file.size > digitalAssetSizeLimit) {
    throw new ApiError("INVALID_DIGITAL_ASSET");
  }
  const originalName = typeof nameField === "string" && nameField.trim() ? nameField.trim() : file.name;
  const bytes = Buffer.from(await file.arrayBuffer());
  const result = await saveDigitalAssetDirect(user.id, op.data, originalName, bytes);
  if (result.ok) return result.asset;
  if (result.error === "CONFLICT") throw new ApiError("OPERATION_CONFLICT");
  throw new ApiError("INVALID_DIGITAL_ASSET");
});
