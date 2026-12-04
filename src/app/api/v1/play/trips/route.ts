import { requireMobileUser } from "@/lib/api-v1/auth";
import { readPlayForm, tripInput } from "@/lib/api-v1/play-input";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { addPlayTrip } from "@/lib/play-places-store";

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const trip = await addPlayTrip(user.id, await readPlayForm(request, tripInput));
  if (!trip) throw new ApiError("INVALID_REQUEST");
  const { id, title, traveler, note } = trip;
  return { id, title, traveler, note, entries: [] };
});
