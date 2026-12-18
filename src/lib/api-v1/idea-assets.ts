import { createHash } from "node:crypto";
import { Prisma } from "@prisma/client";
import { z } from "zod";
import { ApiError } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";
import { galleryImageId, readGalleryCreatedAt, readGalleryImage, readGalleryUploadForm } from "@/lib/api-v1/gallery-image-upload";

const fields = { id: true, text: true, mime: true, sizeBytes: true, sha256: true, createdAt: true } as const;

const textMime = "text/plain";

function ideaMetadata<T extends { mime: string }>(row: T) {
  return { ...row, mime: row.mime === textMime ? null : row.mime };
}

export async function listIdeas(userId: string, includesText = false) {
  const rows = await prisma.ideaAsset.findMany({
    where: { userId, ...(includesText ? {} : { mime: { not: textMime } }) },
    select: fields, orderBy: [{ createdAt: "desc" }, { id: "desc" }],
  });
  return rows.map(ideaMetadata);
}

export async function saveIdea(userId: string, rawId: string, request: Request) {
  const id = galleryImageId.safeParse(rawId);
  if (!id.success) throw new ApiError("INVALID_REQUEST");
  const form = await readGalleryUploadForm(request);
  const text = z.string().trim().min(1).max(4000).safeParse(form.get("text"));
  if (!text.success) throw new ApiError("INVALID_REQUEST");
  const upload = form.has("image") ? await readGalleryImage(form) : {
    mime: textMime,
    image: Buffer.alloc(0),
    sizeBytes: 0,
    sha256: createHash("sha256").digest("hex"),
    createdAt: readGalleryCreatedAt(form),
  };
  const where = { userId_id: { userId, id: id.data } };

  async function existing() {
    const row = await prisma.ideaAsset.findUnique({ where, select: fields });
    if (row && (row.text !== text.data || row.mime !== upload.mime || row.sha256 !== upload.sha256)) {
      throw new ApiError("OPERATION_CONFLICT");
    }
    return row;
  }

  const previous = await existing();
  if (previous) return ideaMetadata(previous);
  try {
    const row = await prisma.ideaAsset.create({
      data: { userId, id: id.data, text: text.data, ...upload },
      select: fields,
    });
    return ideaMetadata(row);
  } catch (error) {
    if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002") {
      const row = await existing();
      if (row) return ideaMetadata(row);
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
  if (!row || row.mime === textMime) throw new ApiError("NOT_FOUND");
  return new Response(Uint8Array.from(row.image), {
    headers: { "Content-Type": row.mime, "Content-Length": String(row.sizeBytes), "X-Content-Type-Options": "nosniff" },
  });
}
