import { requireMobileUser } from "@/lib/api-v1/auth";
import { districtInput, readPlayForm } from "@/lib/api-v1/play-input";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { addPlayDistrict } from "@/lib/play-places-store";

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const district = await addPlayDistrict(user.id, await readPlayForm(request, districtInput));
  if (!district) throw new ApiError("INVALID_REQUEST");
  return district;
});
