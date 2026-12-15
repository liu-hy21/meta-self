import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { deleteWardrobeItem, readWardrobeImage, saveWardrobeItem } from "@/lib/api-v1/wardrobe";

export const runtime = "nodejs";
type Context = { params: Promise<{ id: string }> };

export const PUT = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  return saveWardrobeItem(user.id, (await params).id, request);
});

export const GET = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  return readWardrobeImage(user.id, (await params).id);
});

export const DELETE = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  return deleteWardrobeItem(user.id, (await params).id);
});
