import { randomUUID } from "node:crypto";
import { mkdir, open, readFile, unlink } from "node:fs/promises";
import { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";
import { photoDirectory, photoFile, photoKind, photoSizeLimit } from "@/lib/relation/photo-storage";

const personFields = { id: true, name: true } as const;
const photoFields = { id: true, caption: true, createdAt: true, person: { select: personFields } } as const;
const photoWithFile = { ...photoFields, storedName: true } as const;

export async function listRecentRelationPhotos(userId: string) {
  const [people, photos] = await Promise.all([
    prisma.relationPerson.findMany({ where: { userId }, select: personFields, orderBy: [{ name: "asc" }, { id: "asc" }] }),
    prisma.relationPhoto.findMany({
      where: { person: { userId } },
      select: photoFields,
      orderBy: [{ createdAt: "desc" }, { id: "desc" }],
      take: 20,
    }),
  ]);
  return { people, photos };
}

export async function findOwnedRelationPhoto(userId: string, id: string) {
  return prisma.relationPhoto.findFirst({ where: { id, person: { userId } } });
}

export async function relationPhotoBytes(storedName: string, mime: string) {
  const bytes = await readFile(photoFile(storedName)).catch(() => null);
  if (!bytes) return null;
  return new Response(new Uint8Array(bytes), {
    headers: { "Content-Type": mime, "X-Content-Type-Options": "nosniff" },
  });
}

type PhotoWriteResult =
  | { ok: true; photo: Prisma.RelationPhotoGetPayload<{ select: typeof photoFields }> }
  | { ok: false; error: "PERSON_NOT_FOUND" | "INVALID_FILE" | "INVALID_KIND" | "OPERATION_CONFLICT" };

export async function saveRelationPhoto(
  userId: string, personId: string, file: FormDataEntryValue | null, captionField: FormDataEntryValue | null,
  clientOperationId?: string,
): Promise<PhotoWriteResult> {
  if (!await prisma.relationPerson.findFirst({ where: { id: personId, userId }, select: { id: true } })) {
    return { ok: false, error: "PERSON_NOT_FOUND" };
  }
  if (!(file instanceof File) || !file.size || file.size > photoSizeLimit) {
    return { ok: false, error: "INVALID_FILE" };
  }
  const bytes = Buffer.from(await file.arrayBuffer());
  const kind = photoKind(bytes);
  if (!kind) return { ok: false, error: "INVALID_KIND" };
  const caption = typeof captionField === "string" ? captionField.trim().slice(0, 160) : "";

  const where = clientOperationId ? { personId_clientOperationId: { personId, clientOperationId } } : undefined;
  async function resolveReplay(): Promise<PhotoWriteResult | null> {
    if (!where) return null;
    const existing = await prisma.relationPhoto.findUnique({ where, select: photoWithFile });
    if (!existing) return null;
    const { storedName, ...photo } = existing;
    const original = await readFile(photoFile(storedName));
    return photo.caption === caption && original.equals(bytes)
      ? { ok: true, photo }
      : { ok: false, error: "OPERATION_CONFLICT" };
  }

  const replay = await resolveReplay();
  if (replay) return replay;
  const storedName = `${randomUUID()}.${kind.ext}`;
  await mkdir(photoDirectory, { recursive: true });
  const filename = photoFile(storedName);
  const handle = await open(filename, "wx");
  try {
    try {
      await handle.writeFile(bytes);
    } finally {
      await handle.close();
    }
    const photo = await prisma.relationPhoto.create({
      data: { personId, storedName, mime: kind.mime, caption, clientOperationId },
      select: photoFields,
    });
    return { ok: true, photo };
  } catch (error) {
    await unlink(filename).catch(() => undefined);
    if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002") {
      const winner = await resolveReplay();
      if (winner) return winner;
    }
    throw error;
  }
}
