import { requireMobileUser } from "@/lib/api-v1/auth";
import { playRestaurantFields, playRestaurantInput } from "@/lib/api-v1/play-restaurants";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

export const GET = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  return prisma.playRestaurant.findMany({
    where: { userId },
    orderBy: [{ createdAt: "desc" }, { id: "desc" }],
    select: playRestaurantFields,
  });
});

export const POST = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  const parsed = playRestaurantInput.safeParse(await readJson(request));
  if (!parsed.success) throw new ApiError("INVALID_REQUEST");
  return prisma.playRestaurant.create({ data: { userId, ...parsed.data }, select: playRestaurantFields });
});
