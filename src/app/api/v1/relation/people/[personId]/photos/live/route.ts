import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { idField } from "@/lib/api-v1/relation-workspace";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { saveRelationPhoto } from "@/lib/relation/photo-service";
import { liveVideoSizeLimit, photoSizeLimit } from "@/lib/relation/photo-storage";

export const runtime = "nodejs";

const maxPayload = photoSizeLimit * 2 + liveVideoSizeLimit + 65_536;
type Context = { params: Promise<{ personId: string }> };

export const POST = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  const { personId } = await params;
  const type = request.headers.get("Content-Type");
  const size = Number(request.headers.get("Content-Length"));
  if (!idField.safeParse(personId).success || !request.body || !type?.toLowerCase().startsWith("multipart/form-data;") ||
      !Number.isSafeInteger(size) || size < 0 || size > maxPayload) throw new ApiError("INVALID_REQUEST");

  let received = 0;
  const stream = request.body.pipeThrough(new TransformStream<Uint8Array, Uint8Array>({
    transform(chunk, controller) {
      received += chunk.byteLength;
      if (received > maxPayload) controller.error(new ApiError("INVALID_REQUEST"));
      else controller.enqueue(chunk);
    },
  }));
  const form = await new Response(stream, { headers: { "Content-Type": type } }).formData().catch(() => null);
  const identifier = z.uuid().safeParse(form?.get("clientOperationId"));
  if (!form || !identifier.success) throw new ApiError("INVALID_REQUEST");

  const result = await saveRelationPhoto(user.id, personId, form.get("file"), form.get("caption"), identifier.data, {
    still: form.get("liveStill"),
    video: form.get("liveVideo"),
  });
  if (result.ok) return result.photo;
  if (result.error === "PERSON_NOT_FOUND") throw new ApiError("NOT_FOUND");
  if (result.error === "OPERATION_CONFLICT") throw new ApiError("OPERATION_CONFLICT");
  throw new ApiError("INVALID_LIVE_PHOTO");
});
