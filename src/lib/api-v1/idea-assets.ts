import { Prisma } from "@prisma/client";
import { z } from "zod";
import { ApiError } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";
import { galleryImageId, readGalleryImageUpload } from "@/lib/api-v1/gallery-image-upload";

const fields = { id: true, text: true, mime: true, sizeBytes: true, sha256: true, createdAt: true } as const;

export async function listIdeas(userId: string) {
  return prisma.ideaAsset.findMany({
    where: { userId }, select: fields, orderBy: [{ createdAt: "desc" }, { id: "desc" }],
  });
}

export async function saveIdea(userId: string, rawId: string, request: Request) {
  const id = galleryImageId.safeParse(rawId);
  if (!id.success) throw new ApiError("INVALID_REQUEST");
  const { form, ...upload } = await readGalleryImageUpload(request);
  const text = z.string().trim().min(1).max(4000).safeParse(form.get("text"));
  if (!text.success) throw new ApiError("INVALID_REQUEST");
  const where = { userId_id: { userId, id: id.data } };

  async function existing() {
    const row = await prisma.ideaAsset.findUnique({ where, select: fields });
    if (row && (row.text !== text.data || row.sha256 !== upload.sha256)) throw new ApiError("OPERATION_CONFLICT");
    return row;
  }

  const previous = await existing();
  if (previous) return previous;
  try {
    return await prisma.ideaAsset.create({
      data: { userId, id: id.data, text: text.data, ...upload },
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

export async function readIdeaImage(userId: string, rawId: string) {
  const id = galleryImageId.safeParse(rawId);
  if (!id.success) throw new ApiError("NOT_FOUND");
  const row = await prisma.ideaAsset.findUnique({
    where: { userId_id: { userId, id: id.data } },
    select: { mime: true, image: true, sizeBytes: true },
  });
  if (!row) throw new ApiError("NOT_FOUND");
  return new Response(Uint8Array.from(row.image), {
    headers: { "Content-Type": row.mime, "Content-Length": String(row.sizeBytes), "X-Content-Type-Options": "nosniff" },
  });
}
