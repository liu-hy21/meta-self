import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { kitchenDraft, listKitchenEntries, saveKitchenEntry } from "@/lib/kitchen-store";

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return { items: await listKitchenEntries(id) };
});

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const draft = kitchenDraft.safeParse(await readJson(request));
  if (!draft.success) throw new ApiError("INVALID_REQUEST");
  return saveKitchenEntry(id, draft.data);
});
