import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { setTodayPulseFeedback } from "@/lib/today-pulse";

export const runtime = "nodejs";

const bodySchema = z.object({
  status: z.enum(["useful", "dismissed"]),
  feedbackNote: z.string().max(200).optional().nullable(),
});

type Context = { params: Promise<{ id: string }> };

export const PUT = apiRoute(async (request: Request, { params }: Context) => {
  const user = await requireMobileUser(request);
  const { id } = await params;
  const parsed = bodySchema.safeParse(await request.json().catch(() => null));
  if (!parsed.success) throw new ApiError("INVALID_REQUEST");
  const updated = await setTodayPulseFeedback(user.id, id, parsed.data.status, parsed.data.feedbackNote);
  if (!updated) throw new ApiError("NOT_FOUND");
  return updated;
});
