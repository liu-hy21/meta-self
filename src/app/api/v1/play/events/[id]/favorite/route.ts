import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { setCityEventFavorite } from "@/lib/city-events";

export const runtime = "nodejs";

const bodySchema = z.object({
  isFavorite: z.boolean(),
});

type Context = { params: Promise<{ id: string }> };

export const PUT = apiRoute(async (request: Request, { params }: Context) => {
  const user = await requireMobileUser(request);
  const { id } = await params;
  const parsed = bodySchema.safeParse(await request.json().catch(() => null));
  if (!parsed.success) throw new ApiError("INVALID_REQUEST");
  const result = await setCityEventFavorite(user.id, id, parsed.data.isFavorite);
  if (!result) throw new ApiError("NOT_FOUND");
  return result;
});
