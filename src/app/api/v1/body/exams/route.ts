import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { bodyExamImageLimit, bodyExamImageMaxFiles } from "@/lib/body-exam-image";
import { saveBodyExamReport } from "@/lib/body-workspace-store";

export const runtime = "nodejs";

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const contentLength = Number(request.headers.get("Content-Length"));
  const maxPayload = bodyExamImageLimit() * bodyExamImageMaxFiles() + 1024 * 1024;
  const type = request.headers.get("Content-Type");
  if (!request.body || !type || contentLength > maxPayload) throw new ApiError("INVALID_REQUEST");

  let received = 0;
  const limited = request.body.pipeThrough(new TransformStream<Uint8Array, Uint8Array>({
    transform(chunk, controller) {
      received += chunk.byteLength;
      if (received > maxPayload) throw new ApiError("INVALID_REQUEST");
      controller.enqueue(chunk);
    },
  }));
  const form = await new Response(limited, { headers: { "Content-Type": type } }).formData().catch(() => null);
  if (!form) throw new ApiError("INVALID_REQUEST");
  const day = z.iso.date().safeParse(form.get("logDate"));
  const images = form.getAll("images");
  const files = images.filter((entry): entry is File => entry instanceof File);
  if (!day.success || images.length !== files.length) throw new ApiError("INVALID_REQUEST");

  const report = await saveBodyExamReport(user.id, new Date(day.data + "T00:00:00Z"), files);
  if (!report) throw new ApiError("INVALID_REQUEST");
  return report;
});
