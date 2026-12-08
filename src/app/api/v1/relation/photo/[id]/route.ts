import { prisma } from "@/lib/db";
import { removeRelationPhotoFiles } from "@/lib/relation/photo-storage";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { findOwnedRelationPhoto, relationLivePhotoBytes, relationPhotoBytes } from "@/lib/relation/photo-service";

export const runtime = "nodejs";

export const GET = apiRoute(async (request, { params }: { params: Promise<{ id: string }> }) => {
  const user = await requireMobileUser(request);
  const { id } = await params;
  if (id.length > 191) throw new ApiError("INVALID_REQUEST");
  const resource = new URL(request.url).searchParams.get("resource");
  if (resource !== null && resource !== "live-still" && resource !== "live-video") throw new ApiError("INVALID_REQUEST");
  const photo = await findOwnedRelationPhoto(user.id, id);
  if (!photo) throw new ApiError("NOT_FOUND");
  const response = resource
    ? await relationLivePhotoBytes(photo.storedName, resource)
    : await relationPhotoBytes(photo.storedName, photo.mime);
  if (!response) throw new ApiError("NOT_FOUND");
  return response;
});

export const DELETE = apiRoute(async (request, { params }: { params: Promise<{ id: string }> }) => {
  const { id: userId } = await requireMobileUser(request);
  const { id } = await params;
  if (!id || id.length > 191) throw new ApiError("INVALID_REQUEST");
  const photo = await findOwnedRelationPhoto(userId, id);
  if (!photo) throw new ApiError("NOT_FOUND");
  await prisma.relationPhoto.deleteMany({ where: { id, person: { userId } } });
  await removeRelationPhotoFiles(photo.storedName);
  return { ok: true };
});
