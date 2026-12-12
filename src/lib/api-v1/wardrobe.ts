import { Prisma } from "@prisma/client";
import { z } from "zod";
import { galleryImageId, readGalleryImageUpload } from "@/lib/api-v1/gallery-image-upload";
import { ApiError } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

const categorySchema = z.enum(["outerwear", "top", "trousers", "shoes", "hat", "accessories", "other"]);
const fields = { id: true, name: true, category: true, mime: true, sizeBytes: true, sha256: true, createdAt: true } as const;

export function listWardrobe(userId: string) {
  return prisma.wardrobeItem.findMany({
    where: { userId }, select: fields, orderBy: [{ createdAt: "desc" }, { id: "desc" }],
  });
}

export async function saveWardrobeItem(userId: string, rawId: string, request: Request) {
  const id = galleryImageId.safeParse(rawId);
  if (!id.success) throw new ApiError("INVALID_REQUEST");
  const { form, ...upload } = await readGalleryImageUpload(request);
  const category = categorySchema.safeParse(form.get("category"));
  const name = z.string().trim().max(60).safeParse(form.get("name") ?? "");
  if (!category.success || !name.success) throw new ApiError("INVALID_REQUEST");
  const displayName = name.data || null;
  const where = { userId_id: { userId, id: id.data } };

  async function existing() {
    const row = await prisma.wardrobeItem.findUnique({ where, select: fields });
    if (row && (row.sha256 !== upload.sha256 || row.category !== category.data || row.name !== displayName)) {
      throw new ApiError("OPERATION_CONFLICT");
    }
    return row;
  }

  const previous = await existing();
  if (previous) return previous;
  try {
    return await prisma.wardrobeItem.create({
      data: { userId, id: id.data, category: category.data, name: displayName, ...upload },
      select: fields,
    });
  } catch (error) {
    if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002") {
      const row = await existing();
      if (row) return row;
    }
    throw error;
  }
}

export async function readWardrobeImage(userId: string, rawId: string) {
  const id = galleryImageId.safeParse(rawId);
  if (!id.success) throw new ApiError("NOT_FOUND");
  const row = await prisma.wardrobeItem.findUnique({
    where: { userId_id: { userId, id: id.data } },
    select: { mime: true, image: true, sizeBytes: true },
  });
  if (!row) throw new ApiError("NOT_FOUND");
  return new Response(Uint8Array.from(row.image), {
    headers: { "Content-Type": row.mime, "Content-Length": String(row.sizeBytes), "X-Content-Type-Options": "nosniff", "Cache-Control": "private, no-store" },
  });
}
