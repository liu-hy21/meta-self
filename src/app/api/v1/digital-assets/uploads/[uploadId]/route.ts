import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { digitalAssetChunkLimit, writeDigitalAssetChunk } from "@/lib/digital-assets";

export const runtime = "nodejs";

type Context = { params: Promise<{ uploadId: string }> };

export const PUT = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  const { uploadId } = await params;
  const url = new URL(request.url);
  const chunkIndex = Number(url.searchParams.get("index"));
  if (!Number.isSafeInteger(chunkIndex) || chunkIndex < 0) {
    throw new ApiError("INVALID_REQUEST");
  }
  const bytes = Buffer.from(await request.arrayBuffer());
  if (bytes.length === 0 || bytes.length > digitalAssetChunkLimit) {
    throw new ApiError("INVALID_DIGITAL_ASSET");
  }
  const result = await writeDigitalAssetChunk(user.id, uploadId, chunkIndex, bytes);
  if (!result.ok) {
    if (result.error === "NOT_FOUND") throw new ApiError("NOT_FOUND");
    throw new ApiError("INVALID_DIGITAL_ASSET");
  }
  return { uploaded: true, chunkIndex, sizeBytes: bytes.length };
});
