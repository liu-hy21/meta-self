import { requireMobileUser } from "@/lib/api-v1/auth";
import { choreInput, familyInput, requireFamilyRecordID } from "@/lib/api-v1/family-chores-support";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { choreView, editChore } from "@/lib/family-chores-store";

export const PATCH = apiRoute(async (request, context: { params: Promise<{ id: string }> }) => {
  const { id: userId } = await requireMobileUser(request);
  const { id } = await context.params;
  requireFamilyRecordID(id);
  const record = await editChore(userId, id, await familyInput(request, choreInput));
  if (!record) throw new ApiError("NOT_FOUND");
  return choreView(record);
});
