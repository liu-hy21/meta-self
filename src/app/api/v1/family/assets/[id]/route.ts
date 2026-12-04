import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { householdAssetFields, householdAssetPatch, householdAssetView, parseHouseholdAsset } from "@/lib/api-v1/household-assets";
import { prisma } from "@/lib/db";

export const PATCH = apiRoute(async (request, { params }: { params: Promise<{ id: string }> }) => {
  const user = await requireMobileUser(request);
  const { id } = await params;
  const data = parseHouseholdAsset(householdAssetPatch, await readJson(request));
  return prisma.$transaction(async (tx) => {
    const where = { id, userId: user.id };
    if ((await tx.householdAsset.updateMany({ where, data })).count === 0) throw new ApiError("NOT_FOUND");
    const updated = await tx.householdAsset.findFirst({ where, select: householdAssetFields });
    if (!updated) throw new ApiError("NOT_FOUND");
    return householdAssetView(updated);
  });
});
