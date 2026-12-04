import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { deleteKitchenEntry, kitchenDraft, kitchenKind, saveKitchenEntry } from "@/lib/kitchen-store";

type Context = { params: Promise<{ kind: string; id: string }> };

async function entryPath(context: Context) {
  const { kind, id } = await context.params;
  const category = kitchenKind.safeParse(kind);
  if (!category.success || !id || id.length > 191) throw new ApiError("INVALID_REQUEST");
  return { kind: category.data, id };
}

export const PATCH = apiRoute(async (request, context: Context) => {
  const { id: userId } = await requireMobileUser(request);
  const { kind, id } = await entryPath(context);
  const payload = await readJson(request);
  if (!payload || typeof payload !== "object" || Array.isArray(payload)) throw new ApiError("INVALID_REQUEST");
  const draft = kitchenDraft.safeParse({ ...payload, kind });
  if (!draft.success) throw new ApiError("INVALID_REQUEST");
  const item = await saveKitchenEntry(userId, draft.data, id);
  if (!item) throw new ApiError("NOT_FOUND");
  return item;
});

export const DELETE = apiRoute(async (request, context: Context) => {
  const { id: userId } = await requireMobileUser(request);
  const { kind, id } = await entryPath(context);
  if (!await deleteKitchenEntry(userId, kind, id)) throw new ApiError("NOT_FOUND");
  return { ok: true };
});
