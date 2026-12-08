import { Prisma } from "@prisma/client";
import { createHash } from "node:crypto";
import { z } from "zod";
import { ApiError } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";
import { photoKind } from "@/lib/relation/photo-storage";

const imageLimit = 4 * 1024 * 1024;
const bodyLimit = imageLimit + 32 * 1024;
const ideaId = z.uuid().transform((value) => value.toLowerCase());
const fields = { id: true, text: true, mime: true, sizeBytes: true, sha256: true, createdAt: true } as const;

export async function listIdeas(userId: string) {
  return prisma.ideaAsset.findMany({
    where: { userId }, select: fields, orderBy: [{ createdAt: "desc" }, { id: "desc" }],
  });
}

export async function saveIdea(userId: string, rawId: string, request: Request) {
  const id = ideaId.safeParse(rawId);
  const type = request.headers.get("Content-Type");
  const length = Number(request.headers.get("Content-Length"));
  if (!id.success || !type?.toLowerCase().startsWith("multipart/form-data;") ||
      !request.body || !Number.isSafeInteger(length) || length < 0 || length > bodyLimit) {
    throw new ApiError("INVALID_REQUEST");
  }
  let size = 0;
  const stream = request.body.pipeThrough(new TransformStream<Uint8Array, Uint8Array>({
    transform(chunk, controller) {
      size += chunk.byteLength;
      if (size > bodyLimit) controller.error(new ApiError("INVALID_REQUEST"));
      else controller.enqueue(chunk);
    },
  }));
  const form = await new Response(stream, { headers: { "Content-Type": type } }).formData().catch(() => null);
  if (!form) throw new ApiError("INVALID_REQUEST");
  const text = z.string().trim().min(1).max(4000).safeParse(form.get("text"));
  const createdAt = z.iso.datetime().safeParse(form.get("createdAt"));
  const images = form.getAll("image");
  const file = images[0];
  if (!text.success || !createdAt.success || images.length !== 1 || !(file instanceof File) ||
      file.size === 0 || file.size > imageLimit) throw new ApiError("INVALID_REQUEST");
  const image = Buffer.from(await file.arrayBuffer());
  const kind = photoKind(image);
  if (kind?.mime !== "image/png" && kind?.mime !== "image/jpeg") throw new ApiError("INVALID_PHOTO");
  const sha256 = createHash("sha256").update(image).digest("hex");
  const where = { userId_id: { userId, id: id.data } };

  async function existing() {
    const row = await prisma.ideaAsset.findUnique({ where, select: fields });
    if (row && (row.text !== text.data || row.sha256 !== sha256)) throw new ApiError("OPERATION_CONFLICT");
    return row;
  }

  const previous = await existing();
  if (previous) return previous;
  try {
    return await prisma.ideaAsset.create({
      data: { userId, id: id.data, text: text.data, createdAt: new Date(createdAt.data),
        mime: kind.mime, image, sizeBytes: image.length, sha256 },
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
  const id = ideaId.safeParse(rawId);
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
