import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { parseShoppingName } from "@/lib/family-lazy";
import { upsertFamilyShopping } from "@/lib/family-lazy-store";
import { z } from "zod";

const addInput = z.object({ name: z.string() });

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const input = addInput.safeParse(await readJson(request));
  const item = input.success ? parseShoppingName(input.data.name) : null;
  if (!item) throw new ApiError("INVALID_REQUEST");
  return upsertFamilyShopping(user.id, item.normalized, item.name);
});
