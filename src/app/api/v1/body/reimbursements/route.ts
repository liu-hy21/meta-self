import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { addReimbursement, readReimbursements, reimbursementByteLimit, reimbursementKinds } from "@/lib/body-reimbursement-store";

export const runtime = "nodejs";

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return readReimbursements(user.id);
});

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const type = request.headers.get("Content-Type");
  const size = Number(request.headers.get("Content-Length"));
  const limit = reimbursementByteLimit + 1024 * 1024;
  if (!request.body || !type?.toLowerCase().startsWith("multipart/form-data;") ||
      !Number.isSafeInteger(size) || size < 0 || size > limit) throw new ApiError("INVALID_REQUEST");
  let count = 0;
  const stream = request.body.pipeThrough(new TransformStream<Uint8Array, Uint8Array>({
    transform(chunk, controller) {
      count += chunk.byteLength;
      if (count > limit) controller.error(new ApiError("INVALID_REQUEST"));
      else controller.enqueue(chunk);
    },
  }));
  const form = await new Response(stream, { headers: { "Content-Type": type } }).formData().catch(() => null);
  if (!form) throw new ApiError("INVALID_REQUEST");
  const day = z.iso.date().safeParse(form.get("day"));
  const id = z.uuid().safeParse(form.get("id"));
  if (!day.success || !id.success) throw new ApiError("INVALID_REQUEST");
  const uploads = [];
  for (const kind of reimbursementKinds) {
    for (const file of form.getAll(kind)) {
      if (!(file instanceof File)) throw new ApiError("INVALID_REQUEST");
      uploads.push({ kind, file });
    }
  }
  return addReimbursement(user.id, id.data.toLowerCase(), day.data, uploads);
});
