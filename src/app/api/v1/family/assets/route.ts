import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute, readJson } from "@/lib/api-v1/response";
import { householdAssetFields, householdAssetInput, householdAssetView, parseHouseholdAsset } from "@/lib/api-v1/household-assets";
import { prisma } from "@/lib/db";

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return (await prisma.householdAsset.findMany({
    where: { userId: user.id }, orderBy: [{ valueFen: "desc" }, { id: "asc" }], select: householdAssetFields,
  })).map(householdAssetView);
});

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const data = parseHouseholdAsset(householdAssetInput, await readJson(request));
  return householdAssetView(await prisma.householdAsset.create({
    data: { ...data, userId: user.id }, select: householdAssetFields,
  }));
});
