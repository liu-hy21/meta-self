import { requireMobileUser } from "@/lib/api-v1/auth";
import { familyInput, requireFamilyRecordID, supportInput } from "@/lib/api-v1/family-chores-support";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { editSupportContact } from "@/lib/family-support-store";

export const PATCH = apiRoute(async (request, context: { params: Promise<{ id: string }> }) => {
  const { id: userId } = await requireMobileUser(request);
  const { id } = await context.params;
  requireFamilyRecordID(id);
  const record = await editSupportContact(userId, id, await familyInput(request, supportInput));
  if (!record) throw new ApiError("NOT_FOUND");
  return record;
});
