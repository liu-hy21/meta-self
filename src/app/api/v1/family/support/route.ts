import { requireMobileUser } from "@/lib/api-v1/auth";
import { familyInput, supportInput } from "@/lib/api-v1/family-chores-support";
import { apiRoute } from "@/lib/api-v1/response";
import { addSupportContact, readSupportContacts } from "@/lib/family-support-store";

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return readSupportContacts(id);
});

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return addSupportContact(id, await familyInput(request, supportInput));
});
