import { requireMobileUser } from "@/lib/api-v1/auth";
import { entryInput, readPlayForm } from "@/lib/api-v1/play-input";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { addPlayTripEntry, playEntryView } from "@/lib/play-places-store";

export const POST = apiRoute(async (request, { params }: { params: Promise<{ id: string }> }) => {
  const user = await requireMobileUser(request);
  const { id } = await params;
  if (id.length > 191) throw new ApiError("INVALID_REQUEST");
  const entry = await addPlayTripEntry(user.id, id, await readPlayForm(request, entryInput));
  if (entry === null) throw new ApiError("NOT_FOUND");
  if (!entry) throw new ApiError("INVALID_REQUEST");
  return playEntryView(entry);
});
