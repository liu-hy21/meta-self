import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { setShoppingItemCompleted } from "@/lib/family-lazy-store";
import { z } from "zod";

const updateInput = z.object({ completed: z.boolean() });

export const PATCH = apiRoute(async (request, context: { params: Promise<{ id: string }> }) => {
  const user = await requireMobileUser(request);
  const input = updateInput.safeParse(await readJson(request));
  const { id } = await context.params;
  if (!input.success || id.length > 191) throw new ApiError("INVALID_REQUEST");
  const item = await setShoppingItemCompleted(user.id, id, input.data.completed);
  if (!item) throw new ApiError("NOT_FOUND");
  return item;
});
