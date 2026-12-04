import { prisma } from "@/lib/db";
import { ownedRelationPerson, relationPhotoSelect } from "@/lib/api-v1/relation-workspace";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { saveRelationPhoto } from "@/lib/relation/photo-service";
import { z } from "zod";

export const runtime = "nodejs";

export const POST = apiRoute(async (request, { params }: { params: Promise<{ personId: string }> }) => {
  const user = await requireMobileUser(request);
  const { personId } = await params;
  const form = await request.formData().catch(() => null);
  const identifier = z.uuid().safeParse(form?.get("clientOperationId"));
  if (!form || !identifier.success || personId.length > 191) throw new ApiError("INVALID_REQUEST");
  const result = await saveRelationPhoto(user.id, personId, form.get("file"), form.get("caption"), identifier.data);
  if (result.ok) return result.photo;
  if (result.error === "PERSON_NOT_FOUND") throw new ApiError("NOT_FOUND");
  if (result.error === "OPERATION_CONFLICT") throw new ApiError("OPERATION_CONFLICT");
  throw new ApiError("INVALID_PHOTO");
});

export const GET = apiRoute(async (request, { params }: { params: Promise<{ personId: string }> }) => {
  const { id: userId } = await requireMobileUser(request);
  const { personId } = await params;
  await ownedRelationPerson(userId, personId);
  return prisma.relationPhoto.findMany({
    where: { personId, person: { userId } }, orderBy: [{ createdAt: "desc" }, { id: "desc" }],
    select: relationPhotoSelect,
  });
});
