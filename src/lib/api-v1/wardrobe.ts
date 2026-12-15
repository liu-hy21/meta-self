import { createHash, randomUUID } from "node:crypto";
import { Prisma } from "@prisma/client";
import { z } from "zod";
import { galleryImageId, readGalleryImageUpload } from "@/lib/api-v1/gallery-image-upload";
import { ApiError } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

const categorySchema = z.enum(["outerwear", "top", "trousers", "shoes", "hat", "accessories", "other"]);
const mimeSchema = z.enum(["image/jpeg", "image/png", "image/webp", "image/heic"]);
const fields = { id: true, name: true, category: true, mime: true, sizeBytes: true, sha256: true, attributes: true, createdAt: true } as const;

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

export async function deleteWardrobeItem(userId: string, rawId: string) {
  const id = galleryImageId.safeParse(rawId);
  if (!id.success) throw new ApiError("NOT_FOUND");
  const deleted = await prisma.wardrobeItem.deleteMany({
    where: { userId, id: id.data },
  });
  if (deleted.count === 0) throw new ApiError("NOT_FOUND");
  return { deleted: true, id: id.data };
}

export async function createWardrobeItemFromBase64(
  userId: string,
  input: {
    id?: string;
    category: string;
    name?: string | null;
    imageBase64: string;
    mime?: string;
    attributes?: Record<string, unknown> | null;
  },
) {
  const category = categorySchema.safeParse(input.category);
  const name = z.string().trim().max(60).safeParse(input.name ?? "");
  const mime = mimeSchema.safeParse(input.mime ?? "image/jpeg");
  if (!category.success) throw new ApiError("INVALID_REQUEST");
  if (!name.success) throw new ApiError("INVALID_REQUEST");
  if (!mime.success) throw new ApiError("INVALID_REQUEST");

  const rawBase64 = input.imageBase64.replace(/^data:[^;]+;base64,/i, "").trim();
  const imageBuffer = Buffer.from(rawBase64, "base64");
  if (imageBuffer.length === 0 || imageBuffer.length > 15 * 1024 * 1024) {
    throw new ApiError("INVALID_PHOTO");
  }

  const sha256 = createHash("sha256").update(imageBuffer).digest("hex");
  const parsedId = input.id ? galleryImageId.safeParse(input.id) : null;
  if (parsedId && !parsedId.success) throw new ApiError("INVALID_REQUEST");
  const itemId = parsedId?.success ? parsedId.data : randomUUID();
  const displayName = name.data || null;
  const where = { userId_id: { userId, id: itemId } };

  const existing = await prisma.wardrobeItem.findUnique({ where, select: fields });
  if (existing) {
    if (existing.sha256 === sha256 && existing.category === category.data && existing.name === displayName) {
      return existing;
    }
    throw new ApiError("OPERATION_CONFLICT");
  }

  return prisma.wardrobeItem.create({
    data: {
      userId,
      id: itemId,
      category: category.data,
      name: displayName,
      mime: mime.data,
      image: Uint8Array.from(imageBuffer),
      sizeBytes: imageBuffer.length,
      sha256,
      ...(input.attributes ? { attributes: input.attributes as Prisma.InputJsonValue } : {}),
      createdAt: new Date(),
    },
    select: fields,
  });
}
