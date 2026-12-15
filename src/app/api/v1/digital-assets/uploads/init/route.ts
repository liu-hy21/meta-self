import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { initDigitalAssetUpload } from "@/lib/digital-assets";

export const runtime = "nodejs";

const schema = z.object({
  operationId: z.uuid(),
  originalName: z.string().min(1).max(190),
  totalBytes: z.number().int().positive(),
  sha256: z.string().regex(/^[0-9a-fA-F]{64}$/),
});

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const parsed = schema.safeParse(await readJson(request));
  if (!parsed.success) throw new ApiError("INVALID_DIGITAL_ASSET");
  const { operationId, originalName, totalBytes, sha256 } = parsed.data;
  const result = await initDigitalAssetUpload(user.id, operationId, originalName, totalBytes, sha256);
  if (!result.ok) {
    if (result.error === "CONFLICT") throw new ApiError("OPERATION_CONFLICT");
    throw new ApiError("INVALID_DIGITAL_ASSET");
  }
  return result.existing ? { existing: result.existing } : { uploadId: result.uploadId };
});
