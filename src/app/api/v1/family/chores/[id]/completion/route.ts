import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { familyInput, requireFamilyRecordID } from "@/lib/api-v1/family-chores-support";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { updateWeeklyCompletion } from "@/lib/family-chores-store";

const input = z.object({ completed: z.boolean() });

export const PUT = apiRoute(async (request, context: { params: Promise<{ id: string }> }) => {
  const { id: userId } = await requireMobileUser(request);
  const { id } = await context.params;
  requireFamilyRecordID(id);
  const { completed } = await familyInput(request, input);
  const updated = await updateWeeklyCompletion(userId, id, completed);
  if (!updated) throw new ApiError("NOT_FOUND");
  return updated;
});
