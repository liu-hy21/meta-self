import { prisma } from "@/lib/db";
import { ApiError } from "@/lib/api-v1/response";
import { householdAssetView } from "@/lib/api-v1/household-assets";
import { playOutingFields, playRestaurantFields } from "@/lib/api-v1/play-restaurants";

export async function currentOfflineBase(userId: string, path: string) {
  const parts = path.split("/").filter(Boolean);
  let row: unknown;
  if (path === "/mind/profile") row = await prisma.mindProfile.findUnique({ where: { userId } });
  else if (path === "/work/profile") row = await prisma.workProfile.findUnique({ where: { userId } });
  else if (parts.length === 3 && parts[0] === "play" && parts[1] === "restaurants") {
    row = await prisma.playRestaurant.findFirst({ where: { id: parts[2], userId }, select: playRestaurantFields });
  } else if (parts.length === 3 && parts[0] === "play" && parts[1] === "outings") {
    row = await prisma.playOuting.findFirst({ where: { id: parts[2], userId }, select: playOutingFields });
  } else if (parts[0] === "family" && parts.length >= 3 && parts.length <= 4) {
    if (parts[1] === "chores") row = await prisma.choreLog.findFirst({ where: { id: parts[2], userId } });
    else if (parts[1] === "support" && parts.length === 3) row = await prisma.familySupportContact.findFirst({ where: { id: parts[2], userId } });
    else if (parts[1] === "assets" && parts.length === 3) {
      const asset = await prisma.householdAsset.findFirst({ where: { id: parts[2], userId } });
      row = asset ? householdAssetView(asset) : null;
    } else throw new ApiError("INVALID_REQUEST");
  } else throw new ApiError("INVALID_REQUEST");
  return { base: row ? JSON.stringify(row) : null };
}
