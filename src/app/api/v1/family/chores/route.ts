import { requireMobileUser } from "@/lib/api-v1/auth";
import { choreInput, familyInput } from "@/lib/api-v1/family-chores-support";
import { apiRoute } from "@/lib/api-v1/response";
import { addChore, choreView, readChoreWorkspace } from "@/lib/family-chores-store";

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return readChoreWorkspace(id);
});

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return choreView(await addChore(id, await familyInput(request, choreInput)));
});
