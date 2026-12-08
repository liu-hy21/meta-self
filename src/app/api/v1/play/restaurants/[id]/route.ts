import { requireMobileUser } from "@/lib/api-v1/auth";
import { playRestaurantFields, playRestaurantInput } from "@/lib/api-v1/play-restaurants";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

export const PATCH = apiRoute(async (request, { params }: { params: Promise<{ id: string }> }) => {
  const { id: userId } = await requireMobileUser(request);
  const { id } = await params;
  const parsed = playRestaurantInput.safeParse(await readJson(request));
  if (!parsed.success) throw new ApiError("INVALID_REQUEST");
  return prisma.$transaction(async (tx) => {
    const where = { id, userId };
    if ((await tx.playRestaurant.updateMany({ where, data: parsed.data })).count === 0) {
      throw new ApiError("NOT_FOUND");
    }
    const record = await tx.playRestaurant.findFirst({ where, select: playRestaurantFields });
    if (!record) throw new ApiError("NOT_FOUND");
    return record;
  });
});
