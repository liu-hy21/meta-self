import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { workCredentialLimit } from "@/lib/work-credential";
import { saveWorkCredential } from "@/lib/work-store";

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const contentType = request.headers.get("Content-Type") ?? "";
  const limit = workCredentialLimit() + 65_536;
  const length = Number(request.headers.get("Content-Length"));
  if (!request.body || !contentType.toLowerCase().startsWith("multipart/form-data;") ||
      !Number.isSafeInteger(length) || length < 0 || length > limit) throw new ApiError("INVALID_REQUEST");

  let streamed = 0;
  const bounded = request.body.pipeThrough(new TransformStream<Uint8Array, Uint8Array>({
    transform(chunk, controller) {
      streamed += chunk.byteLength;
      if (streamed > limit) controller.error(new ApiError("INVALID_REQUEST"));
      else controller.enqueue(chunk);
    },
  }));
  const form = await new Response(bounded, { headers: { "Content-Type": contentType } }).formData().catch(() => null);
  if (!form) throw new ApiError("INVALID_REQUEST");
  const name = form.get("name");
  const photoId = form.get("photoId");
  if (photoId !== null && (typeof photoId !== "string" || !uuid.test(photoId))) {
    throw new ApiError("INVALID_REQUEST");
  }
  const result = await saveWorkCredential(id, typeof name === "string" ? name.trim() : null, form.get("file"), photoId ?? undefined);
  if (result.error === "conflict") throw new ApiError("OPERATION_CONFLICT");
  if ("error" in result) throw new ApiError("INVALID_REQUEST");
  return result.credential;
});
