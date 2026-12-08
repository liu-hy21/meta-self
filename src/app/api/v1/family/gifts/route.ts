import { requireMobileUser } from "@/lib/api-v1/auth";
import { giftFields, giftInput } from "@/lib/api-v1/family-gifts";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

export const HEAD = apiRoute(async (request) => {
  await requireMobileUser(request);
  return new Response(null, { headers: { "X-MetaSelf-Gifts": "1" } });
});

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return prisma.familyGift.findMany({
    where: { userId: id }, orderBy: [{ createdAt: "desc" }, { id: "desc" }], select: giftFields,
  });
});

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const parsed = giftInput.safeParse(await readJson(request));
  if (!parsed.success) throw new ApiError("INVALID_REQUEST");
  return prisma.familyGift.create({ data: { userId: id, ...parsed.data }, select: giftFields });
});
