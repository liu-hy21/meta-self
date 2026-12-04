import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { reimbursementImage } from "@/lib/body-reimbursement-store";

export const runtime = "nodejs";

export const GET = apiRoute(async (request, { params }: { params: Promise<{ id: string }> }) => {
  const user = await requireMobileUser(request);
  const { id } = await params;
  if (id.length > 64) throw new ApiError("INVALID_REQUEST");
  const image = await reimbursementImage(user.id, id);
  if (!image) throw new ApiError("NOT_FOUND");
  return image;
});
